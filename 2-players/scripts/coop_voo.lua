-- v68: modo voo para sair do limbo (caiu fora do mapa). So funciona em quem esta HOSPEDANDO.
-- F3 liga/desliga. W A S D anda para onde a camera olha, Espaco sobe, Ctrl desce, Shift mais rapido.
-- Com o voo ligado o Leon fica parado no ar; desca perto do chao e aperte F3 para soltar.
local jogador_eu = coop_eu or function() local cm = sdk.get_managed_singleton("chainsaw.CharacterManager"); return cm and cm:call("getPlayerContextRef") or nil end -- v120: coop_0_pecas.lua
local TECLA = 0x72 -- F3
local voo = { on = false, x = 0, y = 0, z = 0, t = os.clock() }
local antes, modo, lido_em = false, nil, -10
local aviso, aviso_ate = nil, 0

local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end local function k(v) return reframework:is_key_down(v) end
local function ctx()
    return jogador_eu()
end
local function sou_host()
    if os.clock() - lido_em > 1 then
        lido_em = os.clock()
        local ok, st = pcall(json.load_file, "coop/status.json")
        if ok and type(st) == "table" then modo = st.modo end
    end
    return modo == "hospedar"
end

local guardar_firme = nil
function coop_voo_ligado() return voo.on end -- v81: com o voo ligado o coop_limbo.lua nao mexe
-- ===== v114: a camera do voo =====
-- A do jogo tem limites proprios para cada acao do personagem (no ar, ela so olha para baixo). Voando, a imagem usa uma camera deste script:
-- mira com o mesmo mouse ou analogico, na mesma velocidade, sem esses limites. Desligou o F3, ninguem mais mexe na do jogo.
local PI = math.pi
local olho = { yaw = 0, pitch = 0, dono = false }
local k_de = { mouse = nil, pad = nil }     -- quanto a camera do jogo gira por unidade do comando: { yaw, pitch }
local soma = { mouse = { 0, 0, 0, 0, 0 }, pad = { 0, 0, 0, 0, 0 } }
pcall(function() local t = json.load_file("coop/voo.json"); if type(t) == "table" then for _, q in ipairs({ "mouse", "pad" }) do local v = t[q]
    if type(v) == "table" and type(v[1]) == "number" and type(v[2]) == "number" then k_de[q] = { v[1], v[2] } end end end end)
local function volta(a) return (a + PI) % (2 * PI) - PI end
local vlog, vlog_t = {}, -10
local function controle() -- a camera que esta valendo no jogo, e o tipo dela
    local cs = sdk.get_managed_singleton("chainsaw.CameraSystem")
    local mc = cs and cs:call("get_MainCameraController")
    if not mc then return nil end
    return mc:call("get_BusyCameraController"), mc:call("get_BusyCameraType"), mc
end
-- ajustes, maleta, mercador, cutscene, mapa e tela de morte usam a camera deles
local DELE = { [6] = true, [7] = true, [8] = true, [9] = true, [10] = true, [11] = true, [12] = true, [13] = true, [14] = true, [15] = true }
local function comando(cc) -- o que o mouse ou o analogico pediram neste quadro
    local v = cc and cc:call("getControlVec(System.Boolean, System.Boolean)", true, false)
    if not v then return nil end
    local mouse = true
    pcall(function() mouse = sdk.find_type_definition("share.hid.DeviceSystem"):get_method("get_IsInputMouseCameraNoCheck"):call(sdk.get_managed_singleton("share.hid.DeviceSystem")) ~= false end)
    return v.x, v.y, mouse and "mouse" or "pad"
end
local function camera_go() return sdk.get_primary_camera():call("get_GameObject") end
local function mira(go) -- para onde a camera olha agora
    local m = go:call("get_Transform"):call("get_WorldMatrix")
    local x, y, z = -m[2].x, -m[2].y, -m[2].z
    return math.atan(x, z), math.asin(math.max(-1, math.min(1, y)))
end
local ant_y, ant_p, ap_t = nil, nil, -10
local function aprender(dt) -- sem voo: mede a camera do jogo, ate ter amostra bastante
    if k_de.mouse and k_de.pad or coop_menu_aberto or os.clock() < ap_t then ant_y = nil; return end
    local cc, tipo = controle()
    if tipo ~= 0 then ant_y = nil; return end
    local x, y, q = comando(cc)
    if not x or k_de[q] then ant_y, ap_t = nil, os.clock() + 2; return end -- ja medido: so confere de vez em quando se trocou de comando
    local yaw, pitch = mira(camera_go())
    if ant_y then
        local S, u = soma[q], q == "mouse" and 1 or dt
        local dy, dp = volta(yaw - ant_y), pitch - ant_p
        if math.abs(dy) < 0.5 and math.abs(dp) < 0.5 then
            if math.abs(x) > 0.01 then S[1], S[2] = S[1] + dy * (x > 0 and 1 or -1), S[2] + math.abs(x) * u end
            if math.abs(y) > 0.01 and math.abs(pitch) < 0.4 then S[3], S[4] = S[3] + dp * (y > 0 and 1 or -1), S[4] + math.abs(y) * u end
            S[5] = S[5] + 1
        end
        if S[5] >= 240 and S[2] > 0 and S[4] > 0 and math.abs(S[1]) > 1.5 and math.abs(S[3]) > 0.3 then
            k_de[q] = { S[1] / S[2], S[3] / S[4] }
            pcall(json.dump_file, "coop/voo.json", k_de)
        end
    end
    ant_y, ant_p = yaw, pitch
