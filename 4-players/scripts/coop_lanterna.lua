-- v120: a lanterna que ficava na mao depois de sair do escuro (o mesmo arquivo nas versoes de 2 e de 4 jogadores).
-- No jogo, sair da zona escura so AVISA que e hora de guardar. Quem apaga a luz e tira a lanterna da mao e o ultimo passo da animacao de guardar
-- (PlayerBehaviorTreeAction_MFSM_UnequipFlashLight.onEnd). Se essa animacao nao toca ou nao chega ao fim, a lanterna fica na mao, e os outros veem o mesmo,
-- porque o boneco mostra as pecas que o dono esta usando. A segunda forma: o corpo e trocado (area, morte, save) com "estou no escuro" ainda ligado;
-- o aviso de saida nunca vem, porque o corpo novo ja nasceu fora da zona.
-- Aqui cada jogo cuida so do PROPRIO personagem: se a lanterna continua na mao depois do tempo da animacao, chama a funcao do proprio jogo que
-- guarda na hora (requestHandLightForceSwitch, a que o jogo usa no barco). No escuro nada muda. Nada novo no pacote.
-- REGISTRO: coop/lanterna_log.json (quando entrou e saiu do escuro, se o jogo guardou sozinho ou se foi preciso guardar, com qual personagem, e
-- quando a lanterna apareceu e sumiu no boneco de cada amigo).
local LANTERNA = 1         -- numero da lanterna do Leon entre os acessorios do jogo
local LEON = 100000        -- o corpo de quem joga (os outros personagens do mod usam este corpo). A lanterna da Ashley e outra e fica fora
local CALMA = 4            -- s fora do escuro, sem nada nas maos no meio: a animacao de guardar leva 1,5 s
local LIMITE = 12          -- s fora do escuro: basta um instante de maos livres, ou a animacao de guardar estar presa ha tanto tempo
local SEM_ZONA = 5         -- s com "estou no escuro" ligado sem zona nenhuma em volta
local DE_NOVO, VEZES = 10, 3
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 120 then table.remove(linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/lanterna_log.json", linhas) end
end
local function sim(o, m) local ok, v = pcall(o.call, o, m); return ok and v == true end
local function quem() local ok, q = pcall(function() return coop_troca_montado and coop_troca_montado() end); return ok and q or "leon" end

-- quem no corpo percebe as zonas escuras. So e procurado quando faz falta, e uma vez por corpo
local sensor = { corpo = nil, c = nil, em = -100 }
local function dentro_da_zona(corpo) -- true, false, ou nil se nao deu para saber
    local a, agora = corpo:get_address(), os.clock()
    if sensor.corpo ~= a then sensor = { corpo = a, c = nil, em = -100 } end
    if not sensor.c and agora - sensor.em > 5 then
        sensor.em = agora
        pcall(function()
            local cena = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
            local meu = corpo:call("get_Transform"):get_address()
            local l = cena:call("findComponents(System.Type)", sdk.typeof("chainsaw.HandLightZoneReceiver"))
            for _, c in ipairs(l and l:get_elements() or {}) do
                local t, n = c:call("get_GameObject"):call("get_Transform"), 0
                while t and n < 8 do
                    if t:get_address() == meu then sensor.c = c:add_ref(); return end
                    t, n = t:call("get_Parent"), n + 1
                end
            end
        end)
    end
    if not sensor.c then return nil end
    local ok, v = pcall(function() return sensor.c:call("get_GameObject") ~= nil and sensor.c:call("get_IsInsideZone") end)
    if not ok or type(v) ~= "boolean" then sensor.c = nil; return nil end
    return v
end

local PARADO = { "get_IsJacked", "get_IsEventLocked", "get_IsBoat", "get_IsMoveGimmickRide", "get_IsLadder", "get_IsHookShot", "get_IsTerrainAction", "get_IsDoorPass", "get_IsFatalKill", "get_IsFalling" }
local MAOS = { "get_IsHolding", "get_IsReloading", "get_IsWeaponChanging", "get_IsDamaging", "get_IsUpperBodyDamage", "get_IsCombating", "get_IsThrowing", "get_IsParry" }
local function algum(ctx, l) for _, m in ipairs(l) do if sim(ctx, m) then return m:sub(7) end end end
local function impedido(ctx) -- cena, agarrao, queda, barco, escada, teleporte: nao e hora de mexer
    if coop_caido and coop_caido() then return "caido" end
    if coop_teleportando and coop_teleportando() then return "teleporte" end
    local g = sdk.get_managed_singleton("chainsaw.GuiManager")
    if g and sim(g, "get_IsPlayingEvent") then return "cutscene" end
    return algum(ctx, PARADO)
end

local corpo_a, escuro_antes, tinha = nil, nil, false
local fora, livre, sem_zona = nil, nil, nil -- desde quando: fora do escuro com a lanterna; fora e de maos livres; "no escuro" sem zona
local tentou, vezes, conferir = -100, 0, nil
local cortou = nil -- o que cortou ou atrasou o guardar, para o registro
local function zerar() fora, livre, sem_zona, tentou, vezes, conferir, cortou = nil, nil, nil, -100, 0, nil, nil end

local function guardar(corpo_upd, motivo)
    tentou, vezes = os.clock(), vezes + 1
    -- 1) apaga a luz; 2) desliga "estou no escuro" e o pedido de animacao que ficou pendente (sem isso o braco continuaria na pose da lanterna);
    -- 3) refaz a escolha dos movimentos e tira a lanterna da mao
    local ok, e = pcall(function()
        corpo_upd:call("requestLightSwitch(System.Boolean, System.Boolean)", false, false)
        corpo_upd:call("outLightZone")
        corpo_upd:call("requestHandLightForceSwitch(System.Boolean)", false)
    end)
    L((ok and "guardei a lanterna" or "nao consegui guardar a lanterna") .. " (" .. quem() .. "): " .. motivo .. (cortou and ", antes: " .. cortou or "") .. (ok and "" or ": " .. tostring(e):sub(1, 120)))
    conferir = os.clock() + 1
