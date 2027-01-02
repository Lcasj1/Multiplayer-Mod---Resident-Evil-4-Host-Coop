-- v111: nenhuma copia fica parada no cenario.
-- O corpo do personagem trocado (F10) e os bonecos dos outros sao objetos que o co-op cria. Todo objeto criado entra numa lista, e o que
-- nenhum script esta usando some sozinho. So mexe no que o proprio co-op criou.
-- v119: some de verdade. Antes o objeto antigo so ficava escondido: a malha, as juntas e as texturas dele continuavam na memoria ate fechar o
-- jogo, uma copia a cada troca de roupa, de area ou save. Agora, uns segundos depois de escondido, o jogo o apaga.
-- E os arquivos (malhas e materiais): antes cada um ficava preso para sempre; agora o que ninguem usa ha 2 minutos volta para o jogo.
-- v120: quem e o jogador, lido uma vez por quadro. Uns 15 scripts perguntavam a mesma coisa ao jogo no mesmo instante (gerente, jogador, corpo).
-- A resposta so e guardada enquanto os scripts rodam um atras do outro no re.on_frame: este arquivo abre a passada (e o primeiro) e o
-- posicao.lua fecha (e o ultimo). Nesse tempo o jogo esta parado esperando, entao nada pode mudar. Fora dela, sempre pergunta de novo.
local aberto, eu_lido, eu_ctx, co_lido, eu_corpo, tr_lido, eu_tr, eu_pasta = false, false, nil, false, nil, false, nil, nil
function coop_eu() -- o ctx do jogador, ou nil
    if aberto and eu_lido then return eu_ctx end
    local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
    local c = cm and cm:call("getPlayerContextRef") or nil
    if aberto then eu_ctx, eu_lido = c, true end
    return c
end
function coop_eu_corpo(tudo) -- o corpo dele, ou nil; tudo = tambem o Transform e a pasta
    local g
    if aberto and co_lido then g = eu_corpo
    else
        local c = coop_eu()
        g = c and c:call("get_BodyGameObject") or nil
        if aberto then eu_corpo, co_lido = g, true end
    end
    if not tudo or not g then return g end
    if aberto and tr_lido then return g, eu_tr, eu_pasta end
    local t, p = g:call("get_Transform"), g:call("get_Folder")
    if aberto then eu_tr, eu_pasta, tr_lido = t, p, true end
    return g, t, p
end
function coop_eu_fim() aberto, eu_lido, co_lido, tr_lido, eu_ctx, eu_corpo, eu_tr, eu_pasta = false, false, false, false, nil, nil, nil, nil end
re.on_frame(function() coop_eu_fim(); aberto = true end)
-- ===== v121: a limpeza de memoria dos scripts em fatias pequenas =====
-- O REFramework limpa a memoria dos scripts no modo "geracional": quase sempre rapido, mas de tempos em tempos limpa tudo de uma vez num quadro so
-- (uma travadinha de 15 a 30 ms, e mais vezes quanto mais amigos). Em fatias, nenhum quadro passa de uns poucos ms.
-- E o REFramework de antes de 22/11/2026 (o 1.5.9.1 do Nexus tambem) tem um defeito nesse modo: solta objetos do jogo que os scripts ainda usam.
-- O mod guarda uns tantos por amigo, entao com 3 e 4 jogadores o risco crescia. Em fatias, o defeito nao acontece.
local lua_piso, lua_cresceu = nil, false
local function em_fatias()
    local m = collectgarbage("count")
    if coop_quadro > 0 then lua_piso = math.min(lua_piso or m, m) end -- no jogo real: 8 a 17 MB
    if lua_piso and m > lua_piso * 3 + 80000 then lua_cresceu = true end -- as fatias nao deram conta (um Lua mais novo, outro mod): volta ao modo do REFramework
    if lua_cresceu then collectgarbage("generational", 1, 100) else collectgarbage("incremental", 150, 12) end
