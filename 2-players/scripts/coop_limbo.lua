-- v81: nao ficar no limbo (cair para fora do mapa).
-- Guarda os ultimos lugares firmes por onde voce andou. Se o Leon esta caindo e nao tem chao nenhum embaixo dele
-- (raio de 200 m), ou se a queda ja passou de qualquer queda normal, ele volta para o ultimo lugar firme.
-- O teleporte e o do coop_puxar.lua, que segura o Leon parado ate o chao daquele lugar estar carregado.
-- Nao conta: cutscene, escada, barco, elevador, gondola, porta, pulo do jogo, voo (F3) e teleporte em andamento.
local jogador_eu = coop_eu or function() local cm = sdk.get_managed_singleton("chainsaw.CharacterManager"); return cm and cm:call("getPlayerContextRef") or nil end -- v120: coop_0_pecas.lua
local corpo_eu = coop_eu_corpo or function() local c = jogador_eu(); return c and c:call("get_BodyGameObject") or nil end
local ligado = true
pcall(function() local c = json.load_file("coop/limbo_opcoes.json"); if c and c.ligado ~= nil then ligado = c.ligado == true end end)
local lugares = {}          -- { x, y, z, t } do mais antigo para o mais novo (no maximo 12)
local frame, corpo_end = 0, nil
local firme_desde, caindo_desde, sem_chao_desde, ultimo = nil, nil, nil, nil
local quedas, ultima_queda, parado_ate = 0, -100, 0
local log_linhas = {}
local aviso, aviso_ate = nil, 0

