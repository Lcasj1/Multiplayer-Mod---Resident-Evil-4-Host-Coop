-- Passo 8: quando um inimigo existe no jogo de outro jogador perto de voce e nao no seu, procura o "nascedouro" (spawner) dele aqui
-- e pede para ele nascer tambem.
-- v87: usa a lista que o coop_inimigos junta dos ultimos pacotes (os parados vao menos vezes e nao somem da conta);
-- nao pede de volta quem ja morreu aqui (antes um inimigo que voce ja tinha matado podia nascer de novo); procura na
-- cena so quando falta alguem que ainda nao foi procurado, com espera cada vez maior quando nao acha (antes varria a
-- cena a cada 1,5 s enquanto faltasse qualquer um, com um tranco a cada vez), e sem o diagnostico antigo.
local frame, txt = 0, "spawns: aguardando"
local pedidos = {}   -- codigo -> { hora do pedido, vezes }
local procurado = {} -- codigo -> { hora em que vale procurar de novo, espera } (v95: tudo pelo relogio; a 144 fps as esperas caiam para menos da metade)
local falta_desde = {} -- codigo -> hora em que comecou a faltar (as ondas e o sorteio nascem com atraso proprio)
local como_ler = nil -- jeito de ler o codigo que funcionou (metodo ou campo)
local function L(m) log.info("[coop_spawns] " .. m) end
-- v117: perto de voce o pedido sai com 1,5 s de falta, e nao 4 (o inimigo aparecia atrasado). So se a area dele ja esta carregada e
-- ativa aqui; se nao estiver, vale a espera de antes
local ESPERA, ESPERA_PERTO, PERTO = 4, 1.5, 45
local function area_pronta(p)
    local ok, v = pcall(function()
        local cm, area = sdk.get_managed_singleton("chainsaw.CharacterManager"), p:get_field("_StageID")
        return cm:call("isReady", area) == true and cm:call("isActive", area) == true
    end)
    return ok and v
