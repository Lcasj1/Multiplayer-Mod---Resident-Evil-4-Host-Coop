-- Passo 9: sincroniza as marcas da historia que liberam inimigos.
-- So mexe nas marcas que algum nascedouro de inimigo usa, e so liga (nunca desliga).
-- Se uma marca esta ligada no jogo de alguem perto e desligada no seu, liga no seu.
local jogador_eu = coop_eu or function() local cm = sdk.get_managed_singleton("chainsaw.CharacterManager"); return cm and cm:call("getPlayerContextRef") or nil end -- v120: coop_0_pecas.lua
local function L(m) log.info("[coop_flags] " .. m) end
local frame, txt = 0, "marcas: aguardando"
local guids = {}        -- texto do guid -> objeto Guid
local ligadas = {}      -- lista de textos ligados aqui (enviada ao parceiro)
local pedidas = {}      -- texto -> frame em que pedi para ligar
local flag_ids = {}     -- texto -> inimigos que dependem dela

local function coletar()
    local scene = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
    local comps = scene:call("findComponents(System.Type)", sdk.typeof("chainsaw.SpawnController"))
    for _, ctl in ipairs(comps and comps:get_elements() or {}) do
        pcall(function()
            local cond = ctl:call("get_SpawnCondition")
            if not cond then return end
            local arr = cond:get_field("_CheckFlags")
            -- quais inimigos este nascedouro solta (para so ligar marca de inimigo que falta)
            local ids = {}
            pcall(function()
                local alvos = ctl:call("get_SpawnTargets")
                for _, p in ipairs(alvos and alvos:get_elements() or {}) do
                    local okid, s = pcall(function() return p:call("get_ContextID"):call("ToString()") end)
                    if okid and s then ids[#ids + 1] = s end
                end
            end)
            -- v121: o nascedouro de ONDAS so mostra a lista acima depois que a luta comecou aqui. Quem ficou para tras (ou foi puxado por cima do
            -- ponto onde ela comeca) nunca ligava a marca e via os outros lutando com ninguem. Esta lista tem todos, de todas as ondas
            pcall(function()
                if ctl:get_type_definition():get_full_name() ~= "chainsaw.CharacterSpawnWaveController" then return end
                local todos = ctl:call("get_CharacterSpawnParamList")
                for i = 0, (todos and todos:call("get_Count") or 0) - 1 do
                    local okid, s = pcall(function() return todos:call("get_Item", i):call("get_ContextID"):call("ToString()") end)
                    if okid and s then ids[#ids + 1] = s end
                end
            end)
            for _, it in ipairs(arr and arr:get_elements() or {}) do
                local g = it:get_field("_CheckFlag")
                local s = g and g:call("ToString()")
                if s and not guids[s] then guids[s] = g end
                if s then
                    flag_ids[s] = flag_ids[s] or {}
                    for _, i in ipairs(ids) do flag_ids[s][i] = true end
                end
            end
        end)
    end
end

-- v121: estas contam ate onde CADA UM ja foi na parte da Ashley. Ligadas de fora, desligavam o elevador da biblioteca de quem ainda ia subir.
-- Os inimigos que elas soltam continuam vindo do outro jogo, pelo pedido direto (coop_spawns.lua)
local DE_CADA_UM = { ["319b884a-a483-4640-8284-e7cc87edb40f"] = true, ["f1c50967-4252-41e1-b454-7167ea5995da"] = true,
    ["570d61ae-b65a-4a7d-83b1-a553dffce778"] = true, ["9d358414-061c-4a13-b9f5-b170d1e2c1a6"] = true,
    -- v121: estas tambem TRANCAM uma porta atras de quem passou. Ligadas de fora, quem ficou para tras era trancado do lado de fora:
    -- portao da vila e casa do cacador (cap. 1), porta da cabana do Luis (cap. 5: as duas metades do cerco e os inimigos da cena)
    ["1dd0f249-88cb-400c-bb0a-3994e056b457"] = true, ["ee78d29e-d022-48c4-bac1-77e35522614c"] = true,
    ["c2aeb8e2-38cc-47c3-8bf0-e9dc1dfb9413"] = true, ["ebe6b7ea-4558-4472-8f5f-63f268a5e053"] = true, ["4fe11af4-f27e-4a35-aeb6-0ed3d2ff51ff"] = true }
function coop_lista_flags() return ligadas end

-- Jogo "estavel": seu Leon existe, nao pulou de lugar (carregamento/cena) nos ultimos 10 s,
-- nenhuma cena (cutscene) rodando, e o jogador do pacote r esta a menos de `dist` metros.
local estavel_desde, ultima_pos = nil, nil
local function em_cena()
    local ok, v = pcall(function()
        -- v98: antes perguntava ao TimelineEventManager por funcoes que ele nao tem, e a resposta era sempre "nao": inimigo e marca
        -- da historia eram pedidos no meio da cutscene. Esta e a mesma pergunta que o resto do mod faz.
        return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true
    end)
    return ok and v
end
re.on_frame(function()
    local ok = pcall(function()
        local ctx = jogador_eu()
        local p = ctx and ctx:call("get_Position")
        if not p or em_cena() then estavel_desde, ultima_pos = nil, nil; return end
        if ultima_pos and ((p.x - ultima_pos.x) ^ 2 + (p.z - ultima_pos.z) ^ 2) > 25 then estavel_desde = nil end
        ultima_pos = { x = p.x, y = p.y, z = p.z }
        estavel_desde = estavel_desde or os.clock()
    end)
    if not ok then estavel_desde = nil end
end)
function coop_jogo_estavel(r, dist)
    if not estavel_desde or os.clock() - estavel_desde < 10 or not ultima_pos then return false end
    if not r or not r.x then return false end
    local d2 = (r.x - ultima_pos.x) ^ 2 + (r.y - ultima_pos.y) ^ 2 + (r.z - ultima_pos.z) ^ 2
    return d2 < dist * dist
end

local coletado_em = nil
re.on_frame(function()
    frame = frame + 1
    -- v53: desencontrado das outras tarefas periodicas (antes caia no mesmo quadro que portas, itens e menu)
    if (frame + 15) % 60 == 0 then
        local ok, e = pcall(function()
            local mgr = sdk.get_managed_singleton("chainsaw.ScenarioFlagManager")
            if not mgr then return end
            -- v53: procurar os nascedouros na cena toda pesa; antes era a cada segundo, agora a cada 10 s
            if not coletado_em or frame - coletado_em >= 600 then coletar(); coletado_em = frame end
            local novo, total = {}, 0
            local aqui = {}
            for s, g in pairs(guids) do
                total = total + 1
                local okc, v = pcall(function() return mgr:call("checkFlag(System.Guid)", g) end)
                if okc and v then novo[#novo + 1] = s; aqui[s] = true end
            end
            ligadas = novo
            local pedi, deles = 0, {}
            for _, J in ipairs(coop_outros and coop_outros(3) or {}) do
                if coop_jogo_estavel(J.r, 40) and type(J.r.f) == "table" then for _, s in ipairs(J.r.f) do deles[s] = true end end
            end
            local n_deles = 0
            for s in pairs(deles) do
                n_deles = n_deles + 1
                -- so liga a marca se ela solta algum inimigo que existe no parceiro e falta aqui
                local precisa = false
                for i in pairs(flag_ids[s] or {}) do if coop_faltando and coop_faltando[i] then precisa = true end end
                if precisa and guids[s] and not aqui[s] and not pedidas[s] and not DE_CADA_UM[s:lower()] then
                    pedidas[s] = frame
                    pedi = pedi + 1
                    local okr, er = pcall(function() mgr:call("requestSetFlag(System.Guid, System.Boolean)", guids[s], true) end)
                    L("liguei marca " .. s .. " ok=" .. tostring(okr) .. " " .. tostring(er))
                end
            end
            txt = string.format("marcas: %d vistas, %d ligadas aqui, %d ligadas nos outros, %d pedidas agora", total, #novo, n_deles, pedi)
        end)
        if not ok then txt = "marcas erro: " .. tostring(e) end
    end
    if not coop_hud_limpo then draw.text(txt, 20, 140, 0xFFFFCC66) end
end)

-- v80: save carregado (o posicao.lua chama uns 2 s depois): esquece o que era da partida anterior,
-- como o Reset scripts fazia. Opcoes e escolhas do menu ficam.
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    guids, ligadas, pedidas, flag_ids = {}, {}, {}, {}
    estavel_desde, ultima_pos, coletado_em = nil, nil, nil
end
