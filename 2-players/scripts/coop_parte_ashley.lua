-- v115: a parte em que se joga com a Ashley, com uma Ashley para cada jogador.
-- O corpo, a pose, a lanterna na mao e as armaduras ja passam pelo mesmo caminho do resto do jogo (boneco e coop_inimigos.lua). Aqui fica o
-- que so existe nessa parte:
--   1) a luz da lanterna para as armaduras. No jogo cada armadura "esquenta" com a luz e para. Cada jogo so conta a luz da SUA Ashley: a armadura
--      parava na tela de um e seguia andando na do outro. Agora vale a luz de qualquer um: quem ilumina manda o calor e os outros usam o maior;
--   2) a luz da lanterna do parceiro aparece na sua tela (copia da sua, sem sombra, para nao pesar).
-- No pacote (so quando ha o que mandar): ac = { { armadura, calor }, ... } e la = { x, y, z, qx, qy, qz, qw }
local jogador_eu = coop_eu or function() local cm = sdk.get_managed_singleton("chainsaw.CharacterManager"); return cm and cm:call("getPlayerContextRef") or nil end -- v120: coop_0_pecas.lua
local corpo_eu = coop_eu_corpo or function() local c = jogador_eu(); return c and c:call("get_BodyGameObject") or nil end
local KIND = 110000
local function unico(n) return sdk.get_managed_singleton(n) end
local function num(v) return type(v) == "number" and v == v and math.abs(v) < 1e6 and v or nil end
local linhas, erros = {}, 0
local function L(m) if #linhas < 60 then linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m; if coop_log_gravar then coop_log_gravar("coop/parte_ashley_log.json", linhas) end end end
local function tentar(onde, f, ...)
    local ok, a = pcall(f, ...)
    if ok then return a end
    erros = erros + 1
    if erros <= 8 then L("erro em " .. onde .. ": " .. tostring(a):sub(1, 160)) end
end
local function jogador() return jogador_eu() end
local function sou_ashley()
    local ok, v = pcall(function() local c = jogador(); return c ~= nil and c:call("get_KindID") == KIND end)
    return ok and v
end
coop_sou_ashley = sou_ashley

