-- RE4 Coop v51: portas com chave. Quando uma porta trancada destranca no jogo de um (a chave foi usada),
-- v79: registros (logs) gravados no maximo a cada 2 s, todos juntos, em vez de a cada linha nova (cada gravacao
-- de arquivo custa ~1 ms no quadro; no meio do tiroteio eram varias por segundo)
local jogador_eu = coop_eu or function() local cm = sdk.get_managed_singleton("chainsaw.CharacterManager"); return cm and cm:call("getPlayerContextRef") or nil end -- v120: coop_0_pecas.lua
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
-- o nome dela vai para o parceiro, e o jogo dele deixa a mesma porta como "ja aberta" (makeOpened).
-- O jogo nao grava esse "ja aberta" vindo do script, entao a lista fica em coop/portas.json
-- e o script abre de novo quando a porta carregar (por exemplo, depois de carregar o save).
local quadro = 0
local anterior = {}    -- nome -> trancada no ultimo olhar
local minhas = {}      -- portas que destrancaram aqui (vao no pacote)
-- v110: "eu abri, o parceiro estava longe e depois nao conseguiu abrir". Quem chega numa porta trancada agora PERGUNTA (campo pq), e
-- quem ja tem ela destrancada responde (campo pr = { { nome, 1 ou 0, capitulo }, ... }). Assim nao depende de os dois estarem perto, nem
-- de o aviso ter chegado na hora em que a chave foi usada. O que ja foi visto destrancado fica guardado por campanha.
local destravadas, n_destravadas = {}, 0 -- nome -> true: porta com tranca que ja vi destrancada nesta campanha
local vista_solta = {}  -- nome -> quantos olhares seguidos destrancada (so conta com a porta ja iniciada)
local pergunta = nil    -- { nome, em }: a porta trancada em que eu estou
local capitulo = 0
local sujo, salvo_em = false, -100
local abertas = {}     -- nome -> true: portas que o PARCEIRO destrancou (as minhas o proprio jogo guarda; ate a v87 elas entravam aqui)
-- v88: a historia as vezes destranca uma porta numa cena e tranca de novo depois. Antes o mod reabria (ate jogando sozinho, porque
-- a porta que voce mesmo destrancou tambem entrava na lista). Agora: destrancada e trancada de novo neste jogo = fica trancada.
local fechadas = {}    -- nome -> true: a historia trancou de novo aqui (fica na lista da campanha)
local retrancadas = {} -- as que eu tinha mandado e a historia trancou de novo (vao no pacote, campo ptf): o parceiro tira da lista dele
local de_cena = {}     -- as minhas que destrancaram numa cena, sem chave (vao no pacote, campo ptc)
local nossa = {}       -- nome -> quando o script abriu esta porta: enquanto isso, destrancada/trancada nao e a historia
local tranca_desde = {} -- nome -> ha quantos olhares esta trancada depois de ter ficado destrancada
local cena_em = -100   -- ultima vez que havia uma cena
local ligado = true
-- v2: abre no jogo do outro quando um passa (ver a parte v2 no fim). Desligado = tudo como era ate a v83.
local passar = true
local portas_perto = {} -- nome -> porta carregada agora
local txt = "portas: aguardando"
local log = {}
local function L(t) log[#log + 1] = os.date("%H:%M:%S ") .. t; if #log > 100 then table.remove(log, 1) end; coop_log_gravar("coop/portas_log.json", log) end

-- v85: uma lista por campanha (CampaignUniqueGuid, que o jogo cria em cada jogo novo e guarda no save). Jogo novo = guid novo =
-- lista vazia, sem depender de o jogo avisar que e novo. Voltar para um save antigo traz de volta a lista dele.
local ignoradas = {}   -- nome -> true: o parceiro ainda manda esta porta, mas ela e de antes (jogo anterior, ou voce limpou)
local listas = {}      -- guid -> { abertas = { nomes }, ignoradas = { nomes }, em = "data" }
local campanha = nil
local heranca = nil    -- lista das versoes antigas, que nao dizia de qual campanha era
local function nomes(t) local l = {}; for n in pairs(t) do l[#l + 1] = n end; table.sort(l); return l end
local function conjunto(l) local t = {}; for _, n in ipairs(l or {}) do if type(n) == "string" then t[n] = true end end; return t end
pcall(function()
    local s = json.load_file("coop/portas.json")
    if not s then return end
    for g, x in pairs(s.listas or {}) do if type(x) == "table" then
        -- fechadas: ate a v109 uma porta trancada que acabava de carregar contava como "a historia trancou"; aquelas listas nao servem
        listas[g] = { abertas = x.abertas or {}, ignoradas = x.ignoradas or {}, fechadas2 = x.fechadas2 or {}, minhas = x.minhas or {}, destravadas = x.destravadas or {}, em = x.em or "" } end end
    if s.listas == nil then heranca = s.abertas elseif s.heranca then heranca = s.heranca end
    if type(heranca) ~= "table" or #heranca == 0 then heranca = nil end
end)
pcall(function()
    local s = json.load_file("coop/portas_opcoes.json")
    if s and s.passar ~= nil then passar = s.passar == true end
end)
local function salvar()
    sujo, salvo_em = false, os.clock()
    if campanha then listas[campanha] = { abertas = nomes(abertas), ignoradas = nomes(ignoradas), fechadas2 = nomes(fechadas), minhas = minhas, destravadas = nomes(destravadas), em = os.date("%Y-%m-%d %H:%M") } end
    local g = nomes(listas)
    if #g > 40 then
        table.sort(g, function(a, b) return listas[a].em > listas[b].em end)
        for i = 41, #g do if g[i] ~= campanha then listas[g[i]] = nil end end
    end
    pcall(function() json.dump_file("coop/portas.json", { listas = listas, heranca = heranca }) end)
end
-- v110: o mesmo arquivo nas versoes de 2 e de 4 jogadores. Pacotes de quem esta conectado agora: na de 4 vem do coop_outros; na de 2, o do
-- parceiro. O primeiro que o posicao.lua le depois de abrir o mod e o arquivo que ficou da ultima sessao: so vale a partir do segundo.
local function pacotes_vivos(seg)
    if coop_outros then return coop_outros(seg or 3) end
    local r = coop_ler_remoto and coop_ler_remoto()
    if r and (coop_remoto_seq or 0) >= 2 and coop_remoto_chegou and os.clock() - coop_remoto_chegou < (seg or 3) then return { { k = 2, r = r } } end
    return {}
end
local function quem(J) return coop_outros and "P" .. J.k or "parceiro" end
-- todas as portas que alguem esta mandando agora
local function mandadas(l) local t = {}; for _, J in ipairs(l) do for n in pairs(conjunto(type(J.r.pt) == "table" and J.r.pt or nil)) do t[n] = true end end return t end
-- o que os outros estao mandando agora e que nao esta na lista: e de antes, ate pararem de mandar
local function ignorar_as_do_parceiro()
    for n in pairs(mandadas(pacotes_vivos())) do if not abertas[n] then ignoradas[n] = true end end
end

function coop_lista_portas() return minhas end
function coop_portas_ligado(v) if v ~= nil then ligado = v end; return ligado end
local function tirar(l, n) for i = #l, 1, -1 do if l[i] == n then table.remove(l, i) end end end
local function por(l, n) tirar(l, n); l[#l + 1] = n; if #l > 30 then table.remove(l, 1) end end
local function esquecer() minhas, retrancadas, de_cena, nossa, tranca_desde, destravadas, n_destravadas, vista_solta, pergunta = {}, {}, {}, {}, {}, {}, 0, {}, nil end
local function por_destravada(n) if not destravadas[n] and n_destravadas < 250 then destravadas[n] = true; n_destravadas = n_destravadas + 1; sujo = true end end
local function tirar_destravada(n) if destravadas[n] then destravadas[n] = nil; n_destravadas = n_destravadas - 1; sujo = true end end
function coop_portas_limpar() abertas = {}; minhas = {}; de_cena = {}; destravadas, n_destravadas, vista_solta = {}, 0, {}; ignoradas = {}; fechadas = {}; ignorar_as_do_parceiro(); salvar(); L("lista limpa") end
function coop_portas_qtd() local n = 0; for _ in pairs(abertas) do n = n + 1 end; return n end

-- chamada com o Leon na tela: se a campanha aberta mudou, troca de lista
local function conferir_campanha()
    local ok, g, novo, cap = pcall(function()
        local c = sdk.get_managed_singleton("chainsaw.CampaignManager")
        local cap = c:call("get_CurrentChapter")
        return c:call("get_CampaignUniqueGuid"):call("ToString()"), c:call("get_SaveCount") == 0 and cap % 10000 <= 1100, cap
    end)
    if ok and type(cap) == "number" then capitulo = cap end
    if not ok or type(g) ~= "string" or g == campanha or g:find("^0+%-") then return end
    local trocou = campanha ~= nil -- trocou de jogo com o mod aberto: o parceiro ainda pode estar mandando as portas do outro
    if trocou then esquecer() end
    campanha, anterior, fechadas, vista_solta = g, {}, {}, {}
    local x = listas[g]
    if x then
        abertas, ignoradas, fechadas = conjunto(x.abertas), conjunto(x.ignoradas), conjunto(x.fechadas2)
        destravadas, n_destravadas, minhas = conjunto(x.destravadas), 0, {}
        for _ in pairs(destravadas) do n_destravadas = n_destravadas + 1 end
        for _, n in ipairs(x.minhas) do if type(n) == "string" and #minhas < 30 then minhas[#minhas + 1] = n end end
        if trocou then ignorar_as_do_parceiro() end
        L("campanha " .. g:sub(1, 8) .. ": " .. coop_portas_qtd() .. " porta(s) na lista dela")
        return
    end
    if heranca and not novo then
        abertas, ignoradas, heranca = conjunto(heranca), {}, nil
        if trocou then ignorar_as_do_parceiro() end
        L("campanha " .. g:sub(1, 8) .. ": ficou com a lista da versao antiga")
    else
        abertas, ignoradas = {}, {}
        if novo or trocou then ignorar_as_do_parceiro() end
        L((novo and "jogo novo " or "campanha ") .. g:sub(1, 8) .. ": lista vazia")
    end
    salvar()
end

-- v88: o parceiro manda a porta, e a historia ja trancou ela aqui. So vale se ele destrancou com a chave (nao numa cena).
local function recusada(n, r)
    if not fechadas[n] then return false end
    if type(r.ptc) ~= "table" then return true end -- parceiro numa versao antiga: nao da para saber
    for _, x in ipairs(r.ptc) do if x == n then return true end end
    return false
end
-- o jogo daqui destrancou (voce usou a chave, abriu por dentro ou foi uma cena)
local function destrancou_aqui(nome)
    tranca_desde[nome] = nil
    tirar(retrancadas, nome)
    por_destravada(nome)
    if fechadas[nome] then fechadas[nome] = nil end
    por(minhas, nome) -- v110: tambem quando o parceiro ja tinha aberto (se ele voltar um save, a dele tranca de novo)
    local cena = os.clock() - cena_em < 4
    if cena then por(de_cena, nome) else tirar(de_cena, nome) end
    salvar()
    L("voce destrancou " .. nome .. (cena and " (numa cena)" or ""))
end
-- estava destrancada e o jogo daqui trancou de novo
local function trancou_aqui(nome)
    tirar(minhas, nome); tirar(de_cena, nome); por(retrancadas, nome); tirar_destravada(nome); vista_solta[nome] = nil
    abertas[nome], fechadas[nome] = nil, true
    salvar()
    L("a historia trancou de novo, fica trancada: " .. nome)
end
-- trancada, mas eu tinha guardado que ela estava destrancada, e desde que carregou aqui ela nunca esteve: o save aberto e de antes
local function save_de_antes(nome)
    tirar(minhas, nome); tirar(de_cena, nome); tirar_destravada(nome); sujo = true
    L("trancada neste save: " .. nome)
end
-- v110: responde se a porta esta destrancada aqui (1), ou nao / nao sei (0)
local function esta_solta(nome)
    local o = portas_perto[nome]
    if o then
        local ok, t = pcall(function() if o.d:read_qword(0x10) == 0 then return nil end return o.d:call("get_IsLocked") end)
        if ok and t ~= nil then return t == false and 1 or 0 end
    end
    return destravadas[nome] and 1 or 0
end
local function r0(v) return math.floor(v + 0.5) end
-- guarda a porta para olhar a cada quadro (so contas simples; o resto da busca continua 1 vez por segundo)
local function registrar(lista, d, go, nome, grande)
    if d:call("get_HasInitialized") ~= true then return end -- copia que o jogo guarda sem usar
    local tr = go:call("get_Transform")
    local p, q = tr:call("get_Position"), tr:call("get_Rotation")
    local o = { d = d, nome = nome, grande = grande, x = p.x, y = p.y, z = p.z, cx = p.x, cz = p.z,
        fx = 2 * (q.x * q.z + q.w * q.y), fz = 1 - 2 * (q.x * q.x + q.y * q.y) }
    if not grande then
        local u = d:get_field("Userdata")
        o.seg = u:get_field("SecClose")
        o.v_anda, o.v_corre = u:get_field("OpenStartSpeed"), u:get_field("OpenStartSpeedRun")
        pcall(function() -- meio da folha (a posicao da porta e a dobradica)
            local c = sdk.find_type_definition("chainsaw.GmDoorBase"):get_method("calcDoorCenterPosition(via.GameObject)"):call(nil, go)
            if math.abs(c.x - p.x) < 4 and math.abs(c.z - p.z) < 4 then o.cx, o.cz = c.x, c.z end
        end)
    end
    lista[nome] = o
end

local devo_olhar = false
re.on_frame(function()
    quadro = quadro + 1
    if (quadro + 30) % 60 == 0 then devo_olhar = true end -- v53: desencontrado das outras tarefas periodicas
    if not devo_olhar or (coop_vez and not coop_vez()) then return end -- outra busca neste quadro: olha no proximo
    devo_olhar = false
    local ok, e = pcall(function()
        local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
        if not (cm and cm:call("getPlayerContextRef")) then anterior, tranca_desde, vista_solta = {}, {}, {}; return end
        conferir_campanha()
        -- o que o parceiro destrancou
        local todos = pacotes_vivos()
        if #todos > 0 and next(ignoradas) then -- pararam de mandar: se alguem destrancar de novo, ja e deste jogo
            local ainda, mudou = mandadas(todos), false
            for n in pairs(ignoradas) do if not ainda[n] then ignoradas[n] = nil; mudou = true end end
            if mudou then salvar() end
        end
        -- a historia trancou de novo no jogo de alguem: deixa de abrir aqui, e o "destrancou" dos outros nao vale mais para ela
        local retr = {}
        for _, J in ipairs(todos) do for n in pairs(conjunto(type(J.r.ptf) == "table" and J.r.ptf or nil)) do retr[n] = quem(J) end end
        for _, J in ipairs(todos) do
            local r = J.r
            if ligado and type(r.pt) == "table" then
                for _, n in ipairs(r.pt) do
                    if type(n) == "string" and not abertas[n] and not ignoradas[n] and not retr[n] and not recusada(n, r) then
                        abertas[n], fechadas[n] = true, nil; salvar(); L(quem(J) .. " destrancou " .. n)
                    end
                end
            end
        end
        for n, k in pairs(retr) do if abertas[n] then abertas[n] = nil; salvar(); L("trancada de novo no jogo do " .. k .. ": " .. n) end end
        local scene = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
        local comps = scene:call("findComponents(System.Type)", sdk.typeof("chainsaw.GmDoor"))
        local vistas, trancadas = 0, 0
        local novas = {}
        for _, d in ipairs(comps and comps:get_elements() or {}) do
            local go = d:call("get_GameObject")
            -- nome da porta: o nome do objeto tem letras estranhas, entao fica so letras e numeros,
            -- mais a posicao (varias portas tem o mesmo comeco de nome)
            local nome = nil
            pcall(function()
                local p = go:call("get_Transform"):call("get_Position")
                nome = (go:call("get_Name"):gsub("[^%w_]", "")) .. string.format("@%d,%d,%d", math.floor(p.x + 0.5), math.floor(p.y + 0.5), math.floor(p.z + 0.5))
            end)
            -- v110: get_IsLocked e a conta de verdade. O _WasLocked comeca falso e so fica certo depois que a porta anda um quadro:
            -- porta trancada que acabava de carregar parecia ter trancado de novo
            local tr = nil
            if d:call("get_HasInitialized") == true then tr = d:call("get_IsLocked") end
            if nome and passar then pcall(registrar, novas, d, go, nome, false) end
            if nome and tr ~= nil then
                vistas = vistas + 1
                if tr then trancadas = trancadas + 1 end
                -- aberta pelo script ha pouco: o que a tranca mostrar agora e coisa nossa. Se 10 s depois ela esta fechada e
                -- destrancada, foi o jogo.
                local sq = nossa[nome]
                if sq and sq > 0 and os.clock() - sq > 10 and d:call("get_IsOpen") ~= true then nossa[nome], sq = nil, nil end
                if not sq then
                    -- destrancou aqui agora: avisa o parceiro
                    if anterior[nome] == true and tr == false then destrancou_aqui(nome) end
                    if tr == false then
                        tranca_desde[nome] = nil
                        vista_solta[nome] = (vista_solta[nome] or 0) + 1
                        if not destravadas[nome] and d:get_field("_OptionLock") ~= nil then por_destravada(nome) end
                    elseif (vista_solta[nome] or 0) >= 3 or destravadas[nome] then
                        -- trancada depois de ter ficado destrancada: 5 olhares seguidos (5 s), para nao confundir com a area recarregando
                        local k = (tranca_desde[nome] or 0) + 1
                        tranca_desde[nome] = k
                        if k >= 5 then
                            tranca_desde[nome] = nil
                            if (vista_solta[nome] or 0) >= 3 then trancou_aqui(nome) else save_de_antes(nome) end
                        end
                    else vista_solta[nome] = nil end
                end
                -- trancada aqui, mas destrancada pelo parceiro (ou antes de carregar o save): abre
                -- v2: com "abrir ao passar" ligado, ela abre quando um dos dois chega e fecha pelo timer (parte v2)
                if tr == true and abertas[nome] and ligado and not passar then
                    -- a chave "usada" na porta, a porta "ja aberta" e a anotacao de trancada desligada:
                    -- so o makeOpened deixava ela trancar de novo depois que voce passava
                    pcall(function() d:call("onUnlockUseKey(chainsaw.GmGateBase.DoorSide)", 0) end)
                    local okm, em = pcall(function() return d:call("makeOpened()") end)
                    pcall(function() d:set_field("_WasLocked", false) end)
                    nossa[nome] = -1 -- a marca de destrancada e do script, para sempre
                    L("abrindo " .. nome .. ": " .. (okm and "ok" or ("erro " .. tostring(em))))
                    tr = false
                end
                anterior[nome] = tr or nossa[nome] ~= nil -- aberta pelo script conta como trancada
            end
        end
        if passar then
            local g = scene:call("findComponents(System.Type)", sdk.typeof("chainsaw.GmBigDoor"))
            for _, d in ipairs(g and g:get_elements() or {}) do
                pcall(function()
                    local go = d:call("get_GameObject")
                    local p = go:call("get_Transform"):call("get_Position")
                    registrar(novas, d, go, (go:call("get_Name"):gsub("[^%w_]", "")) .. string.format("@%d,%d,%d", r0(p.x), r0(p.y), r0(p.z)), true)
                end)
            end
            portas_perto = novas
        end
        if sujo and os.clock() - salvo_em > 5 then salvar() end
        txt = string.format("portas: %d vistas, %d trancadas, %d abertas pelo co-op", vistas, trancadas, coop_portas_qtd())
    end)
    if not ok then txt = "portas erro: " .. tostring(e) end
end)

re.on_frame(function()
    if not coop_hud_limpo then draw.text(txt, 20, 168, 0xFFE8A86A) end
end)

-- ============================================================================================================
-- v2: "quando um passa, a porta abre no jogo do outro como se fosse ele passando, e o timer do jogo fecha".
-- Como o jogo faz: a porta comum (GmDoor) abre quando setOpen(lado, ninguem_empurrando) liga a marca "aberta"; o
-- updateOpen gira a folha, toca o som e conta _CloseTimer (Userdata.SecClose). Cada quadro com alguem no vao liga
-- _KeepOpen e o timer volta ao comeco. Com o vao livre o timer acaba e a propria porta fecha.
-- Aqui: quem esta passando manda a porta no pacote (campo po). O outro PC chama o mesmo setOpen e liga _KeepOpen
-- enquanto o parceiro estiver no vao. Ninguem manda fechar: quem fecha e sempre o timer de cada jogo.
-- Porta dupla grande (GmBigDoor): mesma coisa pelo caminho que o jogo usa quando um NPC abre (IsEmNpcOpen + rotina 2),
-- mas so se existir chao dos dois lados no jogo de quem recebe. Abrir a porta NAO faz o jogo carregar a area.
-- po = { { nome, lado, abertura 0-100, sinais }, ... }  sinais: 1 = passando agora, 2 = aberta com forca, 4 = porta grande
-- ============================================================================================================
local st = {}            -- nome -> { preso, remoto, por_remoto, alvo, alvo_ate, ... }
local po_agora = nil     -- o que vai no pacote
local SOBRA = 1.5        -- s: continua mandando a abertura depois que a pessoa saiu do vao
local ECO = 0.4          -- s: depois de o parceiro segurar a porta aqui, isso nao volta para ele como se fosse eu
local M_abrir, M_lado = nil, nil
pcall(function()
    M_abrir = sdk.find_type_definition("chainsaw.GmDoor"):get_method("setOpen(chainsaw.GmGateBase.DoorSide, System.Boolean)")
    M_lado = sdk.find_type_definition("chainsaw.GmDoorBase"):get_method("calcSide(via.GameObject, chainsaw.CharacterContext)")
end)

function coop_portas_passar(v)
    if v ~= nil and v ~= passar then
        passar = v == true; st, po_agora = {}, nil
        pcall(function() json.dump_file("coop/portas_opcoes.json", { passar = passar }) end)
        L("abrir para os dois ao passar: " .. (passar and "ligado" or "desligado"))
    end
    return passar
end
coop_extras = coop_extras or {}
coop_extras.po = function() return passar and po_agora or nil end
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() st, po_agora, portas_perto, anterior, tranca_desde, nossa, vista_solta, pergunta = {}, nil, {}, {}, {}, {}, {}, nil end
coop_extras.ptf = function() return #retrancadas > 0 and retrancadas or nil end
coop_extras.ptc = function() return #de_cena > 0 and de_cena or { "" } end -- lista vazia viraria null no JSON (parece versao antiga)

-- v110: pergunta e resposta sobre a porta trancada em que alguem parou
coop_extras.pq = function() return pergunta and os.clock() - pergunta[2] < 1 and pergunta[1] or nil end
coop_extras.pr = function()
    local l, ja = nil, {}
    if not ligado then return nil end
    for _, J in ipairs(pacotes_vivos(1)) do
        local n = J.r.pq
        if type(n) == "string" and not ja[n] then ja[n] = true; l = l or {}; l[#l + 1] = { n, esta_solta(n), capitulo } end
    end
    return l
end
local dito_nao = {}
local function resposta(nome)
    if abertas[nome] then return true end
    local motivo = nil
    for _, J in ipairs(pacotes_vivos(1)) do
        for _, x in ipairs(type(J.r.pr) == "table" and J.r.pr or {}) do
            if type(x) == "table" and x[1] == nome and x[2] == 1 then
                motivo = fechadas[nome] and "a historia trancou ela no seu jogo" or ignoradas[nome] and x[3] ~= capitulo and "ele esta em outra parte da historia" or nil
                if not motivo then
                    abertas[nome], ignoradas[nome], dito_nao[nome] = true, nil, nil
                    salvar()
                    L("ja estava destrancada no jogo do " .. quem(J) .. ": " .. nome)
                    return true
                end
            end
        end
    end
    if motivo and not dito_nao[nome] then dito_nao[nome] = true; L("aberta no jogo do parceiro, mas " .. motivo .. ": " .. nome) end
    return false
end
local function perguntar(nome, dist, agora)
    if pergunta and pergunta[1] ~= nome and agora - pergunta[2] < 0.5 and pergunta[3] < dist then return end
    pergunta = { nome, agora, dist }
end

local function estado(nome) local s = st[nome]; if not s then s = {}; st[nome] = s end; return s end
local function viva(o) return o.d:read_qword(0x10) ~= 0 end   -- a porta ainda existe no jogo (area nao descarregou)
local function avisar_uma(s, chave, t) if s[chave] then return end; s[chave] = true; L(t) end

-- porta comum: abre pelo comando do proprio jogo
local function abrir_comum(o, s, lado, forte, agora)
    if s.pedi and agora - s.pedi < 0.5 then return end
    s.pedi = agora
    if nossa[o.nome] ~= -1 then nossa[o.nome] = agora end
    M_abrir:call(o.d, lado, forte)
end

-- ---------------------------------------------------------------- o que EU estou passando
local function olhar_comum(o, s, dist, agora, lista)
    local d = o.d
    if d:get_field("_Routine") ~= 1 or d:call("get_IsOpen") ~= true then
        s.aberta, s.por_remoto, s.preso = nil, nil, nil
        return
    end
    if not s.aberta then
        s.aberta = agora
        s.forte = d:get_field("IsKickOpen") == true or (o.v_corre > o.v_anda and d:get_field("_OpenSpeed") > (o.v_anda + o.v_corre) / 2)
    end
    -- timer cheio = alguem no vao agora (ou acabou de abrir). Se foi o parceiro que segurou, nao conta como eu.
    if d:get_field("_CloseTimer") >= o.seg and dist <= 2.5 and not (s.remoto and agora - s.remoto < ECO) then s.preso = agora end
    if s.preso and agora - s.preso < SOBRA and #lista < 4 then
        local sinais = (agora - s.preso < 0.25 and 1 or 0) + (s.forte and 2 or 0)
        lista[#lista + 1] = { o.nome, d:call("get_OpenSide"), math.floor(d:get_field("_OpenValue") + 0.5), sinais }
    end
end
local function no_vao(o, p)
    local dx, dz = p.x - o.x, p.z - o.z
    return math.abs(dx * o.fx + dz * o.fz) < 1.0 and math.abs(dx * o.fz - dz * o.fx) < 1.8
end
local function olhar_grande(o, s, dist, p, agora, lista)
    local d = o.d
    local rot = d:get_field("_Routine")
    if rot ~= 2 and rot ~= 3 then
        if rot == 0 then s.por_remoto, s.preso = nil, nil end
        return
    end
    if s.remoto and agora - s.remoto < ECO then return end
    local eu
    if s.por_remoto or d:get_field("IsEmNpcOpen") == true then eu = no_vao(o, p) -- outro abriu: so conta se estou cruzando
    else eu = dist <= 4 and (rot == 2 or d:get_field("IsAnyOneCloseToDoor") > 0) end
    if eu then s.preso = agora end
    if s.preso and agora - s.preso < 0.25 and #lista < 4 then
        lista[#lista + 1] = { o.nome, d:get_field("Front") == true and 1 or 0, 100, 5 }
    end
end

-- ---------------------------------------------------------------- o que o PARCEIRO esta passando
local function pode_trancada(nome, r)
    if not ligado then return false end
    if abertas[nome] then return true end
    if ignoradas[nome] or recusada(nome, r) then return false end
    for _, n in ipairs(r.pt or {}) do if n == nome then return true end end
    return false
end
local function receber_comum(o, s, e, r, agora)
    local d, passando = o.d, (e[4] & 1) == 1
    local rot, aberta = d:get_field("_Routine"), d:call("get_IsOpen") == true
    if passando then
        if not aberta and rot ~= 1 then
            if d:call("get_IsLocked") == true and not pode_trancada(o.nome, r) then avisar_uma(s, "l_tranca", "parceiro passou, mas aqui esta trancada: " .. o.nome); return end
            if d:call("checkSleep") == true or d:call("get_IsHide") == true then avisar_uma(s, "l_sono", "parceiro passou, mas aqui o jogo ainda nao libera: " .. o.nome); return end
            if not s.pedi or agora - s.pedi >= 0.5 then L("parceiro passou por " .. o.nome .. ": abrindo") end
            abrir_comum(o, s, e[2] == 1 and 1 or 0, (e[4] & 2) == 2, agora)
            s.por_remoto = true
        end
        s.remoto = agora
        if rot == 1 then d:set_field("_KeepOpen", true) end -- o mesmo que ter alguem no vao
    end
    s.alvo, s.alvo_ate, s.alvo_lado = e[3], agora + 2, e[2]
end
local function seguir_abertura(o, s, agora)
    if not s.alvo_ate then return end
    local d = o.d
    if agora > s.alvo_ate then s.alvo_ate = nil; return end
    if d:get_field("_Routine") ~= 1 or d:call("get_IsOpen") ~= true or d:call("get_OpenSide") ~= s.alvo_lado then return end
    if (d:get_field("<Rno0>k__BackingField") or 0) < 1 then return end -- o jogo ainda nao comecou a abrir
    local v, alvo = d:get_field("_OpenValue"), math.min(s.alvo, 99)    -- os 100 (e o fim da abertura) ficam com o jogo
    if v < alvo then d:set_field("_OpenValue", math.min(alvo, v + (alvo - v) * 0.2 + 0.5)) end
end
local function chao_dos_dois_lados(o)
    if not coop_chao or (coop_areas_prontas and not coop_areas_prontas()) then return false end
    for _, k in ipairs({ -2.5, -1.5, 1.5, 2.5 }) do
        if not coop_chao(o.x + o.fx * k, o.y, o.z + o.fz * k, 3) then return false end
    end
    return true
end
local function receber_grande(o, s, e, agora)
    if (e[4] & 1) == 0 then return end
    local d = o.d
    local rot = d:get_field("_Routine")
    if rot == 0 then
        if s.tentei and agora - s.tentei < 0.3 then return end
        s.tentei = agora
        if d:call("get_IsLocked") == true and not abertas[o.nome] or d:call("get_IsSafetyLock") == true then avisar_uma(s, "l_tranca", "parceiro passou, mas aqui a porta grande esta trancada: " .. o.nome); return end
        if d:call("checkSleep") == true then return end
        if d:call("get__UserContextID") ~= nil or d:get_field("IsOpen") == true then return end -- o Leon daqui ja esta usando
        if not chao_dos_dois_lados(o) then avisar_uma(s, "l_chao", "porta grande fechada: a area do outro lado nao esta carregada aqui: " .. o.nome); return end
        d:set_field("Front", e[2] == 1)
        d:set_field("IsOpen", true)
        d:set_field("IsEmNpcOpen", true)
        d:call("set_Routine(chainsaw.GmBigDoor.RoutineType)", 2)
        s.remoto, s.por_remoto = agora, true
        L("parceiro passou pela porta grande " .. o.nome .. ": abrindo")
    elseif rot == 2 or rot == 3 then
        s.remoto = agora
        d:set_field("IsAnyOneCloseToDoor", 2) -- o que o sensor da porta faz com alguem perto
    end
end

-- porta de chave que o parceiro destrancou: abre quando VOCE chega nela e fecha pelo timer (antes ficava aberta sempre)
-- v110: se ela fechou com voce ainda por perto (parou, lutou, voltou), abre de novo assim que voce andar. Antes so abria uma vez ate voce
-- se afastar 2,5 m. E, se o seu jogo ainda nao sabe que ele destrancou, pergunta.
local function chave_do_parceiro(o, s, ctx, p, dist, agora)
    if dist > 2.5 then s.ja_abri, s.fechou = nil, nil end
    if not ligado or dist > 3.2 then return end
    local d = o.d
    if d:call("get_IsOpen") == true or d:get_field("_Routine") == 1 then s.fechou = nil; return end
    if d:call("get_IsLocked") ~= true then return end
    if not resposta(o.nome) then perguntar(o.nome, dist, agora); return end
    if dist > 1.7 then return end
    if s.ja_abri then
        if not s.fechou then s.fechou = { agora, p.x, p.z }; return end
        local dx, dz = p.x - s.fechou[2], p.z - s.fechou[3]
        if agora - s.fechou[1] < 1 or dx * dx + dz * dz < 0.09 then return end
    end
    s.ja_abri, s.fechou = true, nil
    abrir_comum(o, s, M_lado:call(nil, d:call("get_GameObject"), ctx), true, agora)
    L("abrindo para voce (o parceiro destrancou): " .. o.nome)
end
-- porta dupla com chave: mesma pergunta; abre pelo caminho do NPC, so com chao dos dois lados
local function chave_grande(o, s, p, dist, agora)
    if dist > 4 then s.ja_abri = nil end
    if not ligado or dist > 3.5 then return end
    local d = o.d
    if d:get_field("_Routine") ~= 0 or d:call("get_IsLocked") ~= true or d:call("get_IsSafetyLock") == true then return end
    if not resposta(o.nome) then perguntar(o.nome, dist, agora); return end
    if dist > 2.2 or s.ja_abri and agora - s.ja_abri < 4 or d:call("checkSleep") == true or d:call("get__UserContextID") ~= nil then return end
    if not chao_dos_dois_lados(o) then avisar_uma(s, "l_chao2", "porta grande com chave: a area do outro lado nao esta carregada: " .. o.nome); return end
    s.ja_abri = agora
    d:set_field("Front", (p.x - o.x) * o.fx + (p.z - o.z) * o.fz > 0)
    d:set_field("IsOpen", true)
    d:set_field("IsEmNpcOpen", true)
    d:call("set_Routine(chainsaw.GmBigDoor.RoutineType)", 2)
    L("abrindo a porta grande para voce (o parceiro destrancou): " .. o.nome)
end

re.on_frame(function() -- v88: houve cena agora ha pouco? (o que destranca numa cena nao foi chave)
    if quadro % 10 ~= 0 then return end
    local ok, v = pcall(function() return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") end)
    if ok and v == true then cena_em = os.clock() end
end)

local erros = 0
re.on_frame(function()
    if not passar or not M_abrir then return end
    local ok, e = pcall(function()
        local ctx = jogador_eu()
        local p = ctx and ctx:call("get_Position")
        if not p then po_agora, portas_perto = nil, {}; return end
        local agora, lista = os.clock(), {}
        -- os outros (so pacote recente: se a conexao cair, para de segurar a porta)
        for _, J in ipairs(pacotes_vivos(0.5)) do
            local r = J.r
            for i = 1, math.min(type(r.po) == "table" and #r.po or 0, 4) do
                local x = r.po[i]
                local o = type(x) == "table" and portas_perto[x[1]]
                if o and type(x[2]) == "number" and type(x[3]) == "number" and type(x[4]) == "number" and x[4] % 1 == 0 and viva(o) then
                    if o.grande then receber_grande(o, estado(o.nome), x, agora) else receber_comum(o, estado(o.nome), x, r, agora) end
                end
            end
        end
        for nome, o in pairs(portas_perto) do
            local dx, dy, dz = p.x - o.cx, p.y - o.y, p.z - o.cz
            local dist = math.abs(dy) < 2.5 and math.sqrt(dx * dx + dz * dz) or 999
            local s = st[nome]
            if (s or dist < 5) and viva(o) then
                s = s or estado(nome)
                if o.grande then
                    chave_grande(o, s, p, dist, agora)
                    olhar_grande(o, s, dist, p, agora, lista)
                else
                    chave_do_parceiro(o, s, ctx, p, dist, agora)
                    olhar_comum(o, s, dist, agora, lista)
                    seguir_abertura(o, s, agora)
                end
            end
        end
        po_agora = #lista > 0 and lista or nil
    end)
    if not ok then
        po_agora = nil
        erros = erros + 1
        if erros <= 5 then L("erro ao passar: " .. tostring(e)) end
    end
end)
