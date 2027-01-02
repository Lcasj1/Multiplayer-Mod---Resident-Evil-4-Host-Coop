-- v81: cutscene em dupla ou em grupo (o mesmo arquivo nas versoes de 2 e de 4 jogadores).
--  * Votar para pular: quem esta na MESMA cutscene vota segurando o botao de pular do jogo ("Pular 1/2"). A cena so pula
--    quando todos os que estao nela votaram, e pula em todos os jogos. Quem nao esta na cena nao entra na conta.
--  * Esperar os outros (desligado de fabrica): quem chega primeiro na cutscene fica com ela pausada em
--    "Esperando o parceiro 1/2" ate todos chegarem. F6 comeca sem esperar; depois de 5 min comeca sozinha (a contagem aparece na tela).
--    v110: basta UM ligar (campo w do pacote). Antes cada um valia so para si: na partida de 25/12 o convidado, com a
--    opcao desligada, chegava uns 10 s antes, a cena dele tocava sozinha, e no host ela ja contava como vista: ninguem esperava.
-- Ninguem fica preso: sem parceiro, com o parceiro numa versao antiga, sem sinal ha 3 s, fora da cena, ou se ele ja
-- viu essa cena, tudo funciona como no jogo normal. As duas coisas usam as funcoes do proprio jogo
-- (EventPauseSkipGuiBehavior: exitEvent, requestPause e requestResume, as mesmas do botao de pular e de pausar).
local op = { votar = true, esperar = false, esconder = false }
pcall(function()
    local c = json.load_file("coop/cutscene.json")
    if c then
        if c.votar ~= nil then op.votar = c.votar == true end
        if c.esperar ~= nil then op.esperar = c.esperar == true end
        if c.esconder ~= nil then op.esconder = c.esconder == true end
    end
end)
local TECLA = 0x75 -- F6
local ESPERA_MAX = 300
local ESPERA_VELHA = 20 -- a cena so esta na lista de antes do save que ele carregou: pode ser que ele ja tenha passado dela
local gui, gui_em = nil, -10        -- tela de pausar/pular do jogo e quando ela rodou pela ultima vez
local cena = nil                    -- { ids = {..}, desde, voto, espera, pausou, liberada, pulou }
local vistas = {}                   -- ids das ultimas cenas que ja vi
local vistas_antes = {}             -- as que eu tinha visto antes de carregar um save (campo so)
local soltar_vez = 0
local soltar_ate = {}               -- id -> ate quando conferir se a cena que eu parei voltou a andar
local segurou = false               -- este exitEvent virou so um voto
local passar = false                -- deixa o exitEvent do jogo passar (todos votaram)
local frame, tecla_antes = 0, false
local log_linhas = {}
local espera_de = nil               -- quem esta parado numa cutscene me esperando
local so_dele = nil                 -- v112: { ids, k, desde }: cutscene tocando no jogo de outro que aqui nao comecou

