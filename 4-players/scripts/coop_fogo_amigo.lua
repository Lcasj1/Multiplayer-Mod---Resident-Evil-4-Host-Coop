-- RE4 Coop: fogo amigo (o tiro de um machuca o outro). Desligado de fabrica. So quem hospeda liga, e vale para os 4.
-- Campos do pacote: ffo = { ligado, forca } (so o host manda) e ff = { { n, fracao, tipo, dx, dz, altura, quem levou }, ... } (acertos).
-- Quem atira confere no PROPRIO jogo se a bala passaria pelo boneco de algum jogador (o primeiro no caminho) (sem parede nem inimigo no meio) e manda
-- "acertei, tanto por cento". O jogo de quem levou tira a vida do Leon dele. Cada acerto tem um numero e vai no pacote
-- por 2 s; quem recebe ignora os repetidos, entao pacote perdido nao some com o tiro e nenhum tiro conta duas vezes.
-- v87: a bala que acerta o parceiro PARA nele (antes ela atravessava o boneco e pegava o inimigo de tras). O boneco nao tem
-- corpo de colisao, entao o jogo recebe o disparo com a saida la no alto: municao, som e clarao iguais, e a bala nao pega em
-- mais nada. No ponto do acerto sai o sangue que o proprio jogo usa no Leon, o boneco da um tranco e aparece um X na mira.
-- Quem levou ve o mesmo sangue no proprio Leon e geme (o gemido vai para o parceiro com os outros sons).
-- Granadas ficam como sempre foram: o jogo do parceiro ja joga uma granada de verdade no mesmo lugar, e ela ja machuca.
local jogador_eu = coop_eu or function() local cm = sdk.get_managed_singleton("chainsaw.CharacterManager"); return cm and cm:call("getPlayerContextRef") or nil end -- v120: coop_0_pecas.lua
local ARQ = "coop/fogo_amigo.json"
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local cfg = { ligado = false, forca = 2 }
pcall(function()
    local c = json.load_file(ARQ)
    if c then cfg.ligado = c.ligado == true; if c.forca == 1 or c.forca == 2 or c.forca == 3 then cfg.forca = c.forca end end
end)
local function salvar() pcall(json.dump_file, ARQ, cfg) end
local FORCA = { 0.5, 1, 2 }
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 100 then table.remove(linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/fogo_amigo_log.json", linhas) end
end

local function sessao() return coop_sessao and coop_sessao() or "parado" end
-- vale agora? volta ligado, forca. O convidado so obedece ao host; sem sinal do host, desligado.
local function valendo()
    local m = sessao()
    if m == "hospedar" then return cfg.ligado and #coop_outros(3) > 0, FORCA[cfg.forca] end
    local r = m == "entrar" and coop_do_host(3)
    if r and type(r.ffo) == "table" then return r.ffo[1] == 1, FORCA[r.ffo[2]] or 1 end
    return false, 1
end

local seq, saida = os.time() * 10, {}
coop_extras = coop_extras or {}
coop_extras.ffo = function() if sessao() == "hospedar" then return { cfg.ligado and 1 or 0, cfg.forca } end end
coop_extras.ff = function()
    local agora, l, nova = os.clock(), {}, {}
    for _, e in ipairs(saida) do if agora - e.t < 2 then nova[#nova + 1] = e; l[#l + 1] = { e.n, e.f, e.k, e.dx, e.dz, e.h, e.a } end end
    saida = nova
    if #l > 0 then return l end
end

local function cena() return sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()") end
local function contexto()
    return jogador_eu()
end
local function meu_corpo() local c = contexto(); return c and c:call("get_BodyGameObject") end

-- ===== contas (nada do jogo) =====
local function v3(x, y, z) return { x = x, y = y, z = z } end
local function sub(a, b) return v3(a.x - b.x, a.y - b.y, a.z - b.z) end
local function ponto(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
local function tam(a) return math.sqrt(ponto(a, a)) end
local function frente(q) -- eixo Z girado pela rotacao
    return v3(2 * (q.x * q.z + q.w * q.y), 2 * (q.y * q.z - q.w * q.x), 1 - 2 * (q.x * q.x + q.y * q.y))
end
-- a que distancia o raio (o + d*t) passa do segmento a-b; volta distancia, t, e a parte do segmento (0 = pe, 1 = cabeca)
local function raio_segmento(o, d, a, b)
    local u, w = sub(b, a), sub(a, o)
    local uu, ud, wu, wd = ponto(u, u), ponto(u, d), ponto(w, u), ponto(w, d)
    local den = uu - ud * ud
    local s = den > 1e-6 and (ud * wd - wu) / den or 0
    s = math.max(0, math.min(1, s))
    local t = wd + s * ud
    if t < 0 then t = 0 end
    local p = v3(o.x + d.x * t - a.x - u.x * s, o.y + d.y * t - a.y - u.y * s, o.z + d.z * t - a.z - u.z * s)
    return tam(p), t, s
end
-- quanto da vida cheia cada arma tira na forca normal
local function dano_da_arma(w, tipo)
    if tipo == "chainsaw.RocketLauncherShellGenerator" or (w >= 4900 and w < 5000) then return "foguete", 1.0, 200 end
    if tipo == "chainsaw.ArrowShellGenerator" then return "flecha", 0.12, 60 end
    if tipo == "chainsaw.ShotgunShellGenerator" then return "escopeta", 0.45, 16 end
    local g = w % 1000 // 100
    if g == 2 then return "metralhadora", 0.04, 60 end
    if g == 4 then return "rifle", 0.25, 300 end
    if g == 5 then return "magnum", 0.40, 100 end
    return "pistola", 0.08, 60
end
local RAIO = 0.30
-- fracao da vida que este tiro tira do parceiro (0 = errou). alvo = { pe =, cabeca = }
local function acerto(classe, base, alcance, o, d, alvo)
    local dist, t, s = raio_segmento(o, d, alvo.pe, alvo.cabeca)
    if t < 0.15 or t > alcance then return 0, t end
    if classe == "escopeta" then
        local cone = RAIO + t * 0.05 -- os chumbos abrem uns 3 graus
        if dist > cone then return 0, t end
        local pega = math.min(1, (RAIO / cone) ^ 1.5) * (1 - 0.5 * dist / cone)
        return base * pega, t
    end
    if dist > RAIO then return 0, t end
    local cabeca = tam(sub(v3(o.x + d.x * t, o.y + d.y * t, o.z + d.z * t), alvo.cabeca)) < 0.20
    if cabeca and classe ~= "foguete" and classe ~= "flecha" then base = base * 2 end
    return math.min(1, base), t
end

-- ===== o que tem no caminho =====
local raio_q, raio_r, raio_m
local function parede(o, d, ate) -- distancia ate a primeira parede, ou nil
    local ok, r = pcall(function()
        if not raio_m then
            raio_q = sdk.create_instance("via.physics.CastRayQuery", true):add_ref()
            raio_r = sdk.create_instance("via.physics.CastRayResult", true):add_ref()
            raio_m = sdk.find_type_definition("via.physics.System"):get_method("castRay(via.physics.CastRayQuery, via.physics.CastRayResult)")
        end
        local cc = meu_corpo():call("getComponent(System.Type)", sdk.typeof("via.physics.CharacterController"))
        raio_q:call("clearOptions"); raio_q:call("enableAllHits"); raio_q:call("enableNearSort")
        raio_q:call("setRay(via.vec3, via.vec3)", Vector3f.new(o.x, o.y, o.z), Vector3f.new(o.x + d.x * ate, o.y + d.y * ate, o.z + d.z * ate))
        raio_q:call("set_FilterInfo", cc:call("get_FilterInfo"))
        raio_r:call("clear")
        raio_m:call(nil, raio_q, raio_r)
        if raio_r:call("get_NumContactPoints") == 0 then return nil end
        local p = raio_r:call("getContactPoint", 0):get_field("Position")
        return tam(sub(v3(p.x, p.y, p.z), o))
    end)
    return ok and r or nil
end
local function inimigo_no_meio(o, d, ate)
    local ok, r = pcall(function()
        local l = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("get_EnemyContextList")
        for i = 0, l:call("get_Count") - 1 do
            local c = l:call("get_Item", i)
            local go = c:call("get_BodyGameObject")
            local vivo = go and c:call("get_HitPoint"):call("get_IsLive")
            if vivo then
                local p = go:call("get_Transform"):call("get_Position")
                local dist, t = raio_segmento(o, d, v3(p.x, p.y + 0.2, p.z), v3(p.x, p.y + 1.7, p.z))
                if dist < 0.3 and t > 0.1 and t < ate then return true end
            end
        end
        return false
    end)
    return ok and r
end

-- ===== os bonecos dos outros =====
local bonecos = {} -- numero do jogador -> { go, tr, cabeca, juntas, em, baque }
local function corpo_de(k) return coop_bonecos and coop_bonecos[k] and coop_bonecos[k].go() or nil end
local function boneco_de(k)
    local b, go = bonecos[k], corpo_de(k)
    if not go then bonecos[k] = nil; return nil end -- v107: nunca fica com um corpo que o jogo ja apagou
    if b and b.go == go and os.clock() - b.em < 1 then return b.tr and b end
    local novo = { go = go, em = os.clock(), baque = b and b.baque }
    pcall(function()
        novo.tr = go:call("get_Transform"):add_ref()
        local j = novo.tr:call("getJointByName", "Head")
        novo.cabeca = j and j:add_ref() or nil
    end)
    bonecos[k] = novo
    return novo.tr and novo
end
local function alvo_de(J)
    local r = J.r
    if not (r and r.x) then return nil end
    local boneco = boneco_de(J.k)
    local pe, cab = v3(r.x, r.y, r.z), nil
    if boneco then
        pcall(function()
            local p = boneco.tr:call("get_Position")
            if tam(sub(v3(p.x, p.y, p.z), pe)) < 4 then pe = v3(p.x, p.y, p.z) end -- o boneco na tela e o que o jogador ve
            if boneco.cabeca then local h = boneco.cabeca:call("get_Position"); cab = v3(h.x, h.y + 0.08, h.z) end
        end)
    end
    if not cab or cab.y - pe.y < 0.5 or cab.y - pe.y > 2.3 or math.abs(cab.x - pe.x) + math.abs(cab.z - pe.z) > 1.5 then cab = v3(pe.x, pe.y + 1.66, pe.z) end
    return { k = J.k, pe = v3(pe.x, pe.y + 0.15, pe.z), cabeca = cab }
end
local function alvos()
    local l = {}
    for _, J in ipairs(coop_outros(1.5)) do l[#l + 1] = alvo_de(J) end
    return l
end

-- ===== o que se ve no acerto =====
local ef = nil -- { leve =, forte = } elementos de sangue de tiro que o corpo do Leon ja tem carregados
local function sangues(corpo)
    local eu = corpo:get_address()
    if ef and ef.corpo == eu then return ef end
    ef = { corpo = eu }
    pcall(function()
        local c = corpo:call("getComponent(System.Type)", sdk.typeof("chainsaw.EPVExpertDamageEffect"))
        for i = 0, c:call("getDataNum") - 1 do
            local l = c:call("getData", i):get_field("Elements")
            for k = 0, l:call("get_Count") - 1 do
                pcall(function()
                    local e = l:call("get_Item", k)
                    local a = e:get_field("_AttackType")
                    if a ~= 1 and a ~= 24 then return end -- so os de tiro (Shot e RapidFire)
                    local p = tostring(e:call("getResources", 0):call("get_ResourcePath"))
                    if p:find("blood_machinegun") then ef.leve = ef.leve or e:add_ref()
                    elseif p:find("blood_magnum") then ef.forte = ef.forte or e:add_ref()
                    elseif p:find("blood") then ef.outro = ef.outro or e:add_ref() end
                end)
            end
        end
    end)
    ef.leve = ef.leve or ef.outro or ef.forte
    ef.forte = ef.forte or ef.leve
    if not ef.leve then L("sem o sangue de tiro no corpo do Leon") end
    return ef
end
local m_efeito, vazio, erros_ef = nil, nil, 0
local function sangrar(p, d, forte) -- p = ponto, d = para onde a bala ia; o sangue sai para tras, contra a bala
    if erros_ef >= 3 then return false end
    local ok, e = pcall(function()
        local corpo = meu_corpo()
        local s = sangues(corpo)
        local el = forte and s.forte or s.leve
        if not el then return false end
        if not m_efeito then
            m_efeito = sdk.find_type_definition("via.effect.script.EffectManager"):get_method("createEffectAutoDestroy(via.GameObject, via.effect.ProviderData, via.vec3, via.Quaternion, via.GameObject, System.String, via.effect.ExternParameter[])")
            vazio = sdk.create_managed_array("via.effect.ExternParameter", 0):add_ref()
        end
        -- rotacao que leva o eixo Z para -d
        local x, y, z = -d.x, -d.y, -d.z
        local yaw, pitch = math.atan(x, z), -math.asin(math.max(-1, math.min(1, y)))
        local cy, sy, cp, sp = math.cos(yaw / 2), math.sin(yaw / 2), math.cos(pitch / 2), math.sin(pitch / 2)
        local q = Quaternion.new(cy * cp, cy * sp, sy * cp, -sy * sp)
        return m_efeito:call(sdk.get_managed_singleton("via.effect.script.EffectManager"), corpo, el, Vector3f.new(p.x, p.y, p.z), q, nil, nil, vazio) ~= nil
    end)
    if not ok then erros_ef = erros_ef + 1; L("sangue: " .. tostring(e):sub(1, 160)); return false end
    return e
end
-- tranco do boneco: o tronco vai na direcao da bala e volta. O coop_clone_jN escreve a pose inteira antes disto em cada uma
-- das duas fases, entao nada fica acumulado na pose. Um tiro em cima do outro soma, ate um limite.
-- baque = { t, dx, dz, f }, um por boneco
local PARTES = { { "Spine_1", 0.55 }, { "Spine_2", 0.45 }, { "Head", -0.5 } }
local function dar_baque(k, d, f)
    local b = boneco_de(k)
    if not b then return end
    local baque = b.baque
    local h = math.sqrt(d.x * d.x + d.z * d.z)
    if h < 0.05 then return end
    local agora, resto = os.clock(), 0
    if baque and agora - baque.t < 0.4 then resto = baque.f * 0.4 end
    b.baque = { t = agora, dx = d.x / h, dz = d.z / h, f = math.min(0.55, resto + f) }
end
local function quanto(dt, f) -- sobe em 0,04 s e volta em 0,36 s
    if dt < 0 or dt >= 0.4 then return 0 end
    if dt < 0.04 then return f * dt / 0.04 end
    local r = 1 - (dt - 0.04) / 0.36
    return f * r * r
end
local function qmul(a, b)
    return { w = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z, x = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
        y = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x, z = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w }
end
-- gira a junta (rotacao local l, no mundo m) de um angulo em volta de um eixo do MUNDO; volta a rotacao local nova
local function girar(l, m, ex, ey, ez, ang)
    local s, c = math.sin(ang / 2), math.cos(ang / 2)
    local inv = { w = m.w, x = -m.x, y = -m.y, z = -m.z }
    return qmul(l, qmul(qmul(inv, { w = c, x = ex * s, y = ey * s, z = ez * s }), m))
end
local function aplicar_baque(boneco, k)
    local baque = boneco.baque
    if not baque then return end
    local a = quanto(os.clock() - baque.t, baque.f)
    if a == 0 and os.clock() - baque.t > 0.05 then boneco.baque = nil; return end
    if not boneco.tr or corpo_de(k) ~= boneco.go then return end
    pcall(function()
        if not boneco.juntas then
            boneco.juntas = {}
            for _, x in ipairs(PARTES) do
                local j = boneco.tr:call("getJointByName", x[1])
                if j then boneco.juntas[#boneco.juntas + 1] = { j:add_ref(), x[2] } end
            end
        end
        local lidas = {}
        for i, j in ipairs(boneco.juntas) do lidas[i] = { j[1]:call("get_LocalRotation"), j[1]:call("get_Rotation") } end
        for i, j in ipairs(boneco.juntas) do
            local l, m = lidas[i][1], lidas[i][2]
            local n = girar(l, m, baque.dz, 0, -baque.dx, a * j[2]) -- eixo = cima x direcao da bala
            l.x, l.y, l.z, l.w = n.x, n.y, n.z, n.w
            j[1]:call("set_LocalRotation", l)
        end
    end)
end
function coop_boneco_mexido(k) local b = bonecos[k]; return b ~= nil and b.baque ~= nil end -- v118 desempenho: enquanto o tranco dura, a pose entra inteira nas duas vezes
local function aplicar_baques() for k, b in pairs(bonecos) do aplicar_baque(b, k) end end
re.on_pre_application_entry("LateUpdateBehavior", aplicar_baques)
re.on_pre_application_entry("PrepareRendering", aplicar_baques)
local X_ate, X_forte = 0, false
local function impacto(k, p, d, forte, tranco)
    sangrar(p, d, forte)
    dar_baque(k, d, tranco)
    X_ate, X_forte = os.clock() + 0.22, forte
end

-- ===== quem atira =====
local carregou_em = os.clock()
local armas, armas_em = {}, -10 -- endereco (gerador de tiro ou faca) -> { w, tipo }
local function achar_armas()
    if os.clock() - armas_em < 1 then return false end
    armas_em, armas = os.clock(), {}
    local corpo = meu_corpo()
    if not corpo then return false end
    local eu = corpo:get_address()
    for _, tn in ipairs({ "chainsaw.Gun", "chainsaw.Melee" }) do
        local l = cena():call("findComponents(System.Type)", sdk.typeof(tn))
        for _, g in ipairs(l and l:get_elements() or {}) do
            pcall(function()
                local dono = g:get_field("<OwnerGameObject>k__BackingField")
                if not dono or dono:get_address() ~= eu then return end
                local w = g:get_field("<WeaponID>k__BackingField")
                if tn == "chainsaw.Melee" then armas[g:get_address()] = { w = w, tipo = "faca" }; return end
                local ger = g:get_field("<ShellGenerator>k__BackingField")
                if ger then armas[ger:get_address()] = { w = w, tipo = ger:get_type_definition():get_full_name() } end
            end)
        end
    end
end
local function arma_minha(a) -- nil = arma de outro (inimigo, Luis...)
    -- logo depois de carregar um save a sua arma ainda aparece sem dono: no comeco, a que "nao e sua" e conferida de novo
    if os.clock() - armas_em > (not armas[a] and os.clock() - carregou_em < 20 and 1.5 or 20) or armas[a] == nil then
        if achar_armas() ~= false and armas[a] == nil then armas[a] = false end
    end
    return armas[a] or nil
end
local marca, marca_ate = nil, 0
local function mandar(a, f, k, forca, d, h) -- a = numero de quem levou
    f = math.floor(math.min(1, f * forca) * 1000 + 0.5) / 1000
    if f <= 0 then return end
    seq = seq + 1
    local function dois(v) return math.floor(v * 100 + 0.5) / 100 end
    saida[#saida + 1] = { a = a, n = seq, f = f, k = k, t = os.clock(), dx = d and dois(d.x) or 0, dz = d and dois(d.z) or 0, h = dois(h or 1.3) }
    while #saida > 30 do table.remove(saida, 1) end
    marca, marca_ate = TR("Você acertou ", "You hit ") .. coop_nome_de(a), os.clock() + 1.2
    L(string.format("acertei o P%d: %s %.1f%%", a, k, f * 100))
end
local perto_em = -100
local function passou(deste, d, o, alvo) -- registro: tiro que passou perto, para entender um "nao marcou"
    if os.clock() - perto_em < 2 then return end
    local dist, t = raio_segmento(o, d, alvo.pe, alvo.cabeca)
    if t > 0.15 and dist < 1.2 then perto_em = os.clock(); L(string.format("%s: passou a %.2f m de um jogador, a %.1f m daqui", deste, dist, t)) end
end
local ultimo_tiro = {}
-- a bala pega neste jogador? confere o caminho, manda o acerto e mostra o impacto. Volta true quando ela para nele
local function acertar(alvo, f, t, o, d, classe, base, forca, deste)
    local ate = parede(o, d, t)
    if ate and ate < t - 0.6 then L(deste .. ": parede no caminho a " .. string.format("%.1f de %.1f m", ate, t)); return false end
    if inimigo_no_meio(o, d, t - 0.4) then return false end
    -- o ponto onde a bala entra: na frente do corpo, puxado para o meio dele (a escopeta pode acertar de lado)
    local dist, _, s = raio_segmento(o, d, alvo.pe, alvo.cabeca)
    local eixo = v3(alvo.pe.x + (alvo.cabeca.x - alvo.pe.x) * s, alvo.pe.y + (alvo.cabeca.y - alvo.pe.y) * s, alvo.pe.z + (alvo.cabeca.z - alvo.pe.z) * s)
    local b = v3(o.x + d.x * t, o.y + d.y * t, o.z + d.z * t)
    local k = dist > 0.12 and 0.12 / dist or 1
    local ponto_b = v3(eixo.x + (b.x - eixo.x) * k - d.x * 0.12, eixo.y + (b.y - eixo.y) * k - d.y * 0.12, eixo.z + (b.z - eixo.z) * k - d.z * 0.12)
    local forte = classe == "magnum" or classe == "rifle" or classe == "flecha" or (classe == "escopeta" and f > 0.2) or f >= base * 1.9
    mandar(alvo.k, f, classe, forca, d, ponto_b.y - (alvo.pe.y - 0.15))
    impacto(alvo.k, ponto_b, d, forte, classe == "metralhadora" and 0.13 or forte and 0.42 or 0.26)
    -- escopeta so para inteira quando o miolo pega nele; de raspao os outros chumbos seguem
    return classe ~= "escopeta" or dist <= RAIO + 0.1
end
-- volta true quando a bala parou em alguem
local function tiro(a, p, q, deste)
    local lig, forca = valendo()
    if not lig then return end
    local arma = arma_minha(a)
    if not arma or arma.tipo == "faca" or arma.tipo:find("Grenade") then return end
    local agora = os.clock()
    local u = ultimo_tiro[a]
    if u and agora - u.t < 0.04 then return u.parou end -- o mesmo tiro passando por duas funcoes
    u = { t = agora, parou = false }
    ultimo_tiro[a] = u
    local todos = alvos()
    if #todos == 0 then return end
    local o, d = v3(p.x, p.y, p.z), frente(q)
    -- a frente do cano pode ser +Z ou -Z: vale a que aponta para longe da camera
    local cam = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_MainView()"):call("get_PrimaryCamera"):call("get_GameObject"):call("get_Transform")
    local z = cam:call("get_AxisZ")
    if d.x * z.x + d.y * z.y + d.z * z.z > 0 then d = v3(-d.x, -d.y, -d.z) end
    local classe, base, alcance = dano_da_arma(arma.w, arma.tipo)
    if classe == "foguete" then
        local ate = parede(o, d, alcance)
        -- a explosao machuca todos os que estiverem perto do ponto onde o foguete para (parede, ou o primeiro que ele acerta)
        local para, direto = ate, nil
        for _, alvo in ipairs(todos) do
            local f, t = acerto(classe, base, alcance, o, d, alvo)
            if f > 0 and not (ate and ate < t - 0.5) and (not direto or t < para) then para, direto = t, alvo end
        end
        if not para then return end
        local b = v3(o.x + d.x * para, o.y + d.y * para, o.z + d.z * para)
        for _, alvo in ipairs(todos) do
            local perto = tam(sub(b, v3(alvo.pe.x, alvo.pe.y + 0.8, alvo.pe.z)))
            local f = alvo == direto and 1 or perto < 5 and 1 - perto * 0.15 or 0
            if f > 0 then mandar(alvo.k, f, classe, forca, d); dar_baque(alvo.k, d, 0.5); X_ate, X_forte = os.clock() + 0.22, true end
        end
        return
    end
    -- quem esta mais perto primeiro: a bala para nele, e quem esta atras nao leva. Chumbo de escopeta que pegou de raspao segue
    local lista = {}
    for _, alvo in ipairs(todos) do
        local f, t = acerto(classe, base, alcance, o, d, alvo)
        if f > 0 then lista[#lista + 1] = { alvo = alvo, f = f, t = t } else passou(deste, d, o, alvo) end
    end
    table.sort(lista, function(x, y) return x.t < y.t end)
    for _, x in ipairs(lista) do
        if acertar(x.alvo, x.f, x.t, o, d, classe, base, forca, deste) then u.parou = true; break end
    end
    return u.parou
end
local longe = nil -- posicao de saida da bala que ja parou: 2 km acima, onde nao ha nada para acertar
local function sumir_com_a_bala(args, p)
    longe = longe or ValueType.new(sdk.find_type_definition("via.vec3"))
    longe:write_float(0, p.x); longe:write_float(4, p.y + 2000); longe:write_float(8, p.z)
    args[3] = sdk.to_ptr(longe:get_address())
end
local ganchos = {}
local function gancho(tipo, metodo, f)
    local ok, e = pcall(function() sdk.hook(sdk.find_type_definition(tipo):get_method(metodo), f, function(r) return r end) end)
    ganchos[#ganchos + 1] = tipo:match("[^.]+$") .. " " .. (ok and "ok" or tostring(e))
end
local AT, AT4 = "requestFire(via.vec3, via.Quaternion)", "requestGenerate(via.vec3, via.Quaternion, chainsaw.ShellGeneratorBase.GenerateInfoBase, chainsaw.IShellGeneratorOwner)"
for _, x in ipairs({ { "BulletShellGenerator", AT }, { "BulletShellGenerator", AT4 }, { "ArrowShellGenerator", AT4 }, { "ShotgunShellGenerator", AT },
    { "ShotgunShellGenerator", "requestGenerate(via.vec3, via.Quaternion, chainsaw.IShellGeneratorOwner)" }, { "RocketLauncherShellGenerator", AT4 } }) do
    local nome = x[1] .. " " .. x[2]:match("^%w+")
    gancho("chainsaw." .. x[1], x[2], function(args)
        if not cfg.ligado and sessao() ~= "entrar" then return end
        local ok, e = pcall(function()
            local p = sdk.to_valuetype(args[3], "via.vec3")
            if tiro(sdk.to_int64(args[2]), p, sdk.to_valuetype(args[4], "via.Quaternion"), nome) then sumir_com_a_bala(args, p) end
        end)
        if not ok then L(nome .. ": " .. tostring(e):sub(1, 160)) end
    end)
end
-- faca: um golpe acerta uma vez, de perto e de frente
local ultima_faca = -10
gancho("chainsaw.Melee", "onAttackEnable", function(args)
    if not cfg.ligado and sessao() ~= "entrar" then return end
    pcall(function()
        local lig, forca = valendo()
        local a = sdk.to_int64(args[2])
        if not lig or os.clock() - ultima_faca < 0.35 then return end
        local arma = arma_minha(a)
        if not arma or arma.tipo ~= "faca" then return end
        local tr = meu_corpo():call("get_Transform")
        local p, z = tr:call("get_Position"), tr:call("get_AxisZ")
        local melhor = nil -- o mais perto que esta ao alcance e na frente
        for _, alvo in ipairs(alvos()) do
            local dx, dz = alvo.pe.x - p.x, alvo.pe.z - p.z
            local h = math.sqrt(dx * dx + dz * dz)
            if h <= 1.9 and math.abs(alvo.pe.y - 0.15 - p.y) <= 1.2 and (h <= 0.3 or (dx * z.x + dz * z.z) / h >= 0.4)
                and (not melhor or h < melhor.h) then melhor = { alvo = alvo, h = h, dx = dx, dz = dz } end
        end
        if not melhor then return end
        local alvo, h, dx, dz = melhor.alvo, melhor.h, melhor.dx, melhor.dz
        local o = v3(p.x, p.y + 1.2, p.z)
        local ate = h > 0.8 and parede(o, v3(dx / h, 0, dz / h), h) or nil
        if ate and ate < h - 0.6 then return end
        ultima_faca = os.clock()
        local d = h > 0.05 and v3(dx / h, 0, dz / h) or v3(z.x, 0, z.z)
        mandar(alvo.k, 0.08, "faca", forca, d, 1.25)
        impacto(alvo.k, v3(alvo.pe.x - d.x * 0.15, alvo.pe.y + 1.1, alvo.pe.z - d.z * 0.15), d, false, 0.2)
    end)
end)
L("ganchos: " .. table.concat(ganchos, ", "))

-- ===== quem leva =====
local protegido_ate = 0 -- alguns segundos depois de carregar um save
local function sem_dano(ctx, hp)
    if coop_caido and coop_caido() then return "caido" end
    if os.clock() < protegido_ate then return "acabou de carregar" end
    if coop_menu_aberto then return "menu aberto" end
    if coop_teleportando and coop_teleportando() then return "teleporte" end
    local ok, r = pcall(function()
        if sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true then return "cutscene" end
        if sdk.get_managed_singleton("share.PauseManager"):call("isPaused()") == true then return "pausa" end
        if coop_leon_pronto and not coop_leon_pronto(ctx) then return "corpo novo" end
        for _, m in ipairs({ "get_IsEventLocked", "get_IsDoorPass", "get_IsJacked", "get_IsInsideElevator" }) do
            if ctx:call(m) == true then return m end
        end
        for _, m in ipairs({ "get_Invincible", "get_NoDamage", "get_Immortal", "get_IsDead" }) do
            if hp:call(m) == true then return m end
        end
        return false
    end)
    if not ok then return "sem dados" end
    return r or nil
end
local machucou, machucou_ate = nil, 0
local voz_em = -10
local function gemer(corpo, f) -- a voz de dano do Leon; o coop_som ja manda esse som para o parceiro
    if os.clock() - voz_em < 0.45 then return end
    voz_em = os.clock()
    local ok, e = pcall(function()
        corpo:call("getComponent(System.Type)", sdk.typeof("soundlib.SoundContainer")):call("trigger(System.UInt32)", f < 0.1 and 419213464 or f < 0.3 and 312934744 or 712466065)
    end)
    if not ok then L("gemido: " .. tostring(e):sub(1, 160)) end
end
local function levar(k, f, tipo, dx, dz, h)
    local ctx = contexto()
    if not ctx or not ctx:call("get_BodyGameObject") then return end
    local hp = ctx:call("get_HitPoint")
    local motivo = sem_dano(ctx, hp)
    if motivo then L("tiro do P" .. k .. " ignorado: " .. motivo); return end
    local max = hp:call("get_DefaultHitPoint")
    local dano = math.max(1, math.floor(max * math.max(0, math.min(1, f)) + 0.5))
    hp:call("addDamage", dano)
    local resta = hp:call("get_CurrentHitPoint")
    L(string.format("levei %s: -%d, ficou %d de %d", tostring(tipo), dano, resta, max))
    pcall(function()
        local corpo = ctx:call("get_BodyGameObject")
        if resta > 0 then gemer(corpo, f) end
        dx, dz, h = tonumber(dx) or 0, tonumber(dz) or 0, math.max(0.2, math.min(1.75, tonumber(h) or 1.3))
        local n = math.sqrt(dx * dx + dz * dz)
        if n > 0.05 then
            local p = corpo:call("get_Transform"):call("get_Position")
            dx, dz = dx / n, dz / n
            sangrar(v3(p.x - dx * 0.14, p.y + h, p.z - dz * 0.14), v3(dx, 0, dz), f >= 0.2)
        end
    end)
    machucou, machucou_ate = coop_nome_de(k) .. TR(" acertou você", " hit you"), os.clock() + 1.5
    if resta <= 0 and hp:call("get_NoDeath") ~= true then
        -- addDamage so baixa a vida; quem mata o jogador e esta funcao do jogo (1 = morte normal)
        local ok, e = pcall(function() ctx:call("get_HeadUpdater"):call("requestDead", 1, nil) end)
        L("morte pedida: " .. (ok and "ok" or tostring(e)))
        protegido_ate = os.clock() + 5
    end
end
local ultimo_n, vistos = {}, {} -- por jogador
local function receber_de(k, r)
    local l = type(r.ff) == "table" and r.ff or {}
    local maior = type(l[#l]) == "table" and tonumber(l[#l][1]) or nil
    -- primeiro pacote deste jogador: o que ja estava nele aconteceu antes de eu chegar
    if not ultimo_n[k] then ultimo_n[k] = maior or 0; return end
    if maior and maior < ultimo_n[k] - 100000 then ultimo_n[k] = 0 end -- o relogio dele voltou
    local lig = valendo()
    for _, e in ipairs(l) do
        local n, f = type(e) == "table" and tonumber(e[1]), type(e) == "table" and tonumber(e[2])
        if n and f and n > ultimo_n[k] then
            ultimo_n[k] = n
            if lig and e[7] == coop_eu_slot then levar(k, f, e[3], e[4], e[5], e[6]) end
        end
    end
end
local function receber() coop_novos(vistos, receber_de) end
coop_ao_trocar_jogador = coop_ao_trocar_jogador or {}
coop_ao_trocar_jogador[#coop_ao_trocar_jogador + 1] = function(k) ultimo_n[k], bonecos[k] = nil, nil end

re.on_frame(function()
    local ok, e = pcall(receber)
    if not ok then L("receber: " .. tostring(e):sub(1, 160)) end
    local agora = os.clock()
    if machucou and agora < machucou_ate then draw.text(machucou, 20, 414, 0xFF5A5AE6)
    elseif marca and agora < marca_ate then draw.text(marca, 20, 414, 0xFF66CCEE) end
    if agora < X_ate then -- X na mira, como nos jogos de tiro
        pcall(function()
            local t = imgui.get_display_size()
            local cx, cy, k = t.x / 2, t.y / 2, t.y / 1080
            local a, b, cor = 9 * k, 19 * k, X_forte and 0xFF3C3CFF or 0xFFFFFFFF
            for _, s in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
                for e = 0, 1 do draw.line(cx + s[1] * a + e, cy + s[2] * a, cx + s[1] * b + e, cy + s[2] * b, cor) end
            end
        end)
    end
end)
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() saida, armas, armas_em, bonecos, ef, carregou_em, protegido_ate = {}, {}, -10, {}, nil, os.clock(), os.clock() + 4 end

-- ===== menu (F10 > Jogo) =====
function coop_fogo_amigo_menu(U)
    U.cartao("jog_fogo", TR("Fogo amigo", "Friendly fire"), function()
        local nomes = { TR("Fraco", "Weak"), TR("Normal", "Normal"), TR("Forte", "Strong") }
        if sessao() == "entrar" then
            local r = coop_do_host(3)
            if not r then U.info(TR("Sem sinal de quem hospeda.", "No signal from the host.")); return end
            if type(r.ffo) ~= "table" then U.info(TR("Quem hospeda está numa versão do mod sem fogo amigo.", "The host's version of the mod has no friendly fire.")); return end
            if r.ffo[1] == 1 then U.info(TR("Ligado. Dano: ", "On. Damage: ") .. (nomes[r.ffo[2]] or "?"), U.AMARELO) else U.info(TR("Desligado", "Off")) end
            U.info(TR("Só quem hospeda muda esta opção.", "Only the host can change this."))
            return
        end
        local m, v = U.chave("fogo", TR("Um pode machucar o outro", "You can hurt each other"), TR("Tiros e faca. Vale para todos, e só você, que hospeda, liga ou desliga.", "Shots and knife. It applies to everyone, and only you, the host, turn it on or off."), cfg.ligado)
        if m then cfg.ligado = v; salvar(); L("opcao " .. (v and "ligada" or "desligada")) end
        if cfg.ligado then
            m, v = U.escolha("fogo_forca", TR("Dano", "Damage"), { { 1, nomes[1] }, { 2, nomes[2] }, { 3, nomes[3] } }, cfg.forca)
            if m then cfg.forca = v; salvar() end
        end
    end)
end

local IDI = {
    ["You hit "] = { "Le diste a ", "Tu as touché ", "Du hast getroffen: ", "Hai colpito ", "Вы попали в: " },
    [" hit you"] = { " te dio", " t'a touché", " hat dich getroffen", " ti ha colpito", " попал в вас" },
    ["Friendly fire"] = { "Fuego amigo", "Tir ami", "Friendly Fire", "Fuoco amico", "Огонь по своим" },
    ["Weak"] = { "Débil", "Faible", "Schwach", "Debole", "Слабый" },
    ["Normal"] = { "Normal", "Normal", "Normal", "Normale", "Обычный" },
    ["Strong"] = { "Fuerte", "Fort", "Stark", "Forte", "Сильный" },
    ["Damage"] = { "Daño", "Dégâts", "Schaden", "Danno", "Урон" },
    ["No signal from the host."] = { "Sin señal del anfitrión.", "Pas de signal de l'hôte.", "Kein Signal vom Host.", "Nessun segnale dall'host.", "Нет сигнала от хоста." },
    ["The host's version of the mod has no friendly fire."] = { "La versión del mod del anfitrión no tiene fuego amigo.", "La version du mod de l'hôte n'a pas le tir ami.", "Die Mod-Version des Hosts hat kein Friendly Fire.", "La versione della mod dell'host non ha il fuoco amico.", "В версии мода у хоста нет огня по своим." },
    ["On. Damage: "] = { "Activado. Daño: ", "Activé. Dégâts : ", "An. Schaden: ", "Attivo. Danno: ", "Включено. Урон: " },
    ["Off"] = { "Desactivado", "Désactivé", "Aus", "Disattivato", "Выключено" },
    ["Only the host can change this."] = { "Solo el anfitrión puede cambiarlo.", "Seul l'hôte peut le changer.", "Nur der Host kann das ändern.", "Solo l'host può cambiarlo.", "Изменить это может только хост." },
    ["You can hurt each other"] = { "Se pueden herir entre ustedes", "Vous pouvez vous blesser", "Ihr könnt euch gegenseitig verletzen", "Potete ferirvi a vicenda", "Вы можете ранить друг друга" },
    ["Shots and knife. It applies to everyone, and only you, the host, turn it on or off."] = { "Disparos y cuchillo. Vale para todos, y solo tú, el anfitrión, lo activas o desactivas.", "Tirs et couteau. Ça vaut pour tout le monde, et toi seul, l'hôte, peux l'activer ou le désactiver.", "Schüsse und Messer. Gilt für alle, und nur du als Host schaltest es ein oder aus.", "Spari e coltello. Vale per tutti, e solo tu, l'host, lo attivi o disattivi.", "Выстрелы и нож. Действует для всех, и включаете или выключаете только вы, хост." },
}
local idi_feito = false
re.on_frame(function()
    if idi_feito or type(coop_idiomas_txt) ~= "table" then return end
    idi_feito = true
    for k, v in pairs(IDI) do if not coop_idiomas_txt[k] then coop_idiomas_txt[k] = v end end
end)
if coop_fogo_teste then coop_fogo_teste.girar, coop_fogo_teste.quanto = girar, quanto; coop_fogo_teste.acerto, coop_fogo_teste.dano, coop_fogo_teste.frente = acerto, dano_da_arma, frente end
