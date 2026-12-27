-- RE4 Coop: missoes do mercador (papeis azuis) iguais para todos.
-- Como o jogo guarda isso (chainsaw.QuestManager): toda missao ja comeca "em andamento" quando a campanha carrega. Ler o papel so liga o
-- arquivo dele. Cada parte da missao e de um destes tipos: marca da historia (ratos, covas, ninhos, quadro, inimigo forte), medalhao azul ou
-- item vendido ao mercador. Quando todas as partes estao feitas, a missao vira "concluida" e o mercador entrega os espinelios uma vez so.
-- Aqui: cada jogador manda o estado das missoes dele (campo mq) e as vendas novas (campo mqv). O que falta no seu jogo e feito pelas mesmas
-- funcoes do proprio jogo, entao a conclusao, o aviso na tela, o save e o premio sao os do jogo: cada um recebe o seu premio, uma vez, no
-- mercador dele. Nada aqui mexe em item, dinheiro ou espinelio.
--   papel:    quem pegou o papel poe ele nos arquivos de todos
--   marca:    ligada em um, liga nos outros (ScenarioFlagManager.requestSetFlag)
--   medalhao: quebrou em um, quebra nos outros (perto: quebra na tela; longe: o registro dele fica quebrado)
--   venda:    vendeu um, conta para todos (QuestManager.judgeSellItem); ninguem perde nem ganha item
-- O estado vai inteiro o tempo todo, entao vale para quem entra depois, sai e volta, morre ou carrega um save mais antigo.
-- Quem esta adiantado nao entrega missao da frente: so vale missao do capitulo em que voce esta ou de antes, e so entre jogadores que estao
-- no mesmo capitulo ou no vizinho (assim um jogo novo ou NG+ nao recebe pronto o que o outro fez no fim da campanha dele).
if not coop_log_gravar then
    local pend, ult = {}, 0
    function coop_log_gravar(arq, t) pend[arq] = t end
    re.on_frame(function()
        if next(pend) == nil then return end
        local a = os.clock()
        if a - ult < 2 then return end
        ult = a
        for arq, t in pairs(pend) do pcall(json.dump_file, arq, t, -1) end
        pend = {}
    end)
