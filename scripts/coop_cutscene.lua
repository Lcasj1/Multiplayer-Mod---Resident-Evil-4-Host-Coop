-- v81: cutscene em dupla.
--  * Votar para pular: quando os dois estao na MESMA cutscene, segurar o botao de pular do jogo vale um voto
--    ("Pular 1/2"). A cena so pula com 2/2, e pula nos dois jogos.
--  * Esperar o parceiro (teste, desligado de fabrica): quem chega primeiro na cutscene fica com ela pausada em
--    "Esperando jogador 1/2" ate o outro chegar. F6 comeca sem esperar; depois de 60 s comeca sozinha.
-- Ninguem fica preso: sem parceiro, com o parceiro numa versao antiga, sem sinal ha 3 s, fora da cena, ou se ele ja
-- viu essa cena, tudo funciona como no jogo normal. As duas coisas usam as funcoes do proprio jogo
-- (EventPauseSkipGuiBehavior: exitEvent, requestPause e requestResume, as mesmas do botao de pular e de pausar).
local op = { votar = true, esperar = false }
pcall(function()
    local c = json.load_file("coop/cutscene.json")
    if c then
        if c.votar ~= nil then op.votar = c.votar == true end
        if c.esperar ~= nil then op.esperar = c.esperar == true end
    end
end)
local TECLA = 0x75 -- F6
local ESPERA_MAX = 60
local gui, gui_em = nil, -10        -- tela de pausar/pular do jogo e quando ela rodou pela ultima vez
local cena = nil                    -- { ids = {..}, desde, voto, espera, pausou, liberada, pulou }
local vistas = {}                   -- ids das ultimas cenas que ja vi
local segurou = false               -- este exitEvent virou so um voto
local passar = false                -- deixa o exitEvent do jogo passar (2/2)
local frame, tecla_antes = 0, false
local log_linhas = {}

