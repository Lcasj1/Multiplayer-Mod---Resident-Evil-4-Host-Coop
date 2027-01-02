-- RE4 Coop v111: o Verdugo igual em todos os jogos (a luta do castelo e o que o modo aleatorio poe em outro lugar).
-- Lugar, golpes, vida e morte ja vem do coop_inimigos.lua. Faltava o que cada jogo decidia sozinho:
--   1) congelar no nitrogenio: gelava no jogo de quem abriu o chuveiro, e no dos outros ele continuava andando;
--   2) entrar no teto ou no chao: sumia para um e, para o outro, ficava em pe no lugar.
-- Agora vale o jogo de quem manda nele. Quem congela passa a mandar ate ele sair do gelo. No pacote: vd = { { codigo, escondido, gelo }, ... }
-- (gelo = segundos que faltam, -1 = nao esta congelado). O mesmo arquivo nas versoes de 2 e de 4 jogadores.
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 150 then table.remove(linhas, 31) end
    if coop_log_gravar then coop_log_gravar("coop/verdugo_log.json", linhas) end
end
local erros = 0
local function tentar(onde, f, ...)
    local ok, a = pcall(f, ...)
    if ok then return a end
    erros = erros + 1
    if erros <= 10 then L("erro em " .. onde .. ": " .. tostring(a):sub(1, 200)) end
end
local V = {}          -- codigo -> { c, h = cabeca, b = corpo, ba = endereco do corpo, nativo, visual, seg }
local por_corpo = {}  -- endereco do corpo -> o mesmo
local chamando = false

local function outros(seg)
    if coop_outros then return coop_outros(seg) end
    local r = coop_ler_remoto and coop_ler_remoto()
    if r and (coop_remoto_seq or 0) >= 2 and coop_remoto_chegou and os.clock() - coop_remoto_chegou < seg then return { { k = 2, r = r } } end
    return {}
end

local eh = {} -- tipo do contexto -> e um Verdugo?
-- v119: o corpo ainda existe? A area saiu da memoria entre uma procura e outra (registro de 29/12, 02:28: 10 erros no corpo apagado)
local VELHO = true
local function existe(b) return not VELHO or not coop_comp_vivo or coop_comp_vivo(b) end
local function procurar()
    if not coop_estado then return end
    local S, por_id = coop_estado()
    local vistos = {}
    for id, c in pairs(por_id or {}) do
        local td = c:get_type_definition()
        local tn = td and td:get_full_name() or ""
        if eh[tn] == nil then eh[tn] = tn:find("Ch1f2z0", 1, true) ~= nil end
        if eh[tn] then
            vistos[id] = true
            local v = V[id]
            local b = c:get_field("_BodyUpdater")
            local h = c:call("get_HeadUpdater")
            if b and h and (not v or v.ba ~= b:get_address()) and existe(b) then
                v = { c = c, b = b, h = h, ba = b:get_address(), nativo = h:call("get_IsHideMode") == true }
                v.visual = v.nativo
                V[id] = v
                L(id .. ": Verdugo na area")
            end
        end
    end
    por_corpo = {}
    for id, v in pairs(V) do if vistos[id] then por_corpo[v.ba] = v else V[id] = nil end end
end

-- os segundos de gelo que faltam ficam no FrozenInfo, dentro da cabeca
local campo_gelo = nil
local function gelo(v)
    if campo_gelo == nil then
        campo_gelo = false
        local td = v.h:get_type_definition()
        while td and not campo_gelo do
            for _, f in ipairs(td:get_fields()) do if f:get_type():get_full_name():find("FrozenInfo", 1, true) then campo_gelo = f:get_name(); break end end
            td = td:get_parent_type()
        end
    end
    return campo_gelo and v.h:get_field(campo_gelo) or nil
end
local function falta(v) local g = gelo(v); return g and g:read_float(0x18) or 3 end
local function por_falta(v, t) local g = gelo(v); if g then g:write_float(0x18, t) end end