end
local ARQ = "coop/missoes.json"
local cfg = { ligado = true }
pcall(function() local x = json.load_file(ARQ); if type(x) == "table" and type(x.ligado) == "boolean" then cfg.ligado = x.ligado end end)
local log = {}
local function L(t) log[#log + 1] = os.date("%H:%M:%S ") .. t; if #log > 120 then table.remove(log, 1) end; coop_log_gravar("coop/missoes_log.json", log) end
function coop_missoes_ligado(v) if v ~= nil then cfg.ligado = v and true or false; pcall(json.dump_file, ARQ, cfg) end; return cfg.ligado end

-- capitulos na ordem da campanha (chainsaw.ChapterID) e o primeiro capitulo em que cada missao pode andar. As do Separate Ways nao estao
-- na tabela: valem quando o outro esta no seu capitulo ou em um de antes.
local ORDEM = {}
for i, c in ipairs({ 20100, 21000, 21100, 21200, 21300, 22100, 22200, 22300, 23100, 23200, 23300, 24100, 24200, 24300, 25100, 25200, 25300, 25400 }) do ORDEM[c] = i end
for i, c in ipairs({ 30100, 31100, 31200, 32100, 32200, 33100, 33200, 34100, 34200, 35100 }) do ORDEM[c] = 100 + i end
ORDEM[20100], ORDEM[21000] = 3, 3 -- o comeco conta como capitulo 1
local INICIO = { [10001] = 21100, [10002] = 21300, [10003] = 21300, [10004] = 21300, [10005] = 21200, [10006] = 23300, [10007] = 22100, [10008] = 22100,
    [10009] = 22200, [10010] = 23100, [10011] = 24100, [10012] = 23300, [10013] = 24100, [10014] = 24200, [10015] = 25100, [10016] = 24300, [10017] = 25300,
    [10018] = 25200, [10019] = 25200 }
local PAPEL = 20000        -- DocumentID do papel = 20000 + QuestFileID
local ANDANDO, FEITA = 3, 4 -- QuestOrder.Phase: 3 em andamento, 4 concluida, 5 premio entregue
local MARCA, MEDALHAO, VENDA = 1, 2, 3
local QUEBROU_MEDALHAO = 29 -- GameOccurrenceType que o proprio medalhao avisa ao quebrar

local M = nil              -- missoes lidas do jogo: { [qid] = { ... } }
local lista = {}           -- as mesmas, em ordem
local assinatura = nil     -- para notar que o jogo recriou a lista
local texto = nil          -- meu estado, pronto para o pacote
local mudou_em = -99
local vendas, seq = {}, os.time() * 10 -- vendas minhas { n, qid, quanto, quando }
local est, vistos, ultimo_n = {}, {}, {} -- estado dos outros: est[k] = { cap, q = { [qid] = {...} }, t }
local fila = {}            -- vendas dos outros a contar aqui { qid, quanto }
local tentar_em, tentou = {}, {} -- por coisa a fazer: quando tentar de novo e quantas vezes ja tentei
local a_mais = {}          -- qid -> desde quando o outro tem mais vendas que eu
local leon_desde, cena_ate = nil, -99
local campanha, segura_ate = nil, -99
local capitulo = 0
local feitas_dele = 0

local function gerente(n) return sdk.get_managed_singleton("chainsaw." .. n) end
local function itens(l) -- System.Collections.Generic.List
    local r, n = {}, l and l:call("get_Count") or 0
    for i = 0, n - 1 do r[#r + 1] = l:call("get_Item", i) end
    return r
end
local function esquecer()
    M, lista, assinatura, texto, fila, tentar_em, tentou, a_mais, leon_desde = nil, {}, nil, nil, {}, {}, {}, {}, nil
end

local function ler_missoes(ordens)
    M, lista = {}, {}
    for _, o in ipairs(ordens) do
        local q = { id = o:call("get_QID"), o = o, partes = {}, arq = o:call("get_FileId") or -1 }
        if q.arq > 1000000 then q.arq = -1 end -- sem papel
        for i, s in ipairs(itens(o:call("getSubTasks"))) do
            local e = s:call("get_JudgeElement")
            local p = { s = s, tipo = e:call("get_Kind"), i = i }
            if p.tipo == MARCA then p.guid = s:call("getAnswerFlag")
            elseif p.tipo == VENDA then p.item, p.max = e:get_field("itemId"), s:call("getItemMaxCount")
            elseif p.tipo == MEDALHAO and s:call("isBlueCoinTask") then q.moedas = {}; q.parte_moeda = p end
            q.partes[#q.partes + 1] = p
        end
        M[q.id] = q; lista[#lista + 1] = q
    end
    table.sort(lista, function(a, b) return a.id < b.id end)
    -- os medalhoes: todos os da campanha ficam no GimmickManager, carregados ou nao, com o mesmo codigo nos PCs de todos
    local n = 0
    for _, c in ipairs(itens(gerente("GimmickManager"):get_field("_BlueCoins"))) do
        local q = c and M[c:call("get_QuestID")]
        if q and q.moedas then
            n = n + 1
            local id = c:call("get_ID")
            q.moedas[#q.moedas + 1] = { c = c, id = id, cod = id:call("ToString()") }
        end
    end
    for _, q in ipairs(lista) do if q.moedas then table.sort(q.moedas, function(a, b) return a.cod < b.cod end) end end
    L(string.format("%d missoes e %d medalhoes lidos do jogo", #lista, n))
end

-- le o andamento daqui e monta o texto do pacote. Venda nova minha (a conta subiu sem ser por causa dos outros) vira aviso.
local function olhar()
    local l = { tostring(capitulo) }
    for _, q in ipairs(lista) do
        q.fase = q.o:call("get_CurrPhase")
        q.papel = q.arq >= 0 and q.o:call("IsFileFoundByUser") == true
        local bits, conta, moedas = 0, 0, 0
        for _, p in ipairs(q.partes) do
            p.feita = p.s:call("get_CurrResult") == 2
            if p.feita and p.tipo ~= VENDA then bits = bits | 1 << (p.i - 1) end
            if p.tipo == VENDA then
                local n = p.s:call("getItemCurrentCount") or 0
                if p.conta and n > p.conta then
                    local dele = math.min(q.esperado or 0, n - p.conta)
                    q.esperado = (q.esperado or 0) - dele
                    local minha = n - p.conta - dele
                    if minha > 0 then
                        seq = seq + 1
                        vendas[#vendas + 1] = { seq, q.id, minha, os.clock() }
                        L(string.format("voce: vendeu %d para a missao %d (%d de %d)", minha, q.id, n, p.max))
                    end
                end
                p.conta = n; conta = n
            end
        end
        if (q.esperado or 0) > 0 and os.clock() - (q.esperado_em or 0) > 3 then q.esperado = 0 end
        for i, m in ipairs(q.moedas or {}) do
            m.quebrado = m.c:call("getGmFlag") == true
            if m.quebrado then moedas = moedas | 1 << (i - 1) end
        end
        q.bits, q.conta, q.mbits = bits, conta, moedas
        q.fim = q.fase == FEITA or q.fase == FEITA + 1
        if bits ~= 0 or conta ~= 0 or moedas ~= 0 or q.papel or q.fim then
            l[#l + 1] = string.format("%d,%d,%d,%d,%d,%d,%d", q.id, bits, moedas, q.moedas and #q.moedas or 0, conta, q.papel and 1 or 0, q.fim and 1 or 0)
        end
    end
    local t = table.concat(l, ";")
    if t ~= texto then texto = t; mudou_em = os.clock() end
end

local function entender(t)
    local e = { q = {}, t = os.clock(), txt = t }
    local n = 0
    for parte in t:gmatch("[^;]+") do
        n = n + 1
        if n == 1 then e.cap = tonumber(parte) or 0
        elseif n < 60 then
            local x = {}
            for v in parte:gmatch("%-?%d+") do x[#x + 1] = math.tointeger(tonumber(v)) or 0 end
            if #x == 7 then e.q[x[1]] = { bits = x[2], moedas = x[3], n = x[4], conta = x[5], papel = x[6] == 1, fim = x[7] == 1 } end
        end
    end
    return e
end
local function receber_de(k, r)
    if type(r.mq) == "string" and #r.mq < 2000 then
        if est[k] and est[k].txt == r.mq then est[k].t = os.clock() else est[k] = entender(r.mq) end
    end
    local l = type(r.mqv) == "table" and r.mqv or {}
    local fim = l[#l]
    if fim and tonumber(fim[1]) and tonumber(fim[1]) < (ultimo_n[k] or 0) then ultimo_n[k] = 0 end -- ele abriu o jogo de novo
    for _, ev in ipairs(l) do -- cada venda chega repetida por 2,5 s: conta uma vez
        local s, q, n = tonumber(ev[1]), tonumber(ev[2]), tonumber(ev[3])
        if s and s > (ultimo_n[k] or 0) then
            ultimo_n[k] = s
            if q and n and n > 0 and n < 100 then fila[#fila + 1] = { q = math.floor(q), n = math.floor(n), k = k } end
        end
    end
end
local function receber()
    if coop_novos then coop_novos(vistos, receber_de) -- versao de 4 jogadores
    elseif coop_ler_remoto and coop_remoto_seq ~= vistos[1] then -- versao de 2 jogadores
        vistos[1] = coop_remoto_seq
        local r = coop_ler_remoto()
        if type(r) == "table" then receber_de(coop_eu_slot == 2 and 1 or 2, r) end
    end
end

-- a missao qid, feita no jogo de quem esta no capitulo cap, pode valer aqui agora?
local function vale(qid, cap)
    local eu, ele = ORDEM[capitulo], ORDEM[cap]
    if not eu or not ele then return cap == capitulo end
    if math.abs(eu - ele) > 1 then return false end
    if ele <= eu then return true end
    local ini = ORDEM[INICIO[qid] or 0]
    return ini ~= nil and ini <= eu
end
-- junta o que os outros tem
local function dos_outros()
    local r, agora = {}, os.clock()
    for k = 1, coop_max_jog or 4 do
        local e = est[k]
        if e and k ~= coop_eu_slot and agora - e.t < 5 then
            for id, x in pairs(e.q) do
                if M[id] and vale(id, e.cap) then
                    local a = r[id] or { bits = 0, moedas = 0, conta = 0, papel = false, fim = false, k = k }
                    r[id] = a
                    a.bits = a.bits | x.bits
                    if M[id].moedas and x.n == #M[id].moedas then a.moedas = a.moedas | x.moedas end
                    a.conta = math.max(a.conta, x.conta); a.papel = a.papel or x.papel; a.fim = a.fim or x.fim
                end
            end
        end
    end
    return r
end
-- cada coisa: tenta, espera, tenta de novo; depois de 6 vezes sem efeito so a cada minuto
local function vez_de(chave)
    local agora = os.clock()
    if tentar_em[chave] and agora < tentar_em[chave] then return false end
    tentou[chave] = (tentou[chave] or 0) + 1
    tentar_em[chave] = agora + (tentou[chave] > 6 and 60 or 3)
    if tentou[chave] == 7 then L("nao pegou depois de 6 vezes: " .. chave) end
    return true
end
local function carregados(tipo)
    local cena = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
    local l, r = cena:call("findComponents(System.Type)", sdk.typeof(tipo)), {}
    for _, o in ipairs(l and l:get_elements() or {}) do
        local ok, cod = pcall(function() return o:call("get_ID"):call("ToString()") end)
        if ok and cod then r[cod] = o end
    end
    return r
end
local function avisar_medalhao(m) -- o mesmo aviso que o jogo da quando voce quebra um: a missao conta de novo quantos estao quebrados
    gerente("GameOccurrenceManager"):call("cause(chainsaw.GameOccurrenceType, chainsaw.IGameOccurrenceIdentifier, System.Int32)", QUEBROU_MEDALHAO, m.id, 1)
end

local function medalhoes(q, x)
    local perto = nil
    for i, m in ipairs(q.moedas) do
        if not m.quebrado and (x.fim or x.moedas & 1 << (i - 1) ~= 0) and vez_de("medalhao " .. m.cod) then
            perto = perto or carregados("chainsaw.GmBlueCoin")
            local o = perto[m.cod]
            if o then o:call("setGmFlag(System.Boolean, chainsaw.InteractTrigger, chainsaw.InteractActionArgs)", true, nil, nil)
            else m.c:call("setGmFlag", true) end
            m.quebrado = m.c:call("getGmFlag") == true
            avisar_medalhao(m)
            feitas_dele = feitas_dele + 1
            L(string.format("P%d: medalhao %s da missao %d quebrado aqui (%s)", x.k, m.cod, q.id, o and "na tela" or "registro"))
        end
    end
    -- todos quebrados e a missao ainda nao notou (por exemplo, quebrados antes de ela carregar)
    local p = q.parte_moeda
    if p and not p.feita and #q.moedas > 0 then
        for _, m in ipairs(q.moedas) do if not m.quebrado then return end end
        if vez_de("contar " .. q.id) then avisar_medalhao(q.moedas[1]) end
    end
end

local function vender(q, p, n, de)
    n = math.min(n, p.max - (p.conta or 0) - (q.esperado or 0))
    if n <= 0 then return end
    q.esperado, q.esperado_em = (q.esperado or 0) + n, os.clock()
    gerente("QuestManager"):call("judgeSellItem", p.item, n)
    feitas_dele = feitas_dele + 1
    L(string.format("%s: venda de %d conta para a missao %d", de, n, q.id))
end
local function parte_venda(q) for _, p in ipairs(q.partes) do if p.tipo == VENDA then return p end end end

local function aplicar()
    -- 1) vendas avisadas agora pelos outros
    local f = fila
    fila = {}
    for _, v in ipairs(f) do
        local q, e = M[v.q], est[v.k]
        local p = q and parte_venda(q)
        if p and q.fase == ANDANDO and e and vale(v.q, e.cap) then vender(q, p, v.n, "P" .. v.k) end
    end
    -- 2) o resto, pelo estado deles
    for id, x in pairs(dos_outros()) do
        local q = M[id]
        if x.papel and not q.papel and q.arq >= 0 and vez_de("papel " .. id) then
            gerente("FileManager"):call("setFileGetFlag", PAPEL + q.arq)
            L(string.format("P%d: papel da missao %d agora esta nos seus arquivos", x.k, id))
        end
        if q.fase == ANDANDO then
            for _, p in ipairs(q.partes) do
                if p.tipo == MARCA and not p.feita and (x.fim or x.bits & 1 << (p.i - 1) ~= 0) and vez_de("marca " .. id .. "." .. p.i) then
                    local sf = gerente("ScenarioFlagManager")
                    if sf:call("checkFlag(System.Guid)", p.guid) then -- a marca ja estava ligada e a missao nao notou
                        gerente("QuestManager"):call("get_JudgeSystem"):call("judge(System.Guid)", p.guid)
                    else sf:call("requestSetFlag(System.Guid, System.Boolean)", p.guid, true) end
                    feitas_dele = feitas_dele + 1
                    L(string.format("P%d: parte %d da missao %d feita", x.k, p.i, id))
                elseif p.tipo == VENDA and not p.feita then
                    -- a conta dele so vale se continuar maior por 5 s: antes disso o aviso da venda pode estar a caminho
                    local alvo = x.fim and p.max or math.min(x.conta, p.max)
                    if alvo > (p.conta or 0) and (q.esperado or 0) == 0 then
                        a_mais[id] = a_mais[id] or os.clock()
                        if os.clock() - a_mais[id] > 5 then a_mais[id] = nil; vender(q, p, alvo - (p.conta or 0), "P" .. x.k .. " (conta dele)") end
                    else a_mais[id] = nil end
                end
            end
            if q.moedas then medalhoes(q, x) end
        end
    end
end

local function menu_aberto()
    if coop_menu_do_jogo_aberto and coop_menu_do_jogo_aberto() then return true end
    return coop_partilha_menu_aberto and coop_partilha_menu_aberto() == true
end
local function conferir_campanha()
    local c = gerente("CampaignManager")
    capitulo = c:call("get_CurrentChapter") or 0
    local g = c:call("get_CampaignUniqueGuid"):call("ToString()")
    if g == campanha or g:find("^0+%-0+%-") then return end
    -- jogo novo: o estado do outro ainda e o do jogo que ele estava jogando; espera ele tambem comecar o novo
    if campanha and c:call("get_SaveCount") == 0 and ORDEM[capitulo] == 3 then segura_ate = os.clock() + 300; L("jogo novo: 5 min sem receber missoes dos outros") end
    campanha = g
    esquecer()
end

local prox, prox_ap = 0, 0
local function passo()
    local agora = os.clock()
    receber()
    if agora < prox then return end
    prox = agora + 0.4
    local cm = gerente("CharacterManager")
    if not (cm and cm:call("getPlayerContextRef")) then leon_desde, texto = nil, nil; return end
    if not leon_desde then leon_desde = agora; for _, q in ipairs(lista) do for _, p in ipairs(q.partes) do p.conta = nil end; q.esperado = 0 end end
    if agora - leon_desde < 1.5 then return end
    conferir_campanha()
    if not leon_desde then return end
    local ordens = gerente("QuestManager"):call("get_Orders")
    local n = ordens and ordens:call("get_Count") or 0
    if n == 0 then M, lista, texto = nil, {}, nil; return end
    local a = n .. ":" .. ordens:call("get_Item", 0):get_address()
    if a ~= assinatura then assinatura = a; ler_missoes(itens(ordens)) end
    olhar()
    if not cfg.ligado then fila = {}; return end
    if gerente("GuiManager"):call("get_IsPlayingEvent") == true then cena_ate = agora + 2 end
    if agora < segura_ate then fila = {}; return end
    if agora - leon_desde < 5 or agora < cena_ate or menu_aberto() then return end
    aplicar()
end
local erro_em, ultimo_erro = -99, nil
re.on_frame(function()
    local ok, e = pcall(passo)
    if not ok then
        if tostring(e) ~= ultimo_erro or os.clock() - erro_em > 60 then ultimo_erro, erro_em = tostring(e), os.clock(); L("erro: " .. ultimo_erro) end
        assinatura, prox = nil, os.clock() + 2 -- le tudo de novo
    end
end)

-- pacote: o estado vai em todo pacote por 3 s quando muda e, parado, um pouco a cada segundo
coop_extras = coop_extras or {}
coop_extras.mq = function()
    local t = os.clock()
    if cfg.ligado and texto and (t - mudou_em < 3 or t % 1 < 0.2) then return texto end
end
coop_extras.mqv = function()
    if #vendas == 0 or not cfg.ligado then return nil end
    local l, fica = {}, {}
    for _, v in ipairs(vendas) do if os.clock() - v[4] < 2.5 then fica[#fica + 1] = v; l[#l + 1] = { v[1], v[2], v[3] } end end
    vendas = fica
    return #l > 0 and l or nil
end
function coop_missoes_estado() return M, est, capitulo, feitas_dele end -- para teste

coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() esquecer(); vendas = {} end
coop_ao_trocar_jogador = coop_ao_trocar_jogador or {}
coop_ao_trocar_jogador[#coop_ao_trocar_jogador + 1] = function(k) ultimo_n[k], est[k], vistos[k] = nil, nil, nil end
-- na hora em que o jogo aplica o save as contas mudam de valor sem ninguem vender nada
pcall(function()
    for _, mm in ipairs(sdk.find_type_definition("chainsaw.CampaignManager"):get_methods()) do
        if mm:get_name() == "onApplyLoadedGameSaveData" then sdk.hook(mm, function() end, function(r) esquecer(); vendas = {}; return r end) end
    end
end)

-- cartao para o menu F10 (quem cuida do coop_menu.lua chama coop_missoes_menu(U) ao lado de coop_partilha_menu_itens)
function coop_missoes_menu(U)
    local function T(pt, en) return coop_tr and coop_tr(pt, en) or pt end
    U.cartao("missoes", T("Pedidos do mercador", "Merchant requests"), function()
        local m, v = U.chave("missoes_lig", T("Pedidos valem para todos", "Share requests with everyone"),
            T("O papel que um pega e o que um faz contam para todos. Cada um recebe o seu prêmio no mercador.", "Notes one player takes and progress one player makes count for everyone. Each player gets their own reward from the merchant."), cfg.ligado)
        if m then coop_missoes_ligado(v) end
    end)
end
L("script carregado")