-- ===== 1) o calor das armaduras =====
local iluminada = {} -- endereco do contexto -> hora em que a luz daqui bateu nela
local quente = false
pcall(function()
    sdk.hook(sdk.find_type_definition("chainsaw.Ch1d6z0HeadUpdater"):get_method("onSensorLighting"), function(args)
        pcall(function()
            local c = sdk.to_managed_object(args[2]):call("get_Context")
            if c then iluminada[c:get_address()] = os.clock(); quente = true end
        end)
    end, function(r) return r end)
end)
local function calor_meu() -- so das que a MINHA luz esta batendo: sem isso um repetiria o calor do outro para sempre
    if not quente or not coop_estado then return nil end
    local agora, l = os.clock(), {}
    quente = false
    for a, t in pairs(iluminada) do if agora - t > 0.4 then iluminada[a] = nil else quente = true end end
    if not quente then return nil end
    local _, por_id = coop_estado()
    for id, c in pairs(por_id) do
        if iluminada[c:get_address()] and #l < 12 then
            local h = num(c:call("get_HeatValue"))
            if h and h > 0 then l[#l + 1] = { id, math.floor(h * 100) / 100 } end
        end
    end
    return #l > 0 and l or nil
end
local function calor_dele(l)
    if type(l) ~= "table" or #l == 0 or not coop_estado then return end
    local _, por_id = coop_estado()
    for i = 1, math.min(#l, 12) do
        local e = l[i]
        local c, h = type(e) == "table" and por_id[e[1]] or nil, type(e) == "table" and num(e[2]) or nil
        if c and h and h > 0 and h < 100000 and c:get_type_definition():get_full_name() == "chainsaw.Ch1d6z0Context" then
            if c:call("get_IsEliminated") ~= true and (num(c:call("get_HeatValue")) or h) < h then c:call("set_HeatValue", h) end
        end
    end
end

-- ===== 2) a luz da lanterna =====
local TIPOS = { "via.render.PointLight", "via.render.SpotLight", "via.render.IESLight" }
local COPIA = { "Color", "Intensity", "Temperature", "BlackBodyRadiation", "BounceIntensity", "MinRoughness", "AOEfficiency", "VolumetricScatteringIntensity", "PhotometricUnit",
    "Radius", "ReferenceEffectiveRange", "EffectiveRange", "IlluminanceThreshold", "Cone", "Spread", "Falloff", "ImportantLevel" }
local minha = nil  -- { luz, tr, corpo, tipo, desde }
local modelo = nil -- { tipo, valores }
local procurei = -10
local function vivo(o) local ok, v = pcall(function() return o:read_qword(0x10) ~= 0 end); return ok and v end
local function ache_luz(tr, fundo)
    local f, n = tr:call("get_Child"), 0
    while f and n < 80 do
        n = n + 1
        local go = f:call("get_GameObject")
        for _, t in ipairs(TIPOS) do
            local c = go:call("getComponent(System.Type)", sdk.typeof(t))
            if c and c:call("get_Enabled") == true then return c, f, t end
        end
        if fundo > 0 then local a, b, t = ache_luz(f, fundo - 1); if a then return a, b, t end end
        f = f:call("get_Next")
    end
end
local function luz_minha()
    local corpo = jogador():call("get_BodyGameObject")
    if not corpo then minha = nil; return nil end
    local e = corpo:get_address()
    if minha and (minha.corpo ~= e or not vivo(minha.luz) or not vivo(minha.tr)) then minha = nil end
    if not minha then
        if os.clock() - procurei < 1 then return nil end
        procurei = os.clock()
        local l, tr, t = ache_luz(corpo:call("get_Transform"), 4)
        if not l then return nil end
        minha = { luz = l:add_ref(), tr = tr:add_ref(), corpo = e, tipo = t }
        local v = {}
        for _, p in ipairs(COPIA) do pcall(function() if l:get_type_definition():get_method("get_" .. p) then v[p] = l:call("get_" .. p) end end) end
        modelo = { tipo = t, v = v }
        L("lanterna daqui: " .. t)
    end
    if minha.luz:call("get_Enabled") ~= true or minha.tr:call("get_GameObject"):call("get_DrawSelf") ~= true then return nil end
    local p, r = minha.tr:call("get_Position"), minha.tr:call("get_Rotation")
    local function a(x) return math.floor(x * 100 + 0.5) / 100 end
    return { a(p.x), a(p.y), a(p.z), a(r.x), a(r.y), a(r.z), a(r.w) }
end
local dele = {} -- k -> { go, tr, luz, pasta, tipo, em, p, q }
local function apagar(k)
    local d = dele[k]
    if d and d.acesa then d.acesa = false; pcall(function() d.luz:call("set_Enabled", false) end) end
end
local function esquecer(k) apagar(k); dele[k] = nil end
local function criar_luz(k)
    local pasta = jogador():call("get_BodyGameObject"):call("get_Folder")
    local go = sdk.find_type_definition("via.GameObject"):get_method("create(System.String, via.Folder)"):call(nil, "coop_luz_j" .. k, pasta)
    if not go then return nil end
    go = go:add_ref(); go:call(".ctor")
    local luz = go:call("createComponent(System.Type)", sdk.typeof(modelo.tipo))
    if not luz then return nil end
    luz = luz:add_ref(); luz:call(".ctor()")
    for p, v in pairs(modelo.v) do pcall(function() luz:call("set_" .. p, v) end) end
    pcall(function() luz:call("set_ShadowEnable", false) end)
    luz:call("set_Enabled", true)
    L("lanterna do P" .. k)
    return { go = go, tr = go:call("get_Transform"):add_ref(), luz = luz, pasta = pasta and pasta:get_address(), tipo = modelo.tipo, acesa = true, t = os.clock() }
end
local falhou_luz = 0
local function luz_dele(k, l)
    local v = type(l) == "table" and #l == 7 and l or nil
    if v then for i = 1, 7 do if not num(v[i]) then v = nil; break end end end
    if not v or not modelo or falhou_luz > 3 or (coop_esconder_parceiros and coop_esconder_parceiros()) then apagar(k); return end
    local d = dele[k]
    if d and (not vivo(d.luz) or not vivo(d.tr) or d.tipo ~= modelo.tipo) then esquecer(k); d = nil end
    local eu = jogador():call("get_Position")
    if (v[1] - eu.x) ^ 2 + (v[2] - eu.y) ^ 2 + (v[3] - eu.z) ^ 2 > 2500 then apagar(k); return end -- a mais de 50 m
    if not d then
        local ok, n = pcall(criar_luz, k)
        if not ok or not n then falhou_luz = falhou_luz + 1; L("luz do P" .. k .. " nao deu: " .. tostring(n)); return end
        d = n; dele[k] = d
    end
    if not d.acesa then d.acesa = true; d.p = nil; d.luz:call("set_Enabled", true) end
    local agora = os.clock()
    local f = d.p and math.min(1, (agora - d.t) * 14) or 1
    d.t = agora
    if d.p and (d.p.x - v[1]) ^ 2 + (d.p.y - v[2]) ^ 2 + (d.p.z - v[3]) ^ 2 > 9 then f = 1 end
    d.p = d.p or { x = v[1], y = v[2], z = v[3] }
    d.p.x, d.p.y, d.p.z = d.p.x + (v[1] - d.p.x) * f, d.p.y + (v[2] - d.p.y) * f, d.p.z + (v[3] - d.p.z) * f
    d.tr:call("set_Position", Vector3f.new(d.p.x, d.p.y, d.p.z))
    local n = math.sqrt(v[4] ^ 2 + v[5] ^ 2 + v[6] ^ 2 + v[7] ^ 2)
    if n > 0.5 then d.tr:call("set_Rotation", Quaternion.new(v[7] / n, v[4] / n, v[5] / n, v[6] / n)) end
end

-- ===== 3) v121: save que ficou travado numa versao anterior =====
-- a marca "ja peguei a insignia" veio do jogo do outro, e com ela o jogo desliga o elevador da biblioteca de quem nunca subiu nele. Quem nunca usou
-- o elevador (registro 1 = andar 0; registro 0 sem o bit 2, que liga na chegada) nao pode ter pegado a insignia: a marca sai. Ela volta quando a
-- pessoa, ja com a insignia na mochila, termina o puzzle das lanternas
local ELEV, LUZES, VOLTA = 0x200B0AF2, 0x200B0B14, "319b884a-a483-4640-8284-e7cc87edb40f"
local olhei_em, tirei, guid_volta = -10, 0, nil
local function marca_de_volta()
    if os.clock() - olhei_em < 1 then return end
    olhei_em = os.clock()
    if not sou_ashley() then return end
    local gm = unico("chainsaw.GimmickManager")
    local col = gm and gm:get_field("_Context")
    if not col or col:call("ContainsKey", ELEV) ~= true then return end
    local function registro(cod, i) return math.floor(tonumber(col:call("get_Item", cod):call("getAttr(System.Int32)", i)) or 0) & 0xFF end
    guid_volta = guid_volta or sdk.find_type_definition("System.Guid"):get_method("Parse(System.String)"):call(nil, VOLTA)
    local sf = unico("chainsaw.ScenarioFlagManager")
    local ligada = sf:call("checkFlag(System.Guid)", guid_volta) == true
    local usou = registro(ELEV, 1) ~= 0 or registro(ELEV, 0) & 2 ~= 0
    if ligada and not usou and tirei < 5 then
        tirei = tirei + 1
        sf:call("requestSetFlag(System.Guid, System.Boolean)", guid_volta, false)
        L("o elevador da biblioteca estava desligado pela insignia do outro: liguei de novo")
    elseif not ligada and usou and col:call("ContainsKey", LUZES) == true and registro(LUZES, 0) ~= 0 and coop_historia_tenho and coop_historia_tenho(513) then
        sf:call("requestSetFlag(System.Guid, System.Boolean)", guid_volta, true)
        L("insignia na mochila e lanternas prontas: caminho de volta ligado")
    end