end
local function padrao(cc, q) -- ainda sem medida: a velocidade que o jogo diz ter
    local g = 90
    pcall(function() g = cc:call("get_TwirlMaxSpeedYaw") * cc:call("get_TwirlSpeedRate") end)
    if not (g > 5 and g < 2000) then g = 90 end
    local k = -g * PI / 180 * (q == "mouse" and 1 / 60 or 1)
    return { k, -k }
end
local function olhar(dt)
    local cc, tipo, mc = controle()
    olho.dono = not DELE[tipo or 0]
    if not olho.dono or coop_menu_aberto then return end
    local ok, x, y, q = pcall(comando, cc)
    if ok and x then
        local kk = k_de[q] or padrao(cc, q)
        local u = q == "mouse" and 1 or dt
        olho.yaw = volta(olho.yaw + math.max(-0.6, math.min(0.6, x * kk[1] * u)))
        olho.pitch = olho.pitch + math.max(-0.6, math.min(0.6, y * kk[2] * u))
        olho.x, olho.y, olho.q = x, y, q
    else -- sem o comando do jogo: as setas
        local a = 1.8 * dt
        if k(0x25) then olho.yaw = volta(olho.yaw + a) end
        if k(0x27) then olho.yaw = volta(olho.yaw - a) end
        if k(0x26) then olho.pitch = olho.pitch + a end
        if k(0x28) then olho.pitch = olho.pitch - a end
        olho.q = "setas"
    end
    olho.pitch = math.max(-1.45, math.min(1.45, olho.pitch))
    if os.clock() - vlog_t > 1 then
        vlog_t = os.clock()
        local L = { t = os.date("%H:%M:%S"), tipo = tipo, entrada = olho.q, x = olho.x, y = olho.y, yaw = olho.yaw, pitch = olho.pitch, k = k_de[olho.q or ""] , escritas = olho.n, erro = olho.erro }
        pcall(function() local yy, pp = mira(camera_go()); L.tela_yaw, L.tela_pitch = yy, pp end)
        pcall(function() L.jogo_pitch = cc:get_field("_Pitch"); L.forcada = cc:call("get_IsForceTwirler"); L.estado = cc:call("get_CurrentStateParam"):call("get_State") end)
        pcall(function() local c = ctx(); L.chao = c:call("get_IsGround") end)
        vlog[#vlog + 1] = L
        if #vlog > 120 then table.remove(vlog, 1) end
        if coop_log_gravar then coop_log_gravar("coop/voo_log.json", vlog) end
    end
end
local function por_camera()
    if not voo.on or not olho.dono then return end
    local ok, e = pcall(function()
        local go = camera_go()
        local tr = go:call("get_Transform")
        local a, b = math.atan(-math.sin(olho.yaw), -math.cos(olho.yaw)) / 2, olho.pitch / 2
        local r = Quaternion.new(math.cos(a) * math.cos(b), math.cos(a) * math.sin(b), math.sin(a) * math.cos(b), -math.sin(a) * math.sin(b))
        local cp = math.cos(olho.pitch)
        local p = Vector3f.new(voo.x - math.sin(olho.yaw) * cp * 2.8, voo.y + 1.6 - math.sin(olho.pitch) * 2.8, voo.z - math.cos(olho.yaw) * cp * 2.8)
        tr:call("set_Position", p); tr:call("set_Rotation", r)
        local js = tr:call("get_Joints")
        local j = js and js:get_size() > 0 and js:get_element(0)
        if j then j:call("set_Position", p); j:call("set_Rotation", r) end
        olho.n = (olho.n or 0) + 1
    end)
    if not ok then olho.erro = tostring(e):sub(1, 160) end
end
for _, n in ipairs({ "LockScene", "BeginRendering" }) do pcall(function() re.on_pre_application_entry(n, por_camera) end) end
pcall(function() re.on_application_entry("LateUpdateBehavior", por_camera) end)

local function passo()
    local agora = k(TECLA)
    if agora and not antes then
        if voo.on then
            voo.on = false
        elseif not sou_host() then
            aviso, aviso_ate = TR("Voo (F3) so funciona em quem esta hospedando", "Fly mode (F3) only works for the host"), os.clock() + 3
        else
            local c = ctx()
            local p = c and c:call("get_Position")
            if p then
                voo.x, voo.y, voo.z, voo.on = p.x, p.y, p.z, true
                olho.n, olho.erro, olho.dono = 0, nil, false
                if not pcall(function() olho.yaw, olho.pitch = mira(camera_go()) end) then olho.yaw, olho.pitch = 0, 0 end
                olho.pitch = math.max(-0.5, math.min(0.3, olho.pitch)) -- caindo, a do jogo ja estava virada para baixo
                if guardar_firme then guardar_firme(c) end
                -- caindo: comeca do ultimo ponto valido que o jogo guardou, um pouco acima
                if not c:call("get_IsGround") then
                    local ok, v = pcall(function() return c:get_field("<LastValidPosition>k__BackingField") end)
                    if ok and v and p.y < v.y - 3 then voo.x, voo.y, voo.z = v.x, v.y + 2, v.z end
                end
            end
        end
    end
    antes = agora
    local dt = math.min(os.clock() - voo.t, 0.1); voo.t = os.clock()
    if not voo.on then
        if sou_host() then pcall(aprender, dt) end
        return
    end
    pcall(olhar, dt)
    if coop_menu_aberto or os.clock() < (coop_chat_ate or 0) then return end -- mexendo no F10 ou escrevendo no chat: as teclas sao deles
    local fx, fz = math.sin(olho.yaw), math.cos(olho.yaw)
    local rx, rz = -fz, fx
    local v = (k(0x10) and 20 or 7) * dt
    if k(0x57) then voo.x, voo.z = voo.x + fx * v, voo.z + fz * v end
    if k(0x53) then voo.x, voo.z = voo.x - fx * v, voo.z - fz * v end
    if k(0x44) then voo.x, voo.z = voo.x + rx * v, voo.z + rz * v end
    if k(0x41) then voo.x, voo.z = voo.x - rx * v, voo.z - rz * v end
    if k(0x20) then voo.y = voo.y + v end
    if k(0x11) then voo.y = voo.y - v end
end

local function segurar()
    if not voo.on then return end
    local c = ctx()
    local corpo = c and c:call("get_BodyGameObject")
    if not corpo then return end
    corpo:call("get_Transform"):call("set_Position", Vector3f.new(voo.x, voo.y, voo.z))
    pcall(function()
        local cc = corpo:call("getComponent(System.Type)", sdk.typeof("via.physics.CharacterController"))
        if cc then cc:call("warp") end
    end)
end

-- v112: camera presa para baixo durante o voo. O jogo olha todo quadro se ha chao debaixo do Leon (PlayerBodyUpdater.updateStateTagStatus)
-- e passa isso para as acoes dele (PlayerHeadUpdater.updateVariablesHub). Parado no ar ele entrava na queda, com a animacao de cair e a
-- camera propria dela, que olha para baixo e nao obedece. Enquanto voa, o jogo ve o Leon no chao: fica em pe, com a camera normal.
local valido = nil -- ultimo ponto firme antes do voo: o jogo volta para ele se o Leon cair no vazio, entao o ar nao pode entrar no lugar
local function firme()
    if not voo.on then return end
    pcall(function()
        local c = ctx()
        c:call("set_IsGround", true)
        if valido then c:call("set_LastValidPosition", valido) end
    end)
end
function guardar_firme(c)
    valido = nil
    pcall(function() valido = c:get_field("<LastValidPosition>k__BackingField") end)
end
pcall(function()
    sdk.hook(sdk.find_type_definition("chainsaw.PlayerBodyUpdater"):get_method("updateStateTagStatus"), function() end, function(r) firme(); return r end)
end)
pcall(function()
    sdk.hook(sdk.find_type_definition("chainsaw.PlayerHeadUpdater"):get_method("updateVariablesHub"), firme, function(r) return r end)
end)

-- save carregado ou jogo novo: solta o voo (senao o Leon era levado para o ponto do voo da partida anterior)
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() if not coop_reset_manual then voo.on = false end end
re.on_frame(function()
    -- o corpo sumiu (carregando): solta ja, porque a limpeza de cima vem uns 2 s depois
    local ok, c = pcall(ctx)
    if voo.on and not (ok and c) then voo.on = false end
    pcall(passo)
    pcall(segurar)
    if voo.on then
        draw.text(TR("VOO LIGADO (F3 solta)   O mouse vira a câmera, W A S D anda, Espaço sobe, Ctrl desce, Shift rápido", "FLY MODE ON (F3 to drop)   Mouse looks around, W A S D move, Space up, Ctrl down, Shift faster"), 20, 400, 0xFF00FFFF)
    elseif aviso and os.clock() < aviso_ate then
        draw.text(aviso, 20, 400, 0xFF66CCEE)
    end
end)
re.on_pre_application_entry("LateUpdateBehavior", function() pcall(segurar) end)