end

local function olhar(agora)
    local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
    local ctx = cm and cm:call("getPlayerContextRef")
    local corpo = ctx and ctx:call("get_BodyGameObject")
    if not corpo or coop_ctx_inteiro and not coop_ctx_inteiro(ctx) then if corpo_a then corpo_a, tinha = nil, false; zerar() end; return end
    if ctx:call("get_KindID") ~= LEON then zerar(); tinha = false; return end
    local a = corpo:get_address()
    if a ~= corpo_a then corpo_a, tinha = a, false; zerar() end
    local cabeca, upd = ctx:call("get_HeadUpdater"), ctx:call("get_BodyUpdater")
    local ac = cabeca and cabeca:call("get_AccessoryDriver")
    if not ac or not upd then return end
    local tem = ac:call("checkEquip", LANTERNA) == true
    local escuro = ctx:call("get_IsLightArea") == true
    if escuro ~= escuro_antes then
        if escuro_antes ~= nil then L((escuro and "entrei no escuro" or "sai do escuro") .. " (" .. quem() .. ")" .. (tem and ", lanterna na mao" or "")) end
        escuro_antes = escuro
    end
    if not tem then
        if conferir then L("conferido: a lanterna saiu da mao") elseif tinha and fora then L(string.format("o jogo guardou sozinho em %.1f s", agora - fora)) end
        tinha = false; zerar(); return
    end
    tinha = true
    if conferir and agora >= conferir then conferir = nil; L("a lanterna ainda esta na mao depois de guardar (" .. vezes .. ")") end
    local nao = impedido(ctx)
    if nao then cortou = (not escuro or sem_zona) and nao or cortou; livre, sem_zona = nil, nil; if fora then fora = agora end; return end
    if vezes >= VEZES or agora - tentou < DE_NOVO then return end
    if escuro then
        fora, livre = nil, nil
        if dentro_da_zona(corpo) ~= false then sem_zona = nil; return end
        sem_zona = sem_zona or agora
        if agora - sem_zona >= SEM_ZONA then guardar(upd, "o jogo achava que eu estava no escuro, sem nenhuma zona escura em volta") end
        return
    end
    sem_zona = nil
    fora = fora or agora
    local maos = algum(ctx, MAOS)
    if maos then cortou, livre = maos, nil else livre = livre or agora end
    -- a animacao de guardar esta tocando agora: espera por ela, ate o limite
    local tocando = sim(ctx, "get_IsLightSwitchingOff") or sim(ctx, "get_IsLightSwitchingOn")
    if livre and (agora - livre >= CALMA and not tocando or agora - fora >= LIMITE) then
        guardar(upd, string.format("%.1f s fora do escuro e o jogo nao guardou%s", agora - fora, tocando and " (animacao presa)" or ""))
    end
end
-- so para o registro: a lanterna no boneco de cada amigo, para saber de que lado ela ficou presa se acontecer outra vez
local nos_bonecos, vez_b = {}, -10
local function anotar_boneco(k, peca)
    local tem = peca("ac0000_00") ~= nil
    if tem ~= (nos_bonecos[k] or false) then nos_bonecos[k] = tem; L("boneco do " .. k .. ": lanterna " .. (tem and "na mao" or "guardada")) end
end
local function anotar_bonecos()
    if coop_boneco_peca then anotar_boneco("parceiro", coop_boneco_peca) end -- 2 jogadores
    for k, b in pairs(coop_bonecos or {}) do if type(b) == "table" and b.peca then anotar_boneco("P" .. tostring(k), b.peca) end end -- 4 jogadores
end
local vez, erro = -10, nil
re.on_pre_application_entry("UpdateBehavior", function()
    local agora = os.clock()
    if agora - vez < 0.25 and agora >= vez then return end
    vez = agora
    local ok, e = pcall(olhar, agora)
    if ok and (agora - vez_b >= 1 or agora < vez_b) then vez_b = agora; ok, e = pcall(anotar_bonecos) end
    if not ok and tostring(e) ~= erro then erro = tostring(e); L("erro: " .. erro:sub(1, 160)) end
end)
function coop_lanterna_estado() return { linhas = linhas, vezes = vezes, fora = fora, sem_zona = sem_zona } end -- para teste