local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local function L(m)
    log_linhas[#log_linhas + 1] = os.date("%H:%M:%S") .. " " .. m
    if #log_linhas > 30 then table.remove(log_linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/limbo_log.json", log_linhas) end
end
local function avisar(t, seg) aviso, aviso_ate = t, os.clock() + seg end
local function zerar() firme_desde, caindo_desde, sem_chao_desde, ultimo = nil, nil, nil, nil end

-- momentos em que o jogo move o Leon por conta dele
local FORA = { "get_IsEventLocked", "get_IsLadder", "get_IsBoat", "get_IsMoveGimmickRide", "get_IsInsideElevator", "get_IsDoorPass",
    "get_IsTerrainAction", "get_IsHookShot", "get_IsJacked", "get_IsLiftActing", "get_IsInsideSuspensionBridge" }
local function fora_de_hora(ctx)
    if coop_teleportando and coop_teleportando() then return true end
    if coop_resgatando and coop_resgatando() then return true end -- v87: o reviver ja vai tirar o Leon do buraco
    if coop_voo_ligado and coop_voo_ligado() then return true end
    if coop_leon_pronto and not coop_leon_pronto(ctx) then return true end
    for _, m in ipairs(FORA) do
        local ok, v = pcall(function() return ctx:call(m) end)
        if ok and v == true then return true end
    end
    local ok, v = pcall(function()
        return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true
            or sdk.get_managed_singleton("share.PauseManager"):call("isPaused()") == true
            -- (carregando com lugares guardados = pode ser o limbo mesmo; sem nenhum = o jogo esta abrindo a fase)
            or (#lugares == 0 and sdk.get_managed_singleton("chainsaw.EnvSceneManager"):call("isIngameable") == false)
    end)
    return ok and v
end

local voltar
voltar = function(ctx, p, motivo)
    local agora = os.clock()
    if agora - ultima_queda < 20 then quedas = quedas + 1 else quedas = 1 end
    ultima_queda = agora
    if quedas > 5 then
        parado_ate = agora + 30
        avisar(TR("Não achei um lugar seguro. Peça para o parceiro puxar você (F5) ou carregue o save.",
            "Couldn't find a safe spot. Ask your partner to pull you (F5) or load your save."), 8)
        L("desisti por 30 s depois de " .. quedas .. " quedas seguidas")
        return
    end
    -- caiu de novo logo depois de voltar: usa um lugar mais antigo
    for _ = 1, (quedas - 1) * 2 do if #lugares > 1 then table.remove(lugares) end end
    local d = nil
    for i = #lugares, 1, -1 do if agora - lugares[i].t > 0.7 or i == 1 then d = lugares[i]; break end end
    if not d then
        -- sem lugar guardado (acabou de carregar): o ponto que o proprio jogo guarda
        local ok, v = pcall(function() return ctx:get_field("<LastValidPosition>k__BackingField") end)
        if ok and v and (v.x ~= 0 or v.z ~= 0) then d = { x = v.x, y = v.y, z = v.z } end
    end
    if not d then L("caiu (" .. motivo .. ") mas nao tenho lugar para voltar"); return end
    L(string.format("%s em %.1f %.1f %.1f, voltando para %.1f %.1f %.1f (queda %d)", motivo, p.x, p.y, p.z, d.x, d.y, d.z, quedas))
    if coop_teleportar and coop_teleportar(d.x, d.y + 0.05, d.z, "saindo do limbo", function(deu)
        -- o lugar guardado nao tem mais chao (a area saiu da memoria): tenta um mais antigo na hora
        if not deu and #lugares > 0 then table.remove(lugares); voltar(ctx, d, "lugar sem chao") end
    end, 12, true) then
        avisar(TR("Você caiu do mapa. Voltando para o último lugar seguro.", "You fell off the map. Going back to the last safe spot."), 4)
    end
    zerar()
end

local function passo()
    local ctx = jogador_eu()
    local corpo = ctx and corpo_eu()
    if not corpo then zerar(); return end
    local e = corpo:get_address()
    if e ~= corpo_end then corpo_end = e; lugares = {}; zerar() end
    if fora_de_hora(ctx) then
        -- uma cutscene pode levar o Leon para outra parte: os lugares de antes dela nao servem mais
        local ok, cena = pcall(function() return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") end)
        if ok and cena == true and #lugares > 0 then lugares = {} end
        zerar(); return
    end
    local p = ctx:call("get_Position")
    local agora = os.clock()
    if ultimo then
        local dx, dy, dz = p.x - ultimo.x, p.y - ultimo.y, p.z - ultimo.z
        -- o jogo levou o Leon para longe de uma vez: comeca a lista de novo
        if dx * dx + dz * dz > 12 * 12 then lugares = {}; zerar() end
        if ultimo and dy > 6 then lugares = {}; zerar() end
    end
    local no_chao = ctx:call("get_IsGround") == true
    if no_chao then
        caindo_desde, sem_chao_desde = nil, nil
        firme_desde = firme_desde or agora
        if agora - firme_desde > 0.4 then
            local u = lugares[#lugares]
            if not u or (p.x - u.x) ^ 2 + (p.z - u.z) ^ 2 > 1.2 * 1.2 or math.abs(p.y - u.y) > 0.6 then
                local chao = coop_chao and coop_chao(p.x, p.y, p.z, 1.5)
                if chao and math.abs(chao - p.y) < 0.4 and (not coop_areas_prontas or coop_areas_prontas()) then
                    lugares[#lugares + 1] = { x = p.x, y = p.y, z = p.z, t = agora }
                    if #lugares > 12 then table.remove(lugares, 1) end
                end
            end
        end
    else
        firme_desde = nil
        local descendo = ultimo and p.y < ultimo.y - 0.02
        if descendo and agora > parado_ate then
            caindo_desde = caindo_desde or { t = agora, y = p.y }
            local u = lugares[#lugares]
            local base = math.max(caindo_desde.y, u and math.min(u.y, caindo_desde.y + 3) or caindo_desde.y)
            local caiu = base - p.y
            local chao = coop_chao and coop_chao(p.x, p.y, p.z, 200)
            if chao == nil then sem_chao_desde = sem_chao_desde or agora else sem_chao_desde = nil end
            if sem_chao_desde and agora - sem_chao_desde > 0.35 and caiu > 2.0 then
                voltar(ctx, p, "sem chao embaixo")
                return
            elseif caiu > 45 and agora - caindo_desde.t > 2.5 then
                voltar(ctx, p, "queda grande demais")
                return
            end
        elseif not descendo then caindo_desde, sem_chao_desde = nil, nil end
    end
    ultimo = { x = p.x, y = p.y, z = p.z }
end

re.on_frame(function()
    frame = frame + 1
    if ligado and frame % 5 == 0 then
        local ok, e = pcall(passo)
        if not ok and frame % 600 == 0 then L("erro: " .. tostring(e)) end
    end
    if aviso and os.clock() < aviso_ate then draw.text(aviso, 20, 392, 0xFF66CCEE) end
end)

-- save carregado: esquece os lugares da partida de antes
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() lugares = {}; quedas, parado_ate = 0, 0; zerar() end

function coop_limbo_menu(U)
    U.cartao("limbo", TR("Cair do mapa", "Falling off the map"), function()
        local m, v = U.chave("limbo_on", TR("Voltar sozinho se cair no limbo", "Come back automatically if you fall"),
            TR("O Leon volta para o último lugar firme onde pisou.", "Leon goes back to the last solid spot he stood on."), ligado)
        if m then ligado = v; pcall(json.dump_file, "coop/limbo_opcoes.json", { ligado = v }) end
        if #lugares > 0 and U.botoes({ { "limbo_volta", TR("Voltar uns passos agora", "Go back a few steps now") } }, 2, 30) then
            local i = math.max(1, #lugares - 3)
            local d = lugares[i]
            for _ = i + 1, #lugares do table.remove(lugares) end
            if not (coop_leon_ocupado and coop_leon_ocupado()) then coop_teleportar(d.x, d.y + 0.05, d.z, "botao voltar uns passos") end
        end
    end)
end