local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local function L(m)
    log_linhas[#log_linhas + 1] = os.date("%H:%M:%S") .. " " .. m
    if #log_linhas > 60 then table.remove(log_linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/cutscene_log.json", log_linhas) end
end
local function salvar() pcall(json.dump_file, "coop/cutscene.json", op) end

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
local function numa_cutscene()
    if os.clock() - gui_em > 0.5 or not gui then return false end
    local ok, v = pcall(function()
        return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true and gui:call("getCurrEventType") == 1
    end)
    return ok and v
end

-- o que o parceiro mandou (campo cs), so se for recente
local dele, dele_seq, dele_em = nil, -1, -10
local function ler_dele()
    local r = coop_ler_remoto and coop_ler_remoto()
    if coop_remoto_seq ~= dele_seq then dele_seq = coop_remoto_seq; dele_em = os.clock(); dele = r and type(r.cs) == "table" and r.cs or nil end
    if os.clock() - dele_em > 3 then dele = nil end
    return dele
end
local function em_comum(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for _, x in pairs(a) do for _, y in pairs(b) do if x == y then return true end end end
    return false
end
local function junto() -- o parceiro esta na mesma cena que eu?
    local d = ler_dele()
    return cena ~= nil and d ~= nil and em_comum(cena.ids, d.i)
end

coop_extras = coop_extras or {}
coop_extras.cs = function()
    return { i = cena and cena.ids or nil, v = cena and cena.voto and 1 or nil, e = cena and cena.espera and 1 or nil, s = vistas }
end

-- botao de pular segurado ate o fim: o jogo chama exitEvent. Aqui vira voto quando os dois estao na mesma cena.
pcall(function()
    local t = sdk.find_type_definition("chainsaw.EventPauseSkipGuiBehavior")
    sdk.hook(t:get_method("exitEvent"), function(args)
        segurou = false
        pcall(function()
            if passar or not op.votar or not cena or not junto() then return end
            local d = ler_dele()
            if not cena.voto then cena.voto = true; L("votei para pular") end
            if d and d.v == 1 then L("2/2: pulando"); cena.pulou = true; return end -- ele ja votou: pula agora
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
        -- os dois votaram: pula aqui tambem, com a funcao do jogo
        pcall(function()
            if not (op.votar and cena and cena.voto and not cena.pulou) then return end
            local d = ler_dele()
            -- (se a dele ja acabou de pular, a minha pula tambem)
            if not (d and ((d.v == 1 and em_comum(cena.ids, d.i)) or em_comum(cena.ids, d.s))) then return end
            cena.pulou = true
            passar = true
            local ok, e = pcall(function() return gui:call("exitEvent") end)
            passar = false
            L("2/2: pulando junto (" .. tostring(ok) .. " " .. tostring(e) .. ")")
        end)
        return r
    end)
end)

local function continuar(motivo)
    if not (cena and cena.espera) then return end
    cena.espera, cena.liberada, cena.retomar = false, true, os.clock()
    L("comecando: " .. motivo)
    pcall(function() gui:call("requestResume") end)
end

local function passo()
    local agora = os.clock()
    if not numa_cutscene() then
        if cena and agora - (cena.vista_em or 0) > 0.7 then
            for _, id in ipairs(cena.ids) do vistas[#vistas + 1] = id end
            while #vistas > 12 do table.remove(vistas, 1) end
            L("fim da cena " .. table.concat(cena.ids, ","))
            cena = nil
        end
        return
    end
    local ids = tocando()
    if not cena then
        if #ids == 0 then return end
        cena = { ids = ids, desde = agora }
        L("cena " .. table.concat(ids, ","))
    elseif #ids > 0 then cena.ids = ids end
    cena.vista_em = agora
    local d = ler_dele()

    -- esperar o parceiro no comeco da cena
    if op.esperar and not cena.liberada and not cena.espera and agora - cena.desde > 0.5 then
        cena.liberada = true
        if d and not junto() and not em_comum(cena.ids, d.s) then
            local pode = false
            pcall(function() pode = gui:call("canPause") == true end)
            if pode then
                pcall(function() gui:call("requestPause") end)
                cena.espera, cena.liberada, cena.esperando_desde = true, false, agora
                L("esperando o parceiro")
            else L("o jogo nao deixa pausar esta cena") end
        end
    end
    if cena.espera then
        if junto() then continuar("os dois chegaram")
        elseif not d then continuar("parceiro sem sinal")
        elseif em_comum(cena.ids, d.s) then continuar("ele ja viu esta cena")
        elseif agora - cena.esperando_desde > ESPERA_MAX then continuar("passou de " .. ESPERA_MAX .. " s") end
    elseif cena.retomar and agora - cena.retomar < 5 and frame % 30 == 0 then
        -- garantia: se a cena ainda estiver parada, pede de novo
        pcall(function()
            local tm = sdk.get_managed_singleton("chainsaw.TimelineEventManager")
            local p = tm:get_field("_PlayerInfoList")
            for i = 0, math.min(p:call("get_Count"), 8) - 1 do
                local s = p:call("get_Item", i):call("get_CurrentStatus")
                if s == 3 or s == 4 then gui:call("requestResume"); L("ainda parada, pedi de novo"); break end
            end
        end)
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
local function encerrar(c)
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
                if #f == 0 or c.w:call("isAllActiveStage") ~= true or toca_ja(c.ev) then c.presa = nil; return end
                c.presa = c.presa or agora
                if agora - c.presa < PRESA_MAX then return end
                vigia.cenas[a] = nil
                LC(string.format("cena %s presa ha %d s, falta %s: encerrando", tostring(c.ev), PRESA_MAX, table.concat(f, " ")))
                encerrar(c)
                aviso_cena, aviso_ate = TR("Esta cena foi pulada: falta um inimigo dela no seu jogo", "This scene was skipped: one of its enemies is missing in your game"), os.clock() + 7
            end)
            if not ok then vigia.cenas[a] = nil; LC("cena " .. tostring(c.ev) .. ": nao consegui vigiar: " .. tostring(e)) end
        end
    end
end

re.on_frame(function()
    frame = frame + 1
    if frame % 3 == 0 then pcall(passo) end
    if next(vigia.cenas) then pcall(vigiar) end
    local tecla = reframework:is_key_down(TECLA)
    if tecla and not tecla_antes and cena and cena.espera and not coop_menu_aberto then continuar("F6") end
    tecla_antes = tecla
    pcall(function()
        local d = ler_dele()
        if cena and cena.espera then
            faixa(TR("Esperando jogador 1/2", "Waiting for player 1/2"), TR("F6 começa sem esperar", "F6 starts without waiting"))
        elseif cena and op.votar and junto() and not cena.pulou then
            local meu, dl = cena.voto, d and d.v == 1
            if meu then faixa(TR("Pular 1/2", "Skip 1/2"), TR("Esperando o voto do parceiro", "Waiting for your partner's vote"))
            elseif dl then faixa(TR("Pular 1/2", "Skip 1/2"), TR("Seu parceiro quer pular. Segure o botão de pular para aceitar.", "Your partner wants to skip. Hold the skip button to agree.")) end
        elseif aviso_cena and os.clock() < aviso_ate then faixa(aviso_cena, nil)
        elseif not cena and d and d.e == 1 then
            faixa(TR("Seu parceiro está esperando você na cutscene", "Your partner is waiting for you at a cutscene"), nil)
        end
    end)
end)

coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() cena, vistas = nil, {}; vigia.cenas, vigia.dito = {}, {} end

function coop_cutscene_menu(U)
    U.cartao("cutscene", TR("Cutscenes em dupla", "Cutscenes together"), function()
        local m, v = U.chave("cs_votar", TR("Pular só com os dois (voto 1/2)", "Skip only when both agree (1/2 vote)"),
            TR("Cada um segura o botão de pular do jogo. Com 2/2, pula nos dois.", "Each of you holds the game's skip button. At 2/2 it skips for both."), op.votar)
        if m then op.votar = v; salvar() end
        m, v = U.chave("cs_esperar", TR("Esperar o parceiro para começar (teste)", "Wait for your partner to start (test)"),
            TR("Quem chega primeiro espera até 60 s. F6 começa sem esperar.", "Whoever gets there first waits up to 60 s. F6 starts without waiting."), op.esperar)
        if m then op.esperar = v; salvar() end
    end)
end