local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local function L(m)
    log_linhas[#log_linhas + 1] = os.date("%H:%M:%S") .. " " .. m
    if #log_linhas > 60 then table.remove(log_linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/cutscene_log.json", log_linhas) end
end
local function salvar() pcall(json.dump_file, "coop/cutscene.json", op) end
-- v110: o Reset scripts nao apaga o que ja foi visto (senao o parceiro que vem atras ficava esperando por uma cena que eu ja vi)
local function guid_aberto()
    local ok, g = pcall(function() return sdk.get_managed_singleton("chainsaw.CampaignManager"):call("get_CampaignUniqueGuid"):call("ToString()") end)
    return ok and type(g) == "string" and not g:find("^0+%-") and g or nil
end
local guardadas = nil
pcall(function() local v = json.load_file("coop/cutscene_vistas.json"); if v and type(v.g) == "string" and type(v.s) == "table" then guardadas = v end end)
local function guardar_vistas() local g = guid_aberto(); if g then pcall(json.dump_file, "coop/cutscene_vistas.json", { g = g, s = vistas }, -1) end end

-- cenas tocando agora (so o numero de cada uma, igual nos dois jogos)
local function tocando()
    local l = {}
    pcall(function()
        local tm = sdk.get_managed_singleton("chainsaw.TimelineEventManager")
        local p = tm:get_field("_PlayerInfoList")
        for i = 0, math.min(p:call("get_Count"), 8) - 1 do
            local x = p:call("get_Item", i)
            local s = x:call("get_CurrentStatus")
            if s and s >= 1 and s <= 6 then l[#l + 1] = x:call("get_Identifier"):call("get_ID") end
        end
    end)
    return l
end
-- v110: parar e soltar a cena pelo comando do proprio jogo (TimelineEventMediator.requestPause/requestResume). Ele so aceita parar uma
-- cena que esta tocando e so solta uma que esta parada: chamado fora de hora, nao faz nada.
local function mediador() local ok, o = pcall(function() return sdk.get_managed_singleton("chainsaw.TimelineEventMediator") end); return ok and o or nil end
local function situacao(ids) -- "parada", "tocando" ou nil
    local r = nil
    pcall(function()
        local p = sdk.get_managed_singleton("chainsaw.TimelineEventManager"):get_field("_PlayerInfoList")
        for i = 0, math.min(p:call("get_Count"), 8) - 1 do
            local x = p:call("get_Item", i)
            local id, s = x:call("get_Identifier"):call("get_ID"), x:call("get_CurrentStatus")
            for _, q in ipairs(ids) do
                if q == id then if s == 3 or s == 4 then r = "parada" elseif s == 2 and not r then r = "tocando" end end
            end
        end
    end)
    return r
end
local function parar(ids)
    local m = mediador()
    if not m then return false end
    for _, id in ipairs(ids) do pcall(function() m:call("requestPause", id) end) end
    return true
end
local function soltar(ids)
    local m = mediador()
    for _, id in ipairs(ids) do
        if m then pcall(function() m:call("requestResume", id) end) end
        soltar_ate[id] = os.clock() + 5
    end
end
local function numa_cutscene()
    if os.clock() - gui_em > 0.5 or not gui then return false end
    local ok, v = pcall(function()
        return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true and gui:call("getCurrEventType") == 1
    end)
    return ok and v
end

-- v115: esconder os parceiros enquanto a SUA cutscene toca (desligado de fabrica). Comeca so com uma cutscene de verdade e acaba no quadro
-- em que o jogo diz que nao ha mais evento nenhum: pulada, terminada, morte, area nova, save carregado ou troca de personagem no meio.
local escondendo, esc_q = false, -1
function coop_esconder_parceiros()
    if not op.esconder then escondendo = false; return false end
    if esc_q == frame then return escondendo end
    esc_q = frame
    local ok, v = pcall(function() return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true end)
    if not ok or not v then escondendo = false
    elseif not escondendo then escondendo = numa_cutscene() == true end
    return escondendo
end

local function em_comum(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for _, x in pairs(a) do for _, y in pairs(b) do if x == y then return true end end end
    return false
end
-- os outros jogadores com sinal nos ultimos 3 s: na versao de 4 vem do coop_outros; na de 2, do pacote do parceiro
local GRUPO = (coop_max_jog or 2) > 2
local function outros(seg)
    if coop_outros then return coop_outros(seg) end
    local r = coop_ler_remoto and coop_ler_remoto()
    if r and (coop_remoto_seq or 0) >= 2 and coop_remoto_chegou and os.clock() - coop_remoto_chegou < seg then return { { k = 2, r = r } } end
    return {}
end
-- como esta cada um em relacao a minha cena
local function grupo()
    local g = { n = 0, na_cena = 0, votos = 0, viram = 0, fora = 0, velhas = 0 }
    for _, J in ipairs(outros(cena and cena.jt and cena.espera and 8 or 3)) do -- v119: carregando um save, o sinal pode parar uns segundos
        local d = J.r.cs
        if type(d) == "table" then
            g.n = g.n + 1
            if cena and em_comum(cena.ids, d.i) then
                g.na_cena = g.na_cena + 1
                if d.v == 1 then g.votos = g.votos + 1; g.quer = g.quer or J.k end
            elseif cena and (em_comum(cena.ids, d.s) or cena.dl and (cena.jt and coop_juntos_nao_vem or coop_dellago_nao_vem)(J, cena.ids)) then g.viram = g.viram + 1 -- v117: na luta do lago, quem nao vem nao conta
            else
                g.fora = g.fora + 1
                if cena and em_comum(cena.ids, d.so) then g.velhas = g.velhas + 1 end
            end
            if d.e == 1 then g.espera = g.espera or J.k end
            if type(d.i) == "table" and #d.i > 0 and not (cena and em_comum(cena.ids, d.i)) and not em_comum(vistas, d.i) and not em_comum(vistas_antes, d.i) then g.so = g.so or { J.k, d.i, J.r } end
            if d.w == 1 then g.liga = true end
        end
    end
    return g
end

coop_extras = coop_extras or {}
coop_extras.cs = function()
    return { i = cena and cena.ids or nil, v = cena and cena.voto and 1 or nil, e = cena and cena.espera and 1 or nil, s = vistas,
        so = #vistas_antes > 0 and vistas_antes or nil, w = op.esperar and 1 or nil }
end

-- botao de pular segurado ate o fim: o jogo chama exitEvent. Aqui vira voto quando ha mais alguem na mesma cena.
pcall(function()
    local t = sdk.find_type_definition("chainsaw.EventPauseSkipGuiBehavior")
    sdk.hook(t:get_method("exitEvent"), function(args)
        segurou = false
        pcall(function()
            if cena and cena.espera and cena.dl and not passar then -- v119: esperando os outros, pular comecaria a luta sozinho; F6 e que vai sem esperar
                segurou = true
                sdk.to_managed_object(args[2]):call("set_CurrHoldRate", 0.0)
                return
            end
            if passar or not op.votar or not cena then return end
            local g = grupo()
            if g.na_cena == 0 then return end
            if not cena.voto then cena.voto = true; L("votei para pular") end
            if g.votos >= g.na_cena then L("todos votaram: pulando"); cena.pulou = true; return end -- eu era o ultimo: pula agora
            segurou = true
            sdk.to_managed_object(args[2]):call("set_CurrHoldRate", 0.0)
        end)
        if segurou then return sdk.PreHookResult.SKIP_ORIGINAL end
    end, function(r)
        if segurou then segurou = false; return sdk.to_ptr(0) end -- "ainda nao saiu da cena"
        return r
    end)
    -- a mesma tela roda todo quadro enquanto existe: serve para saber que ela esta viva
    sdk.hook(t:get_method("lateUpdate"), function(args)
        pcall(function() gui = sdk.to_managed_object(args[2]); gui_em = os.clock() end)
    end, function(r)
        -- todos votaram: pula aqui tambem, com a funcao do jogo
        pcall(function()
            if not (op.votar and cena and cena.voto and not cena.pulou) then return end
            -- (quem ja terminou de pular, saiu ou perdeu o sinal nao conta mais)
            local g = grupo()
            if g.votos < g.na_cena then return end
            cena.pulou = true
            passar = true
            local ok, e = pcall(function() return gui:call("exitEvent") end)
            passar = false
            L("todos votaram: pulando junto (" .. tostring(ok) .. " " .. tostring(e) .. ")")
        end)
        return r
    end)
end)

local function continuar(motivo)
    if not (cena and cena.espera) then return end
    cena.espera, cena.liberada = false, true
    L("comecando: " .. motivo)
    soltar(cena.parei or cena.ids)
    if cena.pela_tela then pcall(function() gui:call("requestResume") end) end
end

-- v117: as cenas do Del Lago esperam sempre; v119: as das lutas finais tambem (coop_juntos.lua)
local function nova_cena(ids, agora)
    local dl = coop_dellago_espera and coop_dellago_espera(ids)
    local jt = not dl and coop_juntos_espera and coop_juntos_espera(ids)
    cena = { ids = ids, desde = agora, dl = dl or jt or nil, jt = jt and true or nil }
    L("cena " .. table.concat(ids, ","))
end
local function acabou_cena()
    for _, id in ipairs(cena.ids) do
        for i = #vistas, 1, -1 do if vistas[i] == id then table.remove(vistas, i) end end
        for i = #vistas_antes, 1, -1 do if vistas_antes[i] == id then table.remove(vistas_antes, i) end end
        vistas[#vistas + 1] = id
    end
    while #vistas > 24 do table.remove(vistas, 1) end
    guardar_vistas()
    L("fim da cena " .. table.concat(cena.ids, ","))
    cena = nil
end

local function passo()
    local agora = os.clock()
    if guardadas then
        local g = guid_aberto()
        if g then if g == guardadas.g and #vistas == 0 then vistas = guardadas.s end; guardadas = nil end
    end
    if next(soltar_ate) and agora - soltar_vez > 0.3 then
        soltar_vez = agora
        for id, ate in pairs(soltar_ate) do
            if agora > ate or (cena and cena.espera) then soltar_ate[id] = nil
            elseif situacao({ id }) == "parada" then
                local m = mediador()
                if m then pcall(function() m:call("requestResume", id) end) end
                if agora - (ate - 5) > 1 then pcall(function() gui:call("requestResume") end) end
            end
        end
    end
    if not numa_cutscene() then
        if cena and agora - (cena.vista_em or 0) > 0.7 then
            continuar("a cena saiu da tela") -- nunca deixa uma cena parada para tras
            acabou_cena()
        end
        return
    end
    local ids = tocando()
    if not cena then
        if #ids == 0 then return end
        nova_cena(ids, agora)
    elseif #ids > 0 and not cena.espera and not em_comum(cena.ids, ids) and coop_juntos_espera and coop_juntos_espera(ids) then
        acabou_cena() -- v119: uma cena emendou na outra, e esta tambem espera todos
        nova_cena(ids, agora)
    elseif #ids > 0 then cena.ids = ids end
    cena.vista_em = agora
    local g = grupo()

    -- esperar os outros no comeco da cena
    if not cena.liberada and not cena.espera and agora - cena.desde > 0.4 then
        cena.liberada = true
        -- v121: a cena em que o Mendez leva a Ashley termina em game over e toca so no jogo em que ele pegou ela: ninguem vem
        local porque = em_comum(cena.ids, { 20104 }) and "cena de fim de jogo" or not (op.esperar or g.liga or cena.dl) and "ninguem ligou a espera" or g.n == 0 and "parceiro sem sinal"
            or g.fora == 0 and (g.viram > 0 and "ele ja viu esta cena" or "todos ja estao nela") or nil
        if porque then L("sem esperar: " .. porque)
        else
            cena.espera, cena.liberada, cena.esperando_desde, cena.parei = true, false, agora, cena.ids
            cena.velha = g.velhas == g.fora and not cena.dl
            parar(cena.ids)
            L("esperando o parceiro" .. (cena.velha and " (ele viu esta cena antes de carregar o save)" or ""))
        end
    end
    if cena.espera then
        if cena.jt then cena.dl = coop_juntos_espera(cena.ids, agora - cena.esperando_desde) or cena.dl end
        if g.fora == 0 then continuar(g.n == 0 and "parceiro sem sinal" or g.viram > 0 and "todos chegaram ou ja viram esta cena" or "todos chegaram")
        elseif agora - cena.esperando_desde > (cena.dl or cena.velha and ESPERA_VELHA or ESPERA_MAX) then continuar("passou do tempo de espera")
        elseif agora - (cena.confere or cena.esperando_desde) > 0.4 then
            -- a cena esta mesmo parada? se nao (ou se o menu de pausa do jogo soltou), para de novo; em ultimo caso, pela tela de pausa
            cena.confere = agora
            if situacao(cena.ids) == "tocando" then
                cena.parei = cena.ids
                parar(cena.ids)
                cena.falhas = (cena.falhas or 0) + 1
                if cena.falhas == 3 then
                    local ok, pode = pcall(function() return gui:call("canPause") == true end)
                    if ok and pode then cena.pela_tela = true; pcall(function() gui:call("requestPause") end) end
                    L("a cena nao parou pelo comando" .. (cena.pela_tela and ", parei pela tela de pausa" or ", e o jogo nao deixa pausar"))
                elseif cena.falhas >= 8 and not cena.parou then continuar("nao consegui parar esta cena") end
            elseif not cena.parou then
                cena.parou = situacao(cena.ids) == "parada"
                if cena.parou then L("cena parada, a mensagem esta na tela") end
            end
        end
    end
end

local function faixa(t1, t2)
    local tela = imgui.get_display_size()
    local w = math.max(imgui.calc_text_size(t1).x, t2 and imgui.calc_text_size(t2).x or 0) + 48
    local x, y = (tela.x - w) / 2, tela.y * 0.08
    draw.filled_rect(x, y, w, t2 and 58 or 36, 0xB0100C0C)
    draw.filled_rect(x, y, 4, t2 and 58 or 36, 0xFFFF76A0)
    draw.text(t1, x + 24, y + 9, 0xFFFFFFFF)
    if t2 then draw.text(t2, x + 24, y + 32, 0xFFC0C0CC) end
end

-- ===== v99: cena que espera alguem que nao nasceu no seu jogo =====
-- Antes de tocar uma cena, o jogo confere se todos os atores dela existem (isPlayableNoWait). Se falta um, ele escurece a tela,
-- pausa e espera (loadTimeline). Com o jogo pausado ninguem nasce, e a tela fica preta para sempre: foi o binoculo da vila (10110),
-- que usa o aldeao 00180291. Aqui: o ponto do binoculo que ficaria preso nao abre a cena, e qualquer outra cena da lista que
-- ficar presa e encerrada pela funcao do proprio jogo (requestEnd: acende a tela, tira a pausa e marca a cena como terminada).
-- Inimigos do mapa que sao atores de alguma das 124 cenas da campanha:
local ATORES = { [10009]="001800C1", [10010]="001800C1", [10026]="00A6011E 00A60042 00A60047 00A60048",
    [10032]="001602F0 001602F3 001602F5 001602F4 001602F6", [10082]="00440141 007A003C 007A003F", [10110]="00180291", [10111]="00180291",
    [10114]="001601F9", [10117]="004601E2 0044010F", [10120]="001603F7 00160395", [10125]="004401D8 004401D9" }
local PRESA_MAX = 12 -- segundos presa, com a area pronta e o ator faltando, ate encerrar
-- v121: o inimigo dela ja morreu no jogo dos outros (nao vai nascer) = 4 s; falta outro ator (o jogo ja carregou tudo e mesmo assim nao toca) = 20 s
local PRESA_MORTO, PRESA_OUTRO = 4, 20
-- onde o Leon fica quando a cena acaba (das fases do jogo). So para a cena encerrada sem tocar: quem chegou atrasado entra junto com os outros
local LUGAR = { [10007]={9.17,0,-12.19}, [10011]={3.91,-0.1,-0.74}, [10026]={60.06,5.5,-157.97}, [10027]={83.49,9.5,-152.74},
    [10028]={287.4,9.9,-218.9}, [10030]={277.87,9.89,-221.26}, [10034]={34.98,20.95,40.31}, [10041]={298.39,-38.41,54.17},
    [10046]={140.5,-11.69,40}, [10048]={178.74,0.47,61.53}, [10051]={247.48,50.16,-110.96}, [10060]={39.25,12.13,-70.25},
    [10066]={66.71,39.13,-269.49}, [10067]={-134.22,62.27,-161.74}, [10073]={-219,31.49,-169.03}, [10093]={180.44,28.49,-185.26},
    [10125]={149.71,2.79,-214.77}, [10126]={217.25,3.69,-212.59}, [10127]={265.74,7.55,-253.26}, [10136]={174.24,25.53,-171.11},
    [10138]={76,27,6.35}, [10142]={-117.64,61.51,-136.21}, [10153]={-180.99,10.03,83.32}, [10154]={-189,6.53,91.62},
    [10155]={-177.31,9.71,59.97} }
local vigia = { cenas = {}, dito = {} }
local aviso_cena, aviso_ate = nil, 0
local function LC(m) L(m); pcall(function() log.info("[coop_cutscene] " .. m) end) end
local function dizer(chave, m) if vigia.dito[chave] ~= m then vigia.dito[chave] = m; LC(m) end end
local function servico(n)
    local ok, o = pcall(function() return sdk.get_managed_singleton("chainsaw." .. n) end)
    if ok and o then return o end
    for _, t in ipairs({ "GlobalServiceChainsaw", "GlobalService.Chainsaw" }) do
        local k, v = pcall(function() return sdk.find_type_definition(t):get_method("get_" .. n):call(nil) end)
        if k and v then return v end
    end
end
-- inimigos da cena que nao existem no seu jogo
local function faltam(ev)
    local l, quais = {}, ATORES[ev]
    if not quais then return l end
    local tem = {}
    local ok = pcall(function()
        local lista = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("get_EnemyContextList")
        for i = 0, lista:call("get_Count") - 1 do
            local k, s = pcall(function() return lista:call("get_Item", i):call("get_SpawnerID"):call("ToString()") end)
            if k and s then tem[s] = true end
        end
    end)
    if ok then for id in quais:gmatch("%x+") do if not tem[id] then l[#l + 1] = id end end end
    return l
end
-- v121: todos estes ja morreram aqui ou no jogo dos outros?
local function ja_morreram(l)
    local ok, v = pcall(function()
        local m
        if coop_inimigos_jogador then _, m = coop_inimigos_jogador(0) elseif coop_inimigos_parceiro then _, m = coop_inimigos_parceiro() end
        for _, id in ipairs(l) do if not (m and m[id] and (m[id].g or 0) > 0) then return false end end
        return #l > 0
    end)
    return ok and v
end
-- v121: o jogo ja carregou tudo da cena (arquivos, area, figurantes) e so falta alguem dela existir?
local function carregou(ev)
    local ok, v = pcall(function()
        local w = servico("TimelineEventMediator"):call("getWork", ev)
        return w ~= nil and math.floor(tonumber(w:get_field("_EventPhase")) or 0) == 4 and w:call("isEndLoadZone") == true and w:call("isLoadedPuppet") == true
    end)
    return ok and v
end
-- a mesma pergunta que o jogo faz antes de tocar: true = toca na hora, false = ia escurecer e esperar
local function toca_ja(ev)
    local ok, v = pcall(function() return servico("TimelineEventMediator"):call("isPlayableNoWait", ev, false) end)
    if ok and type(v) == "boolean" then return v end
    dizer("pergunta", "nao consegui perguntar ao jogo se a cena esta pronta: " .. tostring(v))
    return #faltam(ev) == 0
end

-- ponto do binoculo: enquanto a cena dele ia prender o jogo, ele conta como "ja visto" (o jogo so olha isto antes de comecar)
pcall(function()
    local t = sdk.find_type_definition("chainsaw.GmViewPoint.PointWork")
    local campo = nil
    for _, f in ipairs(t:get_fields()) do
        if f:get_type():get_full_name() == "chainsaw.GmViewPoint.LookPosition" then campo = f:get_name() end
    end
    local resposta = {} -- cena -> { barra, hora }
    vigia.barra = function(p)
        local ev = p:get_field(campo):call("get_EventID")
        if not ev or ev <= 0 or ev == 4294967295 then return false end
        local r, agora = resposta[ev], os.clock()
        if not r or agora - r[2] > 0.25 or agora < r[2] then
            r = { not toca_ja(ev), agora }
            resposta[ev] = r
            local f = faltam(ev)
            dizer("bin" .. ev, string.format("binoculo, cena %d: %s%s", ev, r[1] and "nao pode tocar, pulei" or "pronta",
                #f > 0 and ", falta no seu jogo " .. table.concat(f, " ") or ""))
            if r[1] and #f > 0 and not vigia.dito["aviso" .. ev] then
                vigia.dito["aviso" .. ev] = true
                aviso_cena, aviso_ate = TR("A cena do binóculo foi pulada: falta um inimigo dela no seu jogo", "The binoculars scene was skipped: one of its enemies is missing in your game"), agora + 7
            end
        end
        return r[1]
    end
    local este = nil
    sdk.hook(t:get_method("hasDone"), function(args) este = args[2] end, function(r)
        local p = este
        este = nil
        if p and (sdk.to_int64(r) & 1) == 0 then
            local ok, b = pcall(function() return vigia.barra(sdk.to_managed_object(p)) end)
            if not ok then dizer("bin", "binoculo: nao consegui conferir: " .. tostring(b)) end
            if ok and b then return sdk.to_ptr(1) end
        end
        return r
    end)
    sdk.hook(t:get_method("start"), function(args)
        pcall(function()
            local ev = sdk.to_managed_object(args[2]):get_field(campo):call("get_EventID")
            LC("binoculo: comecou a olhar, cena " .. tostring(ev))
        end)
    end, function(r) return r end)
end)

-- cena que entrou na espera com a tela preta
pcall(function()
    local t = sdk.find_type_definition("chainsaw.ClapperboardMediator.PlayWorkTimeline")
    sdk.hook(t:get_method("loadTimeline"), function(args)
        pcall(function()
            local w = sdk.to_managed_object(args[2])
            local ev, f = w:call("get_CameraID"), nil
            f = faltam(ev)
            vigia.cenas[w:get_address()] = { w = w, ev = ev, desde = os.clock() }
            LC(string.format("cena %s: o jogo escureceu para carregar%s", tostring(ev), #f > 0 and ", falta no seu jogo " .. table.concat(f, " ") or ""))
        end)
    end, function(r) return r end)
    local function largou(como)
        return function(args)
            pcall(function()
                local w = sdk.to_managed_object(args[2])
                local c = vigia.cenas[w:get_address()]
                if c then vigia.cenas[w:get_address()] = nil; LC(string.format("cena %s: %s depois de %.1f s", tostring(c.ev), como, os.clock() - c.desde)) end
            end)
        end
    end
    sdk.hook(t:get_method("onAcceptPlayTimeline"), largou("comecou"), function(r) return r end)
    sdk.hook(t:get_method("end"), largou("terminou"), function(r) return r end)
end)
-- ===== v121: ninguem fica sem controle depois de uma cena =====
-- Ao pedir uma cena o jogo prende o jogador (andar, atirar, pegar itens, camera) e para de carregar areas novas. Quem solta e o fim
-- completo dela (endClapperboard). O requestEnd sozinho, usado pelo resgate da v99, acendia a tela e NAO soltava: a pessoa via tudo e nao
-- podia fazer nada ate carregar o save (cabana do Luis, 3 jogadores). Agora o resgate usa o fim completo, e esta rede
-- confere TODA cena: acabou ha mais de 3 s, nenhuma outra tocando ou pedida, e o jogador continua preso por ela = solta.
local trancas = {} -- cena pedida -> { w, ev, fim }
local function presa_por(w) local ok, v = pcall(function() return w:get_field("UnlockParam") end); return ok and v ~= nil end
local function ainda_toca(w) local ok, v = pcall(function() return w:get_field("_Work"):call("get_IsPlaying") end); return ok and v == true end
local function capitulo() local ok, v = pcall(function() return math.floor(tonumber(servico("CampaignManager"):call("get_CurrentChapter")) or 0) end); return ok and v or 0 end
pcall(function()
    local t = sdk.find_type_definition("chainsaw.ClapperboardMediator.PlayWorkTimeline")
    sdk.hook(t:get_method("onRequestedPlay"), function(args)
        pcall(function() local w = sdk.to_managed_object(args[2]); trancas[w:get_address()] = { w = w, ev = w:call("get_CameraID"), em = os.clock() } end)
    end, function(r) return r end)
    sdk.hook(t:get_method("end"), function(args)
        pcall(function()
            local w = sdk.to_managed_object(args[2])
            local a, causa = w:get_address(), nil
            pcall(function() causa = math.floor(tonumber(sdk.to_managed_object(args[3]):get_field("Cause"))) end)
            if causa == 9 then trancas[a] = nil; return end -- saiu da partida ou carregou um save: o jogo solta tudo sozinho
            trancas[a] = trancas[a] or { w = w, ev = w:call("get_CameraID") }
            trancas[a].fim = os.clock()
        end)
    end, function(r) return r end)
end)
local function soltar_jogador(x)
    local ok, e = pcall(function() x.w:call("requestUnoccupySystem") end)
    pcall(function() -- o aviso "tem cena, nao carregue areas" (bit 8)
        local cm = servico("CampaignManager")
        local v = math.floor(tonumber(cm:get_field("_EnvLoaderStopLayer")) or 0)
        if v & 8 == 0 then return end
        cm:set_field("_EnvLoaderStopLayer", v & ~8)
        if math.floor(tonumber(cm:get_field("_EnvLoaderStopLayer")) or 0) & 8 ~= 0 then
            cm:write_dword(cm:get_type_definition():get_field("_EnvLoaderStopLayer"):get_offset_from_base(), v & ~8)
        end
    end)
    LC("cena " .. tostring(x.ev) .. " acabou e o jogador continuava preso: soltei" .. (ok and "" or " (erro: " .. tostring(e):sub(1, 120) .. ")"))
end
local function conferir_trancas()
    local agora, viva = os.clock(), false
    local ok, tocando = pcall(function() return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true end)
    if ok and tocando or next(vigia.cenas) then viva = true end
    local ok2, acabou = pcall(function() return sdk.get_managed_singleton("chainsaw.CharacterManager"):call("get_RequestedGameOver") == true end)
    if ok2 and acabou then viva = true end -- v121: depois dela vem o game over: o jogador fica mesmo preso, quem solta e o jogo
    for a, x in pairs(trancas) do
        if x.fim then if not presa_por(x.w) then trancas[a] = nil elseif ainda_toca(x.w) then viva = true end
        elseif presa_por(x.w) then viva = true
        elseif agora - x.em > 30 then trancas[a] = nil end -- pedida e recusada
    end
    for a, x in pairs(trancas) do
        if viva then if x.fim then x.fim = agora end
        elseif x.fim and agora - x.fim > 3 then trancas[a] = nil; soltar_jogador(x) end
    end
end
-- quem foi levado (F5, "Ir ate") para DENTRO da cabana do Luis sem ter visto a cena: la dentro nada acontece (os inimigos da luta so nascem
-- depois dela). Vai para a frente da casa, onde a cena comeca; ela mesma leva para dentro. Devolve o lugar, ou nil
function coop_cena_antes(x, y, z)
    if not (x > 54 and x < 74 and z > -169 and z < -149.5 and y > 3.5 and y < 13) then return nil end
    local ok, d = pcall(function()
        if capitulo() ~= 22200 then return nil end
        local sf = sdk.get_managed_singleton("chainsaw.ScenarioFlagManager")
        local parse = sdk.find_type_definition("System.Guid"):get_method("Parse(System.String)")
        for _, s in ipairs({ "c2aeb8e2-38cc-47c3-8bf0-e9dc1dfb9413", "16cad7eb-0b80-4182-8a31-906196e81198" }) do
            if sf:call("checkFlag(System.Guid)", parse:call(nil, s)) == true then return nil end
        end
        return { x = 53 + x % 2, y = 5.15, z = -145 + z % 2 } -- cada um num ponto
    end)
    return ok and d or nil
end

local levar = nil -- { ev, em, cap }: cena encerrada sem tocar; se o jogo nao levou o Leon para o lugar dela, leva
local function encerrar(c)
    -- v121: o fim completo (chama o requestEnd, poe cada um no lugar, solta o jogador e volta a carregar as areas)
    local ok, e = pcall(function() c.w:call("endClapperboard") end)
    if LUGAR[c.ev] then levar = { ev = c.ev, em = os.clock(), cap = capitulo() } end
    if ok then return end
    LC("cena " .. tostring(c.ev) .. ": o fim completo falhou (" .. tostring(e):sub(1, 120) .. "), usando o simples")
    local m = nil
    for _, x in ipairs(sdk.find_type_definition("chainsaw.ClapperboardMediator"):get_methods()) do
        if x:get_name() == "requestEnd" then
            local ps = x:get_param_types()
            if #ps == 1 and (ps[1]:get_full_name() == "System.Int32" or ps[1]:get_full_name() == "System.UInt32") then m = x end
        end
    end
    m:call(servico("ClapperboardMediator"), c.w:call("get_PlayID"))
end
local function vigiar()
    local agora = os.clock()
    for a, c in pairs(vigia.cenas) do
        if not c.vez or agora - c.vez >= 0.5 then
            c.vez = agora
            local ok, e = pcall(function()
                local f = faltam(c.ev)
                -- so conta com a area carregada: num carregamento de verdade o inimigo ainda pode nascer
                -- v121: sem inimigo faltando, so conta se o jogo ja carregou tudo (falta outro ator: antes a tela ficava preta para sempre)
                if c.w:call("isAllActiveStage") ~= true or toca_ja(c.ev) or #f == 0 and not carregou(c.ev) then c.presa = nil; return end
                c.presa = c.presa or agora
                local max = #f == 0 and PRESA_OUTRO or ja_morreram(f) and PRESA_MORTO or PRESA_MAX
                if agora - c.presa < max then return end
                vigia.cenas[a] = nil
                LC(string.format("cena %s presa ha %d s, falta %s: encerrando", tostring(c.ev), max, #f > 0 and table.concat(f, " ") or "alguem que nao e inimigo"))
                encerrar(c)
                aviso_cena, aviso_ate = #f > 0 and TR("Esta cena foi pulada: falta um inimigo dela no seu jogo", "This scene was skipped: one of its enemies is missing in your game")
                    or TR("Esta cena foi pulada: falta alguém dela no seu jogo", "This scene was skipped: someone in it is missing in your game"), os.clock() + 7
            end)
            if not ok then vigia.cenas[a] = nil; LC("cena " .. tostring(c.ev) .. ": nao consegui vigiar: " .. tostring(e)) end
        end
    end
end

-- 1,5 s depois do resgate: longe do lugar da cena (o jogo nao levou)? leva. Na cabana do Luis a porta trancava com a pessoa do lado de fora
local function conferir_lugar()
    if os.clock() - levar.em < 1.5 then return end
    local q, ev, cap = LUGAR[levar.ev], levar.ev, levar.cap
    levar = nil
    if capitulo() ~= cap or coop_teleportando and coop_teleportando() then return end -- a cena mudou de capitulo: o jogo ja poe cada um no lugar
    local p = (coop_eu and coop_eu() or sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef")):call("get_Position")
    local d = math.sqrt((p.x - q[1]) ^ 2 + (p.y - q[2]) ^ 2 + (p.z - q[3]) ^ 2)
    if d > 6 and coop_teleportar then
        LC(string.format("cena %d: o jogo deixou voce a %.0f m do lugar dela, levando", ev, d))
        coop_teleportar(q[1], q[2] + 0.05, q[3], "cena " .. ev .. " encerrada sem tocar")
    end
end
re.on_frame(function()
    frame = frame + 1
    if frame % 3 == 0 then pcall(passo) end
    if next(vigia.cenas) then pcall(vigiar) end
    if frame % 30 == 7 and next(trancas) then pcall(conferir_trancas) end
    if levar then pcall(conferir_lugar) end
    local tecla = reframework:is_key_down(TECLA)
    if tecla and not tecla_antes and cena and cena.espera and not coop_menu_aberto then continuar("F6") end
    tecla_antes = tecla
    pcall(function()
        if not cena then
            if frame % 10 == 0 then
                local g = grupo()
                espera_de = g.espera
                if not g.so then so_dele = nil
                elseif not so_dele or not em_comum(so_dele[1], g.so[2]) then so_dele = { g.so[2], g.so[1], os.clock() }
                elseif not so_dele.dito and os.clock() - so_dele[3] > 3 then
                    so_dele.dito = true
                    L("P" .. tostring(g.so[1]) .. " esta na cena " .. table.concat(g.so[2], ",") .. ", que aqui nao comecou")
                end
            end
            if aviso_cena and os.clock() < aviso_ate then faixa(aviso_cena, nil)
            elseif espera_de then
                faixa(GRUPO and coop_nome_de(espera_de) .. TR(" está esperando você numa cutscene", " is waiting for you at a cutscene")
                    or TR("Seu parceiro está esperando você na cutscene", "Your partner is waiting for you at a cutscene"), nil)
            elseif so_dele and so_dele.dito and os.clock() - so_dele[3] < 14 then
                faixa(GRUPO and coop_nome_de(so_dele[2]) .. TR(" está numa cutscene que ainda não começou aqui", " is in a cutscene that hasn't started here yet")
                    or TR("Seu parceiro está numa cutscene que ainda não começou aqui", "Your partner is in a cutscene that hasn't started here yet"),
                    TR("Vá até onde ele está para ela começar (F10 leva você até lá)", "Go to where they are to start it (F10 can take you there)"))
            end
            return
        end
        espera_de = nil
        local g = grupo()
        if cena.espera then
            faixa(GRUPO and TR("Esperando jogadores ", "Waiting for players ") .. (1 + g.na_cena + g.viram) .. "/" .. (1 + g.n)
                or TR("Esperando o parceiro 1/2", "Waiting for player 1/2"),
                TR("O jogo não travou. Começa sozinha em ", "The game isn't frozen. It starts by itself in ") .. math.max(0, math.ceil((cena.dl or cena.velha and ESPERA_VELHA or ESPERA_MAX) - (os.clock() - (cena.esperando_desde or os.clock()))))
                .. TR(" s, ou aperte F6 para começar agora", " s, or press F6 to start now"))
        elseif op.votar and g.na_cena > 0 and not cena.pulou then
            local conta = TR("Pular ", "Skip ") .. (g.votos + (cena.voto and 1 or 0)) .. "/" .. (1 + g.na_cena)
            if cena.voto then faixa(conta, GRUPO and TR("Esperando os outros votarem", "Waiting for the others to vote") or TR("Esperando o voto do parceiro", "Waiting for your partner's vote"))
            elseif g.votos > 0 then faixa(conta, GRUPO and coop_nome_de(g.quer) .. TR(" quer pular. Segure o botão de pular para aceitar.", " wants to skip. Hold the skip button to agree.")
                or TR("Seu parceiro quer pular. Segure o botão de pular para aceitar.", "Your partner wants to skip. Hold the skip button to agree.")) end
        elseif aviso_cena and os.clock() < aviso_ate then faixa(aviso_cena, nil)
        end
    end)
end)

coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    vigia.cenas, vigia.dito, so_dele = {}, {}, nil
    if not coop_reset_manual then trancas, levar = {}, nil end
    if coop_reset_manual then return end -- v110: botao ou troca de personagem: a historia nao voltou, o que foi visto continua visto
    if cena and cena.espera then continuar("save carregado") end
    cena = nil
    for _, id in ipairs(vistas) do vistas_antes[#vistas_antes + 1] = id end
    while #vistas_antes > 24 do table.remove(vistas_antes, 1) end
    vistas = {}
    guardar_vistas()
end

function coop_cutscene_menu(U)
    U.cartao("cutscene", TR("Cutscenes em dupla", "Cutscenes together"), function()
        local m, v = U.chave("cs_votar", GRUPO and TR("Pular só quando todos votam", "Skip only when everyone votes") or TR("Pular só com os dois (voto 1/2)", "Skip only when both agree (1/2 vote)"),
            GRUPO and TR("Cada um que está na cena segura o botão de pular do jogo. Com o voto de todos, pula para todos.", "Everyone in the scene holds the game's skip button. With all the votes, it skips for everyone.")
            or TR("Cada um segura o botão de pular do jogo. Com 2/2, pula nos dois.", "Each of you holds the game's skip button. At 2/2 it skips for both."), op.votar)
        if m then op.votar = v; salvar() end
        m, v = U.chave("cs_esperar", GRUPO and TR("Esperar os outros para começar", "Wait for the others to start") or TR("Esperar o parceiro para começar", "Wait for your partner to start"),
            GRUPO and TR("Basta um ligar: vale para todos. F6 começa sem esperar.", "If one of you turns it on, it works for everyone. F6 starts without waiting.")
            or TR("Basta um ligar: vale para os dois. F6 começa sem esperar.", "If one of you turns it on, it works for both. F6 starts without waiting."), op.esperar)
        if m then op.esperar = v; salvar() end
        m, v = U.chave("cs_esconder", TR("Esconder os parceiros nas cutscenes", "Hide partners during cutscenes"),
            TR("Só o seu personagem aparece na cena. Eles voltam quando ela acaba.", "Only your character shows in the scene. They come back when it ends."), op.esconder)
        if m then op.esconder = v; salvar() end
        if not op.esperar and grupo().liga then U.info(GRUPO and TR("Alguém do grupo ligou a espera: ela está valendo.", "Someone in the group turned waiting on: it is active.") or TR("Seu parceiro ligou a espera: ela está valendo.", "Your partner turned waiting on: it is active.")) end
    end)
end