end

coop_extras = coop_extras or {}
coop_extras.ac = function() return tentar("calor", calor_meu) end
coop_extras.la = function() if sou_ashley() then return tentar("lanterna", luz_minha) end minha = nil; return nil end

local vistos = {}
local function outros(seg) if coop_outros then return coop_outros(seg) end return coop_mundo_lib and coop_mundo_lib.outros and coop_mundo_lib.outros(seg) or {} end
re.on_frame(function()
    if not pcall(function() assert(corpo_eu()) end) then dele, minha = {}, nil; return end
    if coop_novos then coop_novos(vistos, function(_, r) if r.ac then tentar("calor dele", calor_dele, r.ac) end end)
    elseif coop_ler_remoto and coop_remoto_seq ~= vistos[1] then -- versao de 2 jogadores
        vistos[1] = coop_remoto_seq
        local r = coop_ler_remoto()
        if type(r) == "table" and r.ac then tentar("calor dele", calor_dele, r.ac) end
    end
    tentar("marca de volta", marca_de_volta)
    local aqui = {}
    if modelo then
        for _, J in ipairs(outros(1.5)) do if J.r.la then aqui[J.k] = true; tentar("luz dele", luz_dele, J.k, J.r.la) end end
        for k in pairs(dele) do if not aqui[k] then apagar(k) end end
    end
end)
re.on_script_reset(function() for k in pairs(dele) do apagar(k) end end)
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() for k in pairs(dele) do apagar(k) end; dele, minha, iluminada, falhou_luz, tirei = {}, nil, {}, 0, 0 end
coop_ao_trocar_jogador = coop_ao_trocar_jogador or {}
coop_ao_trocar_jogador[#coop_ao_trocar_jogador + 1] = function(k) vistos[k] = nil; esquecer(k) end
function coop_parte_ashley_estado() return { dele = dele, modelo = modelo, minha = minha, erros = erros } end -- para teste
