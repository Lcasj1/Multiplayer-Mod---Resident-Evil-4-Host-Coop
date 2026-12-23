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

re.on_frame(function()
    frame = frame + 1
    if frame % 3 == 0 then pcall(passo) end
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
        elseif not cena and d and d.e == 1 then
            faixa(TR("Seu parceiro está esperando você na cutscene", "Your partner is waiting for you at a cutscene"), nil)
        end
    end)
end)

coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() cena, vistas = nil, {} end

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