end
coop_quadro = 0 -- conta os quadros, tambem para os bonecos se revezarem (coop_clone_multi.lua)
pcall(em_fatias)
re.on_frame(function()
    coop_quadro = coop_quadro + 1
    if coop_quadro % 600 == 1 then pcall(em_fatias) end -- outro mod pode ter trocado o modo
end)
-- qual REFramework e este. Velho = feito antes de 22/11/2026
coop_refw_velho, coop_refw_txt = false, "?"
pcall(function()
    local data = reframework:get_build_date()
    coop_refw_txt = tostring(data)
    local d, m, a = coop_refw_txt:match("^(%d+)%.(%d+)%.(%d%d%d%d)")
    if a then coop_refw_velho = a * 10000 + m * 100 + d < 20261122 end
    coop_refw_txt = coop_refw_txt .. " " .. tostring(reframework:get_commit_hash()):sub(1, 7)
end)
-- ===== v120: quanto pesa =====
-- Uma linha por minuto em coop/memoria_log.json: FPS, quadros lentos, quantos jogadores e os scripts que mais gastam. Conta o tempo so em 1
-- de cada 16 quadros (o relogio anda de 1 em 1 ms: vale a media do minuto). Nada na tela, e nada muda no que os scripts fazem.
local relogio = os.clock
local contando, conta_q, custo = false, 0, {}
local fps_n, fps_desde, fps_ant, fps_pior, fps_lentos = 0, relogio(), nil, 0, 0
local re_quadro, re_antes = re.on_frame, re.on_pre_application_entry
if not coop_medidor_fim and debug and debug.getinfo then -- com o medidor da tecla M ligado, quem conta e ele
    local function com_conta(f)
        local nome = "?"
        for i = 3, 7 do
            local d = debug.getinfo(i, "S")
            local n = d and tostring(d.source):match("([^\\/@]+)%.lua")
            if n then nome = n; break end
        end
        return function(...)
            if not contando then return f(...) end
            local a = relogio()
            local r = f(...)
            custo[nome] = (custo[nome] or 0) + relogio() - a
            return r
        end
    end
    re.on_frame = function(f) return re_quadro(com_conta(f)) end
    re.on_pre_application_entry = function(n, f) return re_antes(n, com_conta(f)) end
    function coop_conta_fim() re.on_frame, re.on_pre_application_entry, coop_conta_fim = re_quadro, re_antes, nil end -- o posicao.lua chama no fim