end
local function meu_lugar()
    local ok, p = pcall(function() return sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef"):call("get_Position") end)
    return ok and p or nil
end

local function texto(v) local ok, s = pcall(function() return v:call("ToString()") end); return ok and s or nil end
local function id_do_param(p)
    if como_ler then
        local ok, v = pcall(function() if como_ler[1] then return p:call(como_ler[2]) end; return p:get_field(como_ler[2]) end)
        local s = ok and v and texto(v)
        if s then return s end
    end
    for _, n in ipairs({ "get_ContextID", "get_ID", "get_SpawnerID", "get_SpawnID" }) do
        local ok, v = pcall(function() return p:call(n) end)
        local s = ok and v and texto(v)
        if s then como_ler = { true, n }; return s end
    end
    for _, f in ipairs({ "_ContextID", "_ID", "_SpawnerID", "<ContextID>k__BackingField", "_SpawnID" }) do
        local ok, v = pcall(function() return p:get_field(f) end)
        local s = ok and v and texto(v)
        if s then como_ler = { false, f }; return s end
    end
end

-- v99: por que este inimigo nao nasceu? (so escreve no registro; nao muda nada no jogo)
local contado = {}
local function situacao(p, ctl, s, pedido)
    if (contado[s] or 0) >= 3 then return end
    contado[s] = (contado[s] or 0) + 1
    local function v(f) local ok, x = pcall(f); if ok then return tostring(x) end; return "?" end
    local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
    local area = p:get_field("_StageID")
    local ctx = p:call("get_ContextID")
    local bk = nil
    pcall(function()
        local db = cm:get_field("<CharacterBackupDB>k__BackingField")
        if db:call("ContainsKey", ctx:call("get_Code")) == true then bk = db:call("get_Item", ctx:call("get_Code")) end
    end)
    L(string.format("situacao de %s%s: estado=%s pronto=%s pedido=%s nascedouro=%s area %s acordada=%s ativa=%s vivo=%s fora=%s guardado=%s vida=%s fora=%s", s, pedido and " (antes do pedido)" or "",
        v(function() return p:call("get_StatusFlag") end), v(function() return p:get_field("RequestedReady") end), v(function() return p:get_field("RequestedSpawn") end),
        v(function() return ctl:call("get_SpawnEnabled") end), tostring(area), v(function() return cm:call("isReady", area) end), v(function() return cm:call("isActive", area) end),
        v(function() return cm:call("getContextRef", ctx) ~= nil end), v(function() return cm:call("getContextRef", ctx):call("get_IsEliminated") end),
        tostring(bk ~= nil), v(function() return bk and bk:get_field("_HP") end), v(function() return bk and bk:get_field("_IsEliminated") end)))
end

local function tentar(faltando)
    local scene = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
    local comps = scene:call("findComponents(System.Type)", sdk.typeof("chainsaw.CharacterSpawnController"))
    local achou = 0
    for _, ctl in ipairs(comps and comps:get_elements() or {}) do
        local alvos = ctl:call("get_SpawnTargets")
        for _, p in ipairs(alvos and alvos:get_elements() or {}) do
            local s = p and p:read_qword(0x10) ~= 0 and id_do_param(p) -- v119: ponto de nascer que a area ja descarregou: pula
            if s and faltando[s] and (faltando[s] ~= "cedo" or area_pronta(p)) then
                -- pede so uma vez cada inimigo (pedir de novo com ele carregando deixava ele preso)
                local ja = false
                pcall(function() ja = p:get_field("RequestedReady") or p:get_field("RequestedSpawn") end)
                pcall(situacao, p, ctl, s, not ja)
                -- v111: cancelado aqui sem nunca ter nascido: o pedido sozinho nao fazia nada (registro de 26/12: "estado=9", pedido 2 vezes)
                if coop_descancelar then
                    local okd, sim = pcall(coop_descancelar, p)
                    if okd and sim then ja = false; L("estava cancelado aqui, liberado: " .. s) end
                end
                if not ja then
                    local q = pedidos[s] or { 0, 0 }
                    pedidos[s] = { os.clock(), q[2] + 1 }
                    achou = achou + 1
                    -- so o pedido simples (o que fez o Salvador nascer certo); o resto quebrava o carregamento
                    pcall(function() ctl:call("setSpawnEnabled", true) end)
                    local ok = pcall(function() ctl:call("permitSpawn", p) end)
                    L("pedi spawn de " .. s .. " ok=" .. tostring(ok) .. " vez " .. pedidos[s][2])
                end
            end
        end
    end
    return achou
end

local function conferir()
    local lista_j = coop_outros and coop_outros(3) or {}
    if #lista_j == 0 then coop_faltando = {}; return end
    -- trava de seguranca: so pede spawn com o jogo estavel ha 10 s, e so do que existe no jogo de quem esta perto (mesma area)
    local dele, mortos, perto = {}, {}, 0
    for _, J in ipairs(lista_j) do
        if coop_jogo_estavel and coop_jogo_estavel(J.r, 40) and coop_inimigos_jogador then
            perto = perto + 1
            local d
            d, mortos = coop_inimigos_jogador(J.k)
            for id, x in pairs(d) do
                local y = dele[id]
                -- varios contam do mesmo inimigo: vale quem ja viu mais mortes dele; empate, o que esta vivo e mais novo
                if not y or (x.g or 0) > (y.g or 0) or ((x.g or 0) == (y.g or 0) and (x.hp or 0) > 0 and x.t > y.t) then dele[id] = x end
            end
        end
    end
    if perto == 0 then
        txt = "spawns: pausado (carregando, cena ou ninguem perto)"
        coop_faltando = {}
        return
    end
    if not next(dele) then coop_faltando = {}; txt = "spawns: nada falta"; return end
    local lista = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("get_EnemyContextList")
    local tenho = {}
    for i = 0, lista:call("get_Count") - 1 do
        local ok, s = pcall(function() return lista:call("get_Item", i):call("get_SpawnerID"):call("ToString()") end)
        if ok and s then tenho[s] = true end
    end
    local agora, faltando, procurar, n = os.clock(), {}, false, 0
    local pode, eu = {}, meu_lugar() -- pode: quem ja da para pedir ("cedo" = antes dos 4 s)
    for id, d in pairs(dele) do
        local m = mortos[id]
        if not tenho[id] and agora - d.t < 2 and (d.hp or 0) > 0 and not (m and m.g > (d.g or 0)) then
            n = n + 1
            falta_desde[id] = falta_desde[id] or agora
            local q, w = pedidos[id], procurado[id]
            local ha = agora - falta_desde[id]
            if ha >= ESPERA then faltando[id], pode[id] = true, true
            elseif ha >= ESPERA_PERTO and eu and d.x and (eu.x - d.x) ^ 2 + (eu.y - d.y) ^ 2 + (eu.z - d.z) ^ 2 < PERTO * PERTO then pode[id] = "cedo" end
            -- pedido feito e ainda nao nasceu: espera 20 s antes da segunda (e ultima) vez
            if pode[id] and not (q and (q[2] >= 2 or agora - q[1] < 20)) and not (w and agora < w[1]) then procurar = true end
        else falta_desde[id] = nil end
    end
    coop_faltando = faltando
    local achou = 0
    if procurar then
        local alvo = {}
        for id, quando in pairs(pode) do
            local q, w = pedidos[id], procurado[id]
            if not (q and (q[2] >= 2 or agora - q[1] < 20)) then
                alvo[id] = quando
                local espera = quando ~= "cedo" and w and math.min(w[2] * 2, 45) or 1.4
                procurado[id] = { agora + espera, espera }
            end
        end
        local ok, r = pcall(tentar, alvo)
        if ok then achou = r
        else -- o jogo as vezes devolve a lista pela metade: tenta de novo logo, sem aumentar a espera
            for id in pairs(alvo) do procurado[id] = { agora + 0.5, 0.7 } end
            L("procura falhou, de novo em 0,5 s: " .. tostring(r):sub(1, 120))
        end
    end
    txt = string.format("spawns: %d so nos outros jogos, %d pedidos agora", n, achou)
end

local conferi_em = 0
re.on_frame(function()
    frame = frame + 1
    -- v53: desencontrado das outras tarefas periodicas
    -- v117: com alguem faltando, confere a cada 0,4 s
    if (frame + 45) % 90 == 0 or next(falta_desde) and os.clock() - conferi_em >= 0.4 then
        conferi_em = os.clock()
        local ok, e = pcall(conferir)
        if not ok then txt = "spawns erro: " .. tostring(e) end
    end
    if not coop_hud_limpo then draw.text(txt, 20, 120, 0xFFAAAAFF) end
end)

-- v80: save carregado (o posicao.lua chama uns 2 s depois): esquece o que era da partida anterior.
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() pedidos, procurado, falta_desde, contado = {}, {}, {}, {} end
