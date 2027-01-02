-- RE4 Coop v112: jogo online de verdade: abrir a maleta, o mapa ou o Esc nao para o jogo (F10 > Jogo > "Jogo online, sem pausa").
-- O menu do jogo (InGameMenuOccupiedModule) pede a pausa em requestStartPause. Com a opcao ligada e alguem conectado, esse pedido e pulado:
-- o menu abre igual, e o mundo continua andando atras dele. Enquanto o menu esta aberto o personagem nao recebe os comandos (senao andaria
-- e atiraria com as teclas do menu). Sozinho, tudo como no jogo normal. A escolha de quem hospeda vale para todos (campo nl do pacote).
-- Seguranca: se voce for agarrado ou estiver morrendo com o menu aberto, a pausa normal entra ate o menu fechar (a cena do agarrao e o menu
-- juntos podiam prender a tela). Se o menu nao abrir em 2 s depois de um pedido pulado, a pausa normal entra e a opcao desliga nesta sessao.
-- Mercador, tutoriais e fotos continuam com a pausa deles: o jogo espera a pausa para seguir.
local M = coop_mundo_lib
if not M then return end
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local op = { ligado = true }
pcall(function() local c = json.load_file("coop/online.json"); if type(c) == "table" and c.ligado ~= nil then op.ligado = c.ligado == true end end)
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 80 then table.remove(linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/online_log.json", linhas) end
end
local falhou = false
local modo, modo_em = nil, -10
local function hospedo()
    if coop_sou_host then local ok, v = pcall(coop_sou_host); return ok and v == true end
    if os.clock() - modo_em > 2 then -- versao de 2: o RE4Coop.exe diz se este jogo hospeda ou entrou
        modo_em = os.clock()
        pcall(function() modo = (json.load_file("coop/status.json") or {}).modo end)
    end
    return modo ~= "entrar"
end
local function do_host() -- a escolha de quem hospeda, para quem entrou
    if hospedo() then return nil end
    if coop_do_host then local r = coop_do_host(5); if r then return r.nl end return nil end
    local J = M.outros(5)[1]
    return J and J.r.nl
end
local function escolhido()
    local h = do_host()
    if h ~= nil then return h == 1 end
    return op.ligado
end
function coop_online_valendo() return not falhou and not M.parado() and #M.outros(5) > 0 and escolhido() end

local pulados = {}      -- endereco do modulo -> { m, t }: a pausa que nao deixei comecar
local permitido = false
local MENUS = { 53, 61, 62, 105, 107 } -- menu do Esc, maleta, janela dela, mapa
local visto, visto_em = false, -1
local function menu_aberto()
    local agora = os.clock()
    if agora - visto_em < 0.03 then return visto end
    visto_em = agora
    local ok, v = pcall(function()
        local gm = sdk.get_managed_singleton("chainsaw.GuiManager")
        for _, t in ipairs(MENUS) do if gm:call("isOpenGui(chainsaw.GuiType, chainsaw.RenderOutputType)", t, 2) == true then return true end end
        return false
    end)
    visto = ok and v
    return visto
end
-- v115: para os outros arquivos do mod: com a maleta, o mapa ou o Esc abertos e o jogo andando, nada de mexer no inventario nem no corpo
function coop_menu_do_jogo_aberto() return menu_aberto() or coop_janela_item_aberta ~= nil and coop_janela_item_aberta() end -- v119: e tambem enquanto a janela de itens ainda esta abrindo ou fechando
local function pausar_de_verdade(porque)
    for a, x in pairs(pulados) do
        pulados[a] = nil
        permitido = true
        local ok, e = pcall(function() x.m:call("requestStartPause") end)
        permitido = false
        L("pausa normal: " .. porque .. (ok and "" or " (" .. tostring(e) .. ")"))
    end
end
pcall(function()
    local td = sdk.find_type_definition("chainsaw.InGameMenuOccupiedModule")
    sdk.hook(td:get_method("requestStartPause"), function(args)
        if permitido then return end
        local pula = false
        pcall(function()
            if not coop_online_valendo() then return end
            local m = sdk.to_managed_object(args[2])
            pulados[m:get_address()] = { m = m:add_ref(), t = os.clock() }
            pula = true
        end)
        if pula then return sdk.PreHookResult.SKIP_ORIGINAL end
    end, function(r) return r end)
    -- a pausa nao comecou: o pedido de terminar tambem nao vai
    sdk.hook(td:get_method("requestEndPause"), function(args)
        local pula = false
        pcall(function()
            local a = sdk.to_int64(args[2])
            if pulados[a] then pulados[a] = nil; pula = true end
        end)
        if pula then return sdk.PreHookResult.SKIP_ORIGINAL end
    end, function(r) return r end)
end)
-- com o menu aberto e o jogo andando, o personagem fica parado: os comandos dele sao apagados no quadro
local corta = nil
pcall(function()
    local met = nil
    for _, m in ipairs(sdk.find_type_definition("share.hid.KeyAssign"):get_methods()) do if m:get_name() == "update" and m:get_num_params() == 2 then met = m end end
    sdk.hook(met, function(args)
        corta = nil
        if next(pulados) == nil or not menu_aberto() then return end
        pcall(function()
            local k = M.jogador():call("get_HeadUpdater"):call("get_KeyAssign")
            if k and sdk.to_int64(args[2]) == k:get_address() then corta = sdk.to_managed_object(args[4]) end
        end)
    end, function(r)
        if corta then local c = corta; corta = nil; pcall(function() c:call("reset") end) end
        return r
    end)
end)
re.on_pre_application_entry("UpdateBehavior", function()
    if next(pulados) == nil then return end
    local agora, aberto = os.clock(), menu_aberto()
    for a, x in pairs(pulados) do
        if aberto then x.abriu = agora
        elseif x.abriu and agora - x.abriu > 1.5 then pulados[a] = nil -- fechou sem pedir o fim da pausa
        elseif not x.abriu and agora - x.t > 2 then
            falhou = true
            pausar_de_verdade("o menu nao abriu sem ela")
            return
        end
    end
    local ok, perigo = pcall(function()
        local c = M.jogador()
        local hp = c:call("get_HitPoint")
        local oke, ev = pcall(function() return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true or ((not coop_ctx_inteiro or coop_ctx_inteiro(c)) and c:call("get_IsEventLocked") == true) end)
        if oke and ev then return true end
        return c:call("get_IsInGrappleDamage") == true or c:call("get_IsJacked") == true or hp:call("get_CurrentHitPoint") <= 0
    end)
    if aberto and ok and perigo then pausar_de_verdade("evento, agarrado ou morrendo com o menu aberto") end
end)

coop_extras = coop_extras or {}
coop_extras.nl = function() return op.ligado and 1 or 0 end
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    -- v115: com o menu ainda aberto, esquecer a pausa pulada deixava o fechar do menu terminar uma pausa que nunca comecou
    if not (next(pulados) and menu_aberto()) then pulados = {} end
    if coop_reset_manual then falhou = false end
end
function coop_online_menu(U)
    U.cartao("jog_online", TR("Jogo online", "Online game"), function()
        local h = do_host()
        if h ~= nil then
            U.info(h == 1 and TR("Quem hospeda ligou: a maleta e o Esc não pausam o jogo.", "The host turned this on: the case and Esc don't pause the game.")
                or TR("Quem hospeda desligou: a maleta e o Esc pausam o seu jogo.", "The host turned this off: the case and Esc pause your game."))
        else
            local m, v = U.chave("online_on", TR("Sem pausa", "No pause"),
                TR("O jogo continua com a maleta, o mapa ou o Esc abertos. Vale para todos.", "The game keeps going with the case, the map or Esc open. Works for everyone."), op.ligado)
            if m then op.ligado = v; falhou = false; pcall(json.dump_file, "coop/online.json", op) end
        end
        if falhou then U.info(TR("Parou nesta sessão: o menu do jogo precisou da pausa.", "Stopped for this session: the game's menu needed the pause."), U.AMARELO) end
    end)
end
function coop_online_estado() return { pulados = pulados, falhou = falhou, valendo = coop_online_valendo(), linhas = linhas } end