end
re_quadro(function() -- o primeiro do quadro
    if coop_conta_fim then coop_conta_fim() end
    local a = relogio()
    if fps_ant then
        local d = a - fps_ant
        fps_n = fps_n + 1
        if d > fps_pior then fps_pior = d end
        if d > 0.035 then fps_lentos = fps_lentos + 1 end
    end
    fps_ant = a
    contando = fps_n % 16 == 0
    if contando then conta_q = conta_q + 1 end
end)
local criadas_n = 0
local function peso() -- o texto do minuto, e comeca outro
    local agora = relogio()
    local l, total = {}, 0
    for n, c in pairs(custo) do l[#l + 1] = { n, c * 1000 / math.max(1, conta_q) }; total = total + c end
    table.sort(l, function(x, y) return x[2] > y[2] end)
    local t = {}
    for i = 1, math.min(5, #l) do t[i] = string.format("%s %.2f", l[i][1]:gsub("^coop_", ""), l[i][2]) end
    local ok, outros = pcall(function() return #coop_outros(3) end)
    if not ok then ok, outros = pcall(function() return coop_ler_remoto() and 1 or 0 end) end
    local s = string.format("%d jogadores, FPS %.0f, pior quadro %.0f ms, lentos %d, mod %.1f ms (%s), criadas %d", (ok and tonumber(outros) or 0) + 1,
        fps_n / math.max(0.001, agora - fps_desde), fps_pior * 1000, fps_lentos, total * 1000 / math.max(1, conta_q), table.concat(t, ", "), criadas_n)
    custo, conta_q, fps_n, fps_desde, fps_pior, fps_lentos, criadas_n = {}, 0, 0, agora, 0, 0, 0
    return s
end
re.on_pre_application_entry("UpdateBehavior", coop_eu_fim) -- so garantia, se o posicao.lua parar num erro
local lista = {}                       -- { go, dono, em, fora = escondido desde, arqs = { caminho -> arquivo que esta peca usa } }
local por_end = {}                     -- endereco do objeto -> item da lista
coop_pecas_dono = {}                   -- dono -> function() que volta { [endereco] = true } do que esta em uso
local quadro, sumiram, apagadas, falhas = 0, 0, 0, 0
local ESPERA = 4                       -- segundos entre esconder e apagar
local APAGAR = nil
pcall(function() APAGAR = sdk.find_type_definition("via.GameObject"):get_method("destroy(via.GameObject)") end)
local function vivo(go) local ok, v = pcall(function() return go:read_qword(0x20) ~= 0 end); return ok and v end
coop_peca_viva = vivo
local function some(go, nome)
    if not vivo(go) then return end
    pcall(function() go:call("set_DrawSelf", false) end)
    pcall(function() go:call("set_Name", nome or "coop_apagado") end)
end
local function apagar(go) -- true = pedido feito (o jogo apaga no fim do quadro, com tudo que esta pendurado nele)
    if not APAGAR or falhas >= 3 then return false end
    local ok, e = pcall(function() APAGAR:call(nil, go) end)
    if ok then apagadas = apagadas + 1 else falhas = falhas + 1; log.info("[coop_pecas] nao apagou: " .. tostring(e)) end
    return ok
end
-- o corpo do jogador e o mesmo ha uns segundos: nada de apagar com o jogo carregando, que ele mesmo esta tirando os objetos da area
local corpo_de_agora, corpo_desde = nil, 0
local function firme(agora)
    local ok, a = pcall(function()
        return sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef"):call("get_BodyGameObject"):get_address()
    end)
    if not ok then a = nil end
    if a ~= corpo_de_agora then corpo_de_agora, corpo_desde = a, agora end
    return a ~= nil and agora - corpo_desde >= 3
end

function coop_peca_nova(go, dono)
    if go then
        criadas_n = criadas_n + 1
        local p = { go = go, dono = dono, em = os.clock() }
        lista[#lista + 1] = p
        por_end[go:get_address()] = p
    end
    return go
end

-- ===== arquivos do jogo (malha e material) =====
local arquivos, soltos = {}, 0         -- caminho -> { h = arquivo, em = ultima vez que alguem pediu ou usou }
local GUARDAR = 120
coop_ao_soltar_arquivo = {}            -- funcoes chamadas com o caminho do arquivo que voltou para o jogo
-- de_novo = pede outra vez ao jogo, mesmo que ja esteja aqui (roupa que nasceu antes das texturas)
function coop_arquivo(caminho, tipo, de_novo)
    if not caminho then return nil end
    local a = arquivos[caminho]
    if a and not de_novo then a.em = os.clock(); return a.h end
    -- o create_holder ja segura o arquivo, e solta quando ninguem mais usa. O add_ref a mais que havia aqui nunca era devolvido
    local ok, h = pcall(function()
        local r = sdk.create_resource(tipo, caminho)
        local hh = r and r:create_holder(tipo .. "Holder")
        return hh and hh:add_ref()
    end)
    if ok and h then arquivos[caminho] = { h = h, em = os.clock() }; return h end
    return nil
end
-- a peca segura os arquivos dela ate o jogo acabar de apaga-la
function coop_peca_usa(go, caminho)
    local p, a = por_end[go:get_address()], arquivos[caminho]
    if p and a then p.arqs = p.arqs or {}; p.arqs[caminho] = a.h end
end
local de_saida = {}                    -- { em, arqs } das pecas ja apagadas
local function soltar(agora)
    for i = #de_saida, 1, -1 do if agora - de_saida[i].em > 5 then table.remove(de_saida, i) end end
    local usa = {}
    for _, p in ipairs(lista) do for c in pairs(p.arqs or {}) do usa[c] = true end end
    for _, p in ipairs(de_saida) do for c in pairs(p.arqs) do usa[c] = true end end
    for c, a in pairs(arquivos) do
        if usa[c] then a.em = agora
        elseif agora - a.em > GUARDAR then
            arquivos[c] = nil; soltos = soltos + 1
            for _, f in ipairs(coop_ao_soltar_arquivo) do pcall(f, c) end
        end
    end
end

function coop_pecas_varrer()
    local usos, resta, agora = {}, {}, os.clock()
    local pode = firme(agora)
    local function esquecer(p)
        por_end[p.go:get_address()] = nil
        if p.arqs then de_saida[#de_saida + 1] = { em = agora, arqs = p.arqs } end
    end
    for _, p in ipairs(lista) do
        local u = usos[p.dono]
        if u == nil then
            local f = coop_pecas_dono[p.dono]
            local ok, r = pcall(f or function() return {} end)
            u = ok and r or false; usos[p.dono] = u
        end
        if u == false or u[p.go:get_address()] then p.fora = nil; resta[#resta + 1] = p
        elseif agora - p.em < 0.5 then resta[#resta + 1] = p
        elseif not p.fora then p.fora = agora; sumiram = sumiram + 1; some(p.go); resta[#resta + 1] = p
        elseif not vivo(p.go) then esquecer(p) -- o jogo ja tirou, junto com a area ou com o corpo em que estava pendurado
        elseif not pode or agora - p.fora < ESPERA then
            if agora - p.fora < 1.5 then some(p.go) end -- confere mais uma vez se ficou escondido
            resta[#resta + 1] = p
        elseif apagar(p.go) or falhas >= 3 or not APAGAR then esquecer(p) -- sem conseguir apagar, fica so escondido, como antes
        else resta[#resta + 1] = p end
    end
    lista = resta
end
-- o que sobrou de antes de um "Reset scripts": tem o nome coop_lixo, que so este arquivo usa
local restos, resto_vazio = 0, 0
local function varrer_restos()
    if resto_vazio >= 2 or restos >= 400 or not APAGAR or falhas >= 3 or corpo_de_agora == nil or os.clock() - corpo_desde < 5 then return end
    local cena = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
    local go = cena and cena:call("findGameObject(System.String)", "coop_lixo")
    if not go then resto_vazio = resto_vazio + 1; return end
    restos, resto_vazio = restos + 1, 0
    apagar(go)
end
function coop_pecas_conta() return #lista, sumiram, apagadas, soltos end

-- uma linha por minuto em coop/memoria_log.json, para saber depois se algo cresce
local linhas = {}
pcall(function() -- v120: reiniciar os scripts nao apaga mais o que ja estava anotado
    local t = json.load_file("coop/memoria_log.json")
    for i = math.max(1, #t - 150), #t do if type(t[i]) == "string" then linhas[#linhas + 1] = t[i] end end
    linhas[#linhas + 1] = os.date("%d/%m %H:%M") .. " scripts carregados, REFramework " .. coop_refw_txt .. (coop_refw_velho and " (antigo)" or "")
end)
local function anotar()
    local na_tela, arqs = 0, 0
    for _, p in ipairs(lista) do if not p.fora then na_tela = na_tela + 1 end end
    for _ in pairs(arquivos) do arqs = arqs + 1 end
    linhas[#linhas + 1] = string.format("%s scripts %.1f MB, pecas %d (%d saindo), apagadas %d, restos %d, arquivos %d, devolvidos %d%s", os.date("%H:%M"),
        collectgarbage("count") / 1024, na_tela, #lista - na_tela, apagadas, restos, arqs, soltos, falhas > 0 and ", falhas " .. falhas or "")
    local ok, x = pcall(peso)
    if ok then linhas[#linhas] = linhas[#linhas] .. " | " .. x end
    if lua_cresceu then linhas[#linhas] = linhas[#linhas] .. " | limpeza no modo antigo" end
    if #linhas > 240 then table.remove(linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/memoria_log.json", linhas) end
end
local anotou = os.clock()
re.on_frame(function()
    quadro = quadro + 1
    if quadro % 30 == 7 then pcall(coop_pecas_varrer) end
    if quadro % 30 == 22 then pcall(varrer_restos) end
    if quadro % 600 == 300 then pcall(soltar, os.clock()) end
    if os.clock() - anotou > 60 then anotou = os.clock(); pcall(anotar) end
end)
re.on_script_reset(function()
    for _, p in ipairs(lista) do some(p.go, "coop_lixo") end
    lista = {}
end)

-- ===== v120: "esta numa cena?" com o corpo sendo trocado =====
-- get_IsEventLocked le um pedaco do personagem (posicao 0x10) que some enquanto um save carrega: 32 leituras invalidas no registro de 30/12, sempre
-- duas por carregamento. O REFramework segurou todas, mas e uma leitura que pode fechar o jogo. Sem esse pedaco, nem pergunta.
function coop_ctx_inteiro(ctx)
    local ok, v = pcall(function() return ctx:read_qword(0x10) end)
    return not ok or v ~= 0
end

-- ===== v120: o rastro, para o proximo crash dizer o que estava acontecendo =====
-- Poucas linhas, so quando algo que mexe em animacao, corpo ou dano comeca ou acaba. O que vem com "ja" vai para o disco ANTES de acontecer: se o
-- jogo fechar ali, a ultima linha de coop/rastro.json diz onde. O da vez anterior fica em coop/rastro_antes.json.
do
    local ARQ, trilha, sujo, gravou = "coop/rastro.json", {}, false, -10
    pcall(function() local v = json.load_file(ARQ); if type(v) == "table" and #v > 0 then json.dump_file("coop/rastro_antes.json", v) end end)
    local mao, tam = nil, 0 -- o arquivo aberto (false = nao deu: grava do jeito comum)
    local function gravar()
        sujo, gravou = false, os.clock()
        if mao then
            local ok = pcall(function()
                local s = json.dump_string(trilha, -1)
                if #s < tam then s = s .. (" "):rep(tam - #s) end
                tam = #s
                mao:seek("set", 0); assert(mao:write(s))
            end)
            if ok then return end
            pcall(function() mao:close() end); mao = false
        end
        pcall(json.dump_file, ARQ, trilha)
        if mao == nil then
            local ok, f = pcall(io.open, ARQ, "r+b")
            mao = ok and f or false
            if mao then local okt, n = pcall(function() mao:setvbuf("no"); return mao:seek("end") end); if okt then tam = n else mao = false end end
        end
    end
    function coop_rastro(m, ja)
        trilha[#trilha + 1] = os.date("%H:%M:%S ") .. m
        if #trilha > 60 then table.remove(trilha, 1) end
        sujo = true
        if ja and os.clock() - gravou > 0.1 then gravar() end
    end
    local vez, era = 0, {}
    local function mudou(nome, v) if (era[nome] or false) ~= v then era[nome] = v; coop_rastro(nome .. (v and ": comecou" or ": acabou"), true) end end
    re.on_frame(function()
        vez = vez + 1
        if vez % 10 == 3 then pcall(function()
            local ctx = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef")
            if not ctx then return end
            mudou("agarrado ou em dupla", ctx:call("get_IsJacked") == true)
            mudou("agarrao de inimigo", ctx:call("get_IsInGrappleDamage") == true)
        end) end
        if sujo and os.clock() - gravou > 1 then gravar() end
    end)
    coop_ao_carregar = coop_ao_carregar or {}
    coop_ao_carregar[#coop_ao_carregar + 1] = function() coop_rastro("save carregado") end
    -- a pedra que rola (a do celeiro): o mod nao mexe nela. Estas quatro so acontecem quando ela pega ou quase pega o jogador
    pcall(function()
        local t = sdk.find_type_definition("chainsaw.GmRollingStone")
        for m, n in pairs({ initializeGimmick = "existe nesta area", playAvoidMot = "desvio", playDamageMot = "machucou", playDeadMot = "esmagou" }) do
            local f = t:get_method(m)
            if f then sdk.hook(f, function() pcall(coop_rastro, "pedra que rola: " .. n, true) end, function(r) return r end) end
        end
    end)
end