local function esconder(v, sim, porque)
    chamando = true
    local ok, e = pcall(function() v.b:call("switchHideMode", sim, v.segundo == true) end)
    chamando = false
    if not ok then error(e) end
    v.visual = sim
    L(porque .. (sim and ": escondido" or ": aparecendo"))
end

-- o que o dono dele disse por ultimo, se for recente
local function do_dono(id, s)
    for _, J in ipairs(outros(1)) do
        if (J.k == s.dono or type(s.dono) ~= "number") and type(J.r.vd) == "table" then
            for _, e in ipairs(J.r.vd) do if e[1] == id then return e end end
        end
    end
end
local function cuidar(id, v, agora)
    local S = coop_estado()
    local s = S[id]
    if not s or not s.dono or s.morto_em then v.q = nil; return end
    if not existe(v.b) then V[id] = nil; por_corpo[v.ba] = nil; return end
    if coop_corpo_estado and coop_corpo_estado(v.b:call("get_GameObject")) ~= "pronto" then return end -- v117: corpo desligado ou que nem comecou
    local frio = v.h:call("get_IsFrozen") == true
    if frio and not v.frio and not v.forcado then -- congelou neste jogo
        v.congelei = true
        L(id .. ": congelou aqui")
    elseif not frio then v.congelei = nil end
    v.frio = frio
    if v.congelei and coop_inimigos_segurar then coop_inimigos_segurar(id, 0.5) end
    if s.dono == "eu" then
        v.q, v.solto_desde, v.forcado = nil, nil, false
        if v.visual ~= v.nativo then esconder(v, v.nativo, id .. ": agora mando eu") end
        return
    end
    local q = do_dono(id, s)
    v.q = q
    if not q then return end
    local t = tonumber(q[3]) or -1
    if t > 0 then
        v.solto_desde = nil
        if not frio and agora - (v.gelei_em or -10) > 1 then
            v.gelei_em, v.forcado = agora, true
            v.h:call("startFrozen")
            v.frio = v.h:call("get_IsFrozen") == true
            por_falta(v, t)
            L(id .. ": congelado como no jogo de quem manda nele")
        elseif frio and math.abs(falta(v) - t) > 0.5 then por_falta(v, t) end
    elseif frio and not v.congelei then
        v.solto_desde = v.solto_desde or agora
        if agora - v.solto_desde > 0.3 then
            v.solto_desde = nil
            v.h:call("endFrozen")
            v.frio, v.forcado = false, false
            L(id .. ": saiu do gelo")
        end
    else v.forcado = false end
    local quer = q[2] == 1
    if quer ~= v.visual then esconder(v, quer, id .. ": como no jogo de quem manda nele") end
end

pcall(function()
    sdk.hook(sdk.find_type_definition("chainsaw.Ch1f2z0BodyUpdater"):get_method("switchHideMode"), function(args)
        if chamando then return end
        pcall(function()
            local v = por_corpo[sdk.to_managed_object(args[2]):get_address()]
            if not v then return end
            local quer = sdk.to_int64(args[3]) & 1 == 1
            v.nativo, v.segundo = quer, sdk.to_int64(args[4]) & 1 == 1
            if v.q then quer = v.q[2] == 1; args[3] = sdk.to_ptr(quer and 1 or 0) end
            v.visual = quer
        end)
    end, function(r) return r end)
end)

local frame = 0
re.on_frame(function()
    frame = frame + 1
    if frame % 15 == 0 then tentar("procurar", procurar) end
    if next(V) == nil then return end
    local agora = os.clock()
    for id, v in pairs(V) do tentar("cuidar", cuidar, id, v, agora) end
end)

coop_extras = coop_extras or {}
coop_extras.vd = function()
    if next(V) == nil or not coop_estado then return nil end
    local S, l = coop_estado(), {}
    for id, v in pairs(V) do
        if S[id] and S[id].dono == "eu" then l[#l + 1] = { id, v.nativo and 1 or 0, v.frio and math.floor(falta(v) * 100) / 100 or -1 } end
    end
    return #l > 0 and l or nil
end
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() V, por_corpo = {}, {} end
function coop_verdugo_estado() return V end
