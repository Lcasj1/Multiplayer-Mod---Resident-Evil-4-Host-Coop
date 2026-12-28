-- RE4 Coop v118: o HUNK quebrando pescoco, com o movimento dele mesmo ("Hunk_execution", do modo Mercenarios), lido do jogo instalado.
--
-- POR QUE NAO PRENDE NINGUEM: no jogo esse golpe e feito a dois, com um corpo amarrado no outro, e se algo interrompe os dois ficam presos.
-- Aqui nao ha par nenhum. Por dentro, o jogo continua fazendo o golpe corpo a corpo normal do HUNK (o tempo, o acerto, o dano, a reacao e o
-- fim sao os dele). O mod so troca a POSE que aparece no corpo do HUNK durante esse golpe: ele chega no inimigo, segura a cabeca e torce, e o
-- estalo sai na hora em que o golpe do jogo acerta. O inimigo nunca e segurado, movido nem animado por este script. Acabou, foi
-- interrompido, o inimigo sumiu, entrou cutscene, passou do tempo: a pose volta para a do golpe, sozinha.
-- COMO: um boneco invisivel com o corpo do HUNK toca o movimento, e as juntas dele sao copiadas (coop_troca.lua). O parceiro ve igual, porque
--   a pose que vai no pacote ja e essa.
-- SO VALE com: HUNK na tela, qualquer golpe de perto (tambem os que tocam a animacao do Leon), um inimigo comum de pe, na frente, com o corpo
--   pronto. Chefe, ajoelhado, caido ou bicho: o golpe de sempre. Se o golpe acertou e o inimigo comum ainda tem vida, ele morre.
--   v118: quem o proprio jogo escolheu para o golpe tem preferencia, e cada golpe que nao vira quebra diz por que em coop/pescoco_log.json.
-- PROVA: antes de usar pela primeira vez, confere que o boneco invisivel se mexe de verdade neste jogo. Se nao se mexer, nada muda.
-- TRAVA DE SEGURANCA (coop/pescoco.json): se o jogo fechar na hora de criar o boneco ou num dos primeiros usos, na proxima vez isto ja vem
--   desligado, e o menu diz por que.
local ARQ, LISTA = "coop/pescoco.json", "_Mercenaries/Animation/ch/chc0/motlist/0th/chi3/chc0_jack_chi3_0th_com.motlist"
local BANCO, MOV, DURACAO = 9102, 1210, 220
local SEGURA, SEGURA_FIM, ESTALO, FIM = 60, 98, 100, 152 -- quadros do movimento: maos na cabeca, ate onde espera o acerto, o estalo, a hora de sair
local ENTRA, SAI, MAXIMO, ESPERA_ACERTO = 0.12, 0.25, 2.4, 1.5 -- segundos
local PERTO, LONGE, DA_CABECA = 0.2, 2.6, 0.55 -- do Leon ate a cabeca do inimigo; onde o HUNK fica em relacao a ela
local ANTES = 28 -- quadros antes do acerto em que a pose entra. Nos golpes do Leon ele corre ate 3 m antes de acertar: a corrida fica a do jogo
local ALTURA, INCLINA = 1.55, 0.55 -- altura das maos neste movimento; ate quanto (radianos) o tronco se inclina para a cabeca de quem esta curvado
local ANDA = 6 -- metros por segundo: ele vai ate o inimigo, em vez de aparecer la
local function acerto_de(fim) -- em que quadro o golpe do jogo acerta: os dois do HUNK (97 e 187 quadros) e os do Leon (135 a 145)
    if fim and math.abs(fim - 97) < 2 then return 23 elseif fim and math.abs(fim - 187) < 2 then return 40 end
    return 55
end
local cfg = { ligado = true }
local motivo = nil
pcall(function()
    local c = json.load_file(ARQ)
    if type(c) ~= "table" then return end
    cfg.ligado, cfg.usos = c.ligado ~= false, tonumber(c.usos) or 0
    if c.abrindo then cfg.ligado, motivo = false, "fechou" end
end)
cfg.usos = cfg.usos or 0
local function salvar(abrindo) pcall(json.dump_file, ARQ, { ligado = cfg.ligado, usos = cfg.usos, abrindo = abrindo or nil }) end
if motivo then salvar(nil) end
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 60 then table.remove(linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/pescoco_log.json", linhas) end
end
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local function unico(n) return sdk.get_managed_singleton(n) end
if motivo then L("o jogo fechou da ultima vez que isto estava sendo usado: desligado") end

-- ===== o boneco invisivel =====
local B = nil -- { go, mot, lay, js = { nome -> junta }, fase, t, a = pose da prova }
local desisti = nil -- por que nao da para usar neste jogo
local recursos = {}
local function vivo() local ok, v = pcall(function() return B.go:read_qword(0x10) ~= 0 and B.go:call("get_Transform") ~= nil end); return ok and v end
local function recurso(tipo, caminho)
    if recursos[caminho] == nil then
        local ok, h = pcall(function() return sdk.create_resource(tipo, caminho):add_ref():create_holder(tipo .. "Holder"):add_ref() end)
        recursos[caminho] = ok and h or false
    end
    return recursos[caminho]
end
local MALHA = "_Mercenaries/Character/ch/chi3/chi300/00/chi300_00.mesh"
local MUDAR = "changeMotion(System.UInt32, System.UInt32, System.Single, System.Single, via.motion.InterpolationMode, via.motion.InterpolationCurve)"
local function criar(pasta)
    local malha, lista = recurso("via.render.MeshResource", MALHA), recurso("via.motion.MotionListResource", LISTA)
    if not malha or not lista then error("arquivos do modo Mercenarios nao abriram") end
    local go = sdk.find_type_definition("via.GameObject"):get_method("create(System.String, via.Folder)"):call(nil, "coop_hunk_pose", pasta):add_ref()
    go:call(".ctor")
    go:call("set_DrawSelf", false)
    local m = go:call("createComponent(System.Type)", sdk.typeof("via.render.Mesh")):add_ref()
    m:call(".ctor()"); m:call("setMesh", malha)
    local mot = go:call("createComponent(System.Type)", sdk.typeof("via.motion.Motion")):add_ref()
    mot:call(".ctor()")
    local lay = sdk.create_instance("via.motion.TreeLayer"):add_ref()
    lay:call(".ctor"); mot:call("setLayerCount", 1); mot:call("setLayer", 0, lay)
    local b = sdk.create_instance("via.motion.DynamicMotionBank"):add_ref()
    b:call(".ctor"); b:call("set_MotionList", lista); b:call("set_OverwriteBankID", true); b:call("set_BankID", BANCO)
    mot:call("setDynamicMotionBankCount", 1); mot:call("setDynamicMotionBank", 0, b)
    B = { go = go, malha = m, mot = mot, lay = mot:call("getLayer", 0) or lay, banco = b, fase = "lendo", t = os.clock() }
end
local function por_quadro(f) B.lay:call("set_Frame", f + 0.0) end
local function juntas()
    local js, n = {}, 0
    local l = B.go:call("get_Transform"):call("get_Joints")
    for _, j in ipairs(l and l:get_elements() or {}) do js[j:call("get_Name")] = j; n = n + 1 end
    return n > 20 and js["Hip"] and js["R_UpperArm"] and js["L_Forearm"] and js or nil
end
local function giro(n) local q = B.js[n]:call("get_LocalRotation"); return { q.x, q.y, q.z, q.w } end
local function graus(a, b) return 2 * math.deg(math.acos(math.min(1, math.abs(a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4])))) end
local PROVA = { "R_UpperArm", "L_UpperArm", "R_Forearm", "L_Forearm" }
local function largar_boneco() if B then pcall(function() B.go:call("set_Name", "coop_apagado") end) end B = nil end
-- uma etapa por vez: ler os arquivos, tocar o movimento, ver que a pose do "segura" e a do estalo sao diferentes
local function preparar(corpo)
    if desisti then return false end
    if B and not vivo() then B = nil end
    if not B then
        if not corpo then return false end
        salvar(true)
        local ok, e = pcall(criar, corpo:call("get_Folder"))
        if not ok then desisti = tostring(e):sub(1, 140); L("nao deu: " .. desisti); largar_boneco(); salvar(nil); return false end
        L("boneco criado, esperando os arquivos")
        return false
    end
    if B.fase == "pronto" then return true end
    local ha = os.clock() - B.t
    if B.fase == "lendo" then
        B.info = B.info or sdk.create_instance("via.motion.MotionInfo", true):add_ref()
        local tem = B.mot:call("getMotionInfo(System.UInt32, System.UInt32, via.motion.MotionInfo)", BANCO, MOV, B.info) == true
        B.js = tem and juntas() or nil
        if B.js then
            local d = B.info:call("get_MotionEndFrame")
            if math.abs(d - DURACAO) > 1.5 then desisti = "movimento com " .. tostring(d) .. " quadros"
            else
                B.lay:call(MUDAR, BANCO, MOV, SEGURA + 0.0, 0.0, 2, 0); B.lay:call("set_Speed", 0.0)
                B.fase, B.t = "prova1", os.clock()
            end
        elseif ha > 20 then desisti = "os arquivos nao foram lidos" end
    elseif B.fase == "prova1" then
        por_quadro(SEGURA)
        if ha > 0.3 then B.a = {}; for i, n in ipairs(PROVA) do B.a[i] = giro(n) end; B.fase, B.t = "prova2", os.clock() end
    elseif B.fase == "prova2" then
        por_quadro(ESTALO + 15)
        if ha > 0.3 then
            local maior = 0
            for i, n in ipairs(PROVA) do maior = math.max(maior, graus(B.a[i], giro(n))) end
            if maior > 8 then B.fase = "pronto"; L(string.format("pronto: o boneco se mexe (%.0f graus entre segurar e torcer)", maior)); salvar(nil); return true end
            desisti = "o boneco invisivel nao se mexe neste jogo"
        end
    end
    if desisti then L("nao deu: " .. desisti); largar_boneco(); salvar(nil) end
    return false
end

-- ===== o golpe =====
local G = nil -- o de agora: { alvo = contexto, a = endereco, go, vida, t, id, f = quadro da pose, acertou, peso, dx, dz, sai }
coop_pescoco = nil -- para o coop_troca.lua: { w = peso, r = { junta -> giro }, y = altura do quadril, dx, dz = quanto ir para perto do inimigo }
local visto = nil -- o golpe que o jogo esta fazendo: { id, q, usou, porque }. Cada golpe vira quebra no maximo uma vez
local function leon()
    local ctx = unico("chainsaw.CharacterManager"):call("getPlayerContextRef")
    return ctx, ctx and ctx:call("get_BodyGameObject")
end
local function livre(ctx)
    if coop_caido and coop_caido() then return false end
    if ctx:call("get_IsJacked") == true or ctx:call("get_IsEventLocked") == true then return false end
    return unico("chainsaw.GuiManager"):call("get_IsPlayingEvent") ~= true
end
local function corpo_pronto(go)
    if coop_corpo_estado then return coop_corpo_estado(go, true) == "pronto" end
    return go:call("get_UpdateSelf") ~= false
end
local function junta(go, n) local j = go:call("get_Transform"):call("getJointByName", n); return j and j:call("get_Position") end
local function cabeca(go) return junta(go, "Head") end
local function do_jogo(ctx) -- quem o jogo escolheu para o golpe (enderecos do inimigo ou do corpo dele)
    local r = {}
    pcall(function()
        local s = ctx:call("get_HeadUpdater"):call("get_TargetSelectorDriver")
        for _, m in ipairs({ "get_LastFatalTarget", "get_LockonTarget", "get_TargetObject" }) do
            pcall(function() local o = s:call(m); if o then r[o:get_address()] = true end end)
        end
    end)
    return r
end
local COMUM = { Ch1c0z0Context = true, Ch1c0z1Context = true, Ch1c0z2Context = true } -- aldeoes, cultistas e soldados
local function comum(c) return COMUM[c:get_type_definition():get_name()] == true end
-- de pe: altura do quadril e da cabeca a partir do chao dele. Nos movimentos do jogo, atordoado de pe fica curvado: cabeca de 1,0 a 1,45 e
-- quadril de 0,7 a 0,9; ajoelhado: cabeca abaixo de 1,0 e quadril abaixo de 0,55
local DE_PE, CAB_MIN, CAB_MAX = 0.6, 1.0, 2.05
local function achar_alvo(ctx, tr) -- o inimigo do golpe, ou nil e por que o mais perto nao serve
    local p, q = tr:call("get_Position"), tr:call("get_Rotation")
    local fx, fz = 2 * (q.x * q.z + q.w * q.y), 1 - 2 * (q.x * q.x + q.y * q.y)
    local l, dele = unico("chainsaw.CharacterManager"):call("get_EnemyContextList"), do_jogo(ctx)
    local melhor, nota, porque, dp = nil, 1e9, "ninguem por perto", 4
    for i = 0, (l and l:call("get_Count") or 0) - 1 do
        local ok, e = pcall(function()
            local c = l:call("get_Item", i)
            local go = c and c:call("get_BodyGameObject")
            if not go then return end
            local t = go:call("get_Transform"):call("get_Position")
            local dx, dz = t.x - p.x, t.z - p.z
            if math.abs(dx) > 4 or math.abs(dz) > 4 or math.abs(t.y - p.y) > 2 then return end
            local d, jogo = math.sqrt(dx * dx + dz * dz), dele[c:get_address()] or dele[go:get_address()] or false
            local function nao(r) -- guarda o motivo do mais perto (o que o jogo escolheu conta como mais perto)
                local k = d - (jogo and 2 or 0)
                if k < dp then dp = k; porque = string.format("%s a %.1f m%s: %s", c:get_type_definition():get_name(), d, jogo and " (o do jogo)" or "", r) end
            end
            local hp = c:call("get_HitPoint")
            if not hp then return end
            local v = hp:call("get_CurrentHitPoint")
            if v <= 0 then return nao("ja morto") end
            if not comum(c) then return nao("nao e inimigo comum") end
            if hp:call("get_DefaultHitPoint") >= 20000 then return nao("vida de chefe") end
            if math.abs(t.y - p.y) > 0.6 then return nao(string.format("%.1f m mais alto ou mais baixo", t.y - p.y)) end
            if not corpo_pronto(go) then return nao("corpo ainda nao pronto") end
            local h, b = cabeca(go), junta(go, "Hip")
            if not h then return nao("sem cabeca") end
            local ah, ab = h.y - t.y, b and b.y - t.y or 1
            if ah < CAB_MIN or ah > CAB_MAX or ab < DE_PE then return nao(string.format("nao esta de pe (cabeca %.2f, quadril %.2f)", ah, ab)) end
            dx, dz = h.x - p.x, h.z - p.z
            local dh = math.sqrt(dx * dx + dz * dz)
            if dh < PERTO then return nao("perto demais") end
            if dh > LONGE + (jogo and 0.6 or 0) then return nao(string.format("longe (%.1f m ate a cabeca)", dh)) end
            local lado = (dx * fx + dz * fz) / dh
            if lado < (jogo and 0.2 or 0.5) then return nao(string.format("de lado ou atras (%.0f graus)", math.deg(math.acos(math.max(-1, math.min(1, lado)))))) end
            local k = dh - (jogo and 1 or 0)
            if k >= nota then return end
            melhor, nota = { alvo = c:add_ref(), a = c:get_address(), go = go:add_ref(), vida = v, jogo = jogo, d = dh, ah = ah }, k
        end)
        if not ok and porque == "ninguem por perto" then porque = "erro ao olhar um inimigo: " .. tostring(e):sub(1, 80) end
    end
    return melhor, porque
end
local function vida(g) -- nil = o inimigo nao esta mais aqui
    local ok, v = pcall(function()
        local go = g.alvo:call("get_BodyGameObject")
        if not go or go:get_address() ~= g.go:get_address() then return nil end
        return g.alvo:call("get_HitPoint"):call("get_CurrentHitPoint")
    end)
    return ok and v or nil
end
local function soltar(porque)
    if G and not G.sai then G.sai = os.clock(); G.porque = porque end
end
local function matar(g) -- o golpe do jogo ja acertou e ele sobreviveu: morre pelo mesmo caminho de quando o parceiro mata
    if g.matou or not coop_estado or not coop_inimigos_golpe_teste then return end
    g.matou = true
    pcall(function()
        local _, por_id = coop_estado()
        for id, c in pairs(por_id or {}) do
            if c:get_address() == g.a then
                if corpo_pronto(g.go) then coop_inimigos_golpe_teste(id) end
                return
            end
        end
    end)
end
local function vezes(a, b)
    return { a[4] * b[1] + a[1] * b[4] + a[2] * b[3] - a[3] * b[2], a[4] * b[2] - a[1] * b[3] + a[2] * b[4] + a[3] * b[1],
        a[4] * b[3] + a[1] * b[2] - a[2] * b[1] + a[3] * b[4], a[4] * b[4] - a[1] * b[1] - a[2] * b[2] - a[3] * b[3] }
end
local function inclinar(r, a) -- gira o tronco para a frente a partir do quadril (a, em radianos), sem mexer nas pernas
    local n = "Spine_0"
    if not r[n] or not B.js[n] then return end
    local p, b = B.js[n]:call("get_Parent"):call("get_Rotation"), B.js["root"]:call("get_Rotation")
    local pai = vezes({ -b.x, -b.y, -b.z, b.w }, { p.x, p.y, p.z, p.w }) -- de quem segura o tronco, no lado do corpo
    local q = vezes(vezes({ -pai[1], -pai[2], -pai[3], pai[4] }, { math.sin(a / 2), 0, 0, math.cos(a / 2) }), pai)
    r[n] = vezes(q, r[n])
end
local function terminar()
    local g = G
    G, coop_pescoco = nil, nil
    if not g then return end
    if g.marcado then cfg.usos = cfg.usos + 1; salvar(nil) end
    L(string.format("golpe %d: quebrou (inimigo a %.1f m, cabeca %.2f%s), %s%s, %.1f s, %s", g.id, g.d or 0, g.ah or 0, g.jogo and ", o do jogo" or "",
        g.acertou and "acertou" or "o golpe do jogo nao acertou", g.matou and " e terminei de matar" or "", os.clock() - g.t, g.porque or "fim"))
end
local function largar_visto() -- o golpe acabou sem virar quebra: diz por que
    local v = visto
    visto = nil
    if v and not v.usou then L(string.format("golpe %d (%.0f quadros): ficou o de sempre, %s", v.id, v.fim or 0, v.porque or "sem motivo")) end
end
local antes = nil
local function rodar()
    local agora = os.clock()
    local dt = antes and math.max(0, math.min(agora - antes, 0.1)) or 0.016
    antes = agora
    local quem = coop_troca_montado and coop_troca_montado()
    if quem ~= "hunk" or not cfg.ligado then
        if G then terminar() end
        visto = nil
        if B and quem ~= "hunk" and not vivo() then B = nil end
        return
    end
    local ctx, corpo = leon()
    if not ctx or not corpo then if G then terminar() end return end
    if G and G.corpo ~= corpo:get_address() then terminar() end
    local id, quadro, fim = nil, 0, nil
    if coop_mov_golpe then local de, i, q, f = coop_mov_golpe(); if de == "hunk" and i >= 900 and i <= 907 then id, quadro, fim = i, q, f end end
    if visto and (not id or id ~= visto.id or quadro < visto.q - 2) then largar_visto() end
    if id and not visto then visto = { id = id, fim = fim, usou = false } end
    if visto then visto.q = quadro end
    if not preparar(corpo) then
        if G then terminar() end
        if visto and not visto.usou then visto.porque = visto.porque or desisti or "o boneco ainda nao estava pronto" end
        return
    end
    if not G then
        local falta = acerto_de(fim) - quadro
        if not id or visto.usou or falta < 10 or falta > ANTES then return end -- ainda correndo ate ele, ou ja sem tempo
        if not livre(ctx) then visto.porque = "cutscene, agarrao ou queda"; return end
        local a, porque = achar_alvo(ctx, corpo:call("get_Transform"))
        if not a then visto.porque = porque; return end -- sem ninguem no jeito: o golpe de sempre (tenta de novo no quadro seguinte)
        a.t, a.id, a.f, a.peso, a.dx, a.dz, a.corpo = agora, id, SEGURA, 0, 0, 0, corpo:get_address()
        G, visto.usou = a, true
        coop_golpe_area = nil
        if cfg.usos < 3 then a.marcado = true; salvar(true) end
    end
    local g = G
    local v = vida(g)
    if not livre(ctx) then terminar(); return end -- cena, agarrao ou queda: na hora
    if agora - g.t > MAXIMO then soltar("tempo maximo") end
    if not id or id ~= g.id then soltar(g.acertou and "fim do golpe" or "golpe interrompido") end
    if v == nil then soltar("o inimigo saiu") end
    -- o estalo sai quando a area do golpe do jogo comeca a valer
    if not g.estalo and coop_golpe_area and coop_golpe_area >= g.t then g.estalo, g.f = agora, ESTALO end
    if not g.estalo and agora - g.t > ESPERA_ACERTO then soltar("a area do golpe nao veio") end
    if v and v < g.vida and not g.acertou then g.acertou = agora end
    if g.acertou and not g.matou and v and v > 0 and agora - g.acertou > 0.05 then matar(g) end
    g.f = math.min(g.f + dt * 60, g.estalo and FIM or SEGURA_FIM)
    if g.f >= FIM then soltar("fim") end
    if g.sai then
        g.peso = g.peso - dt / SAI
        if g.peso <= 0 then terminar(); return end
    else g.peso = math.min(1, g.peso + dt / ENTRA) end
    -- quanto ir para perto da cabeca dele; depois do estalo fica onde esta
    if not g.estalo and v then
        pcall(function()
            local h, p = cabeca(g.go), corpo:call("get_Transform"):call("get_Position")
            local dx, dz = h.x - p.x, h.z - p.z
            local d = math.sqrt(dx * dx + dz * dz)
            local quer = math.max(0, math.min(INCLINA, (p.y + ALTURA - h.y) / 0.58)) -- a cabeca baixa: ele se inclina, em vez de segurar o ar
            g.inc = (g.inc or quer) + math.max(-2 * dt, math.min(2 * dt, quer - (g.inc or quer)))
            local da = DA_CABECA + 0.62 * math.sin(g.inc) - 0.5 * (1 - math.cos(g.inc)) -- inclinado, as maos vao mais longe
            local k = math.max(-0.3, math.min(1.2, d - da)) / math.max(d, 0.01)
            dx, dz = dx * k - g.dx, dz * k - g.dz
            local falta = math.sqrt(dx * dx + dz * dz)
            local passo = falta > ANDA * dt and ANDA * dt / falta or 1
            g.dx, g.dz = g.dx + dx * passo, g.dz + dz * passo
        end)
    end
    por_quadro(g.f)
    local r = {}
    for n, j in pairs(B.js) do if n ~= "root" then local q = j:call("get_LocalRotation"); r[n] = { q.x, q.y, q.z, q.w } end end
    if g.inc and g.inc > 0.01 then pcall(inclinar, r, g.inc) end
    local hp = B.js["Hip"]:call("get_LocalPosition")
    local w = g.peso * g.peso * (3 - 2 * g.peso)
    coop_pescoco = { w = w, r = r, hip = { hp.x, hp.y, hp.z }, dx = g.dx, dz = g.dz }
end
re.on_pre_application_entry("UpdateBehavior", function()
    if not G and not (cfg.ligado and not desisti) then return end
    local ok, e = pcall(rodar)
    if not ok then
        L("erro: " .. tostring(e):sub(1, 160))
        G, coop_pescoco, desisti, visto = nil, nil, "erro", nil
        salvar(nil)
    end
end)
local function limpar() G, coop_pescoco, visto = nil, nil, nil; if B then largar_boneco() end end
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() G, coop_pescoco, visto = nil, nil, nil end
if re.on_script_reset then re.on_script_reset(function() limpar(); salvar(nil) end) end
function coop_pescoco_estado() return G, B, desisti, cfg end -- para teste

-- ===== menu: no cartao "Seu personagem", so com o HUNK =====
function coop_pescoco_menu(U)
    local m, v = U.chave("pescoco", TR("Quebrar pescoço", "Neck break"),
        TR("De perto, num inimigo comum de pé, o golpe do HUNK vira a quebra de pescoço dele.", "Up close, on a common enemy that's standing, HUNK's melee becomes his neck break."), cfg.ligado)
    if m then cfg.ligado, motivo = v, nil; if v then cfg.usos = 0 end; salvar(nil) end
    if motivo then U.info(TR("Desligado porque o jogo fechou na última vez em que isto estava em uso.", "Turned off because the game closed the last time this was in use."), U.AMARELO)
    elseif cfg.ligado and desisti then U.info(TR("Não funciona neste jogo: fica o golpe de sempre.", "Doesn't work in this game: the usual strike stays."), U.AMARELO) end
end
local IDI = {
    ["Neck break"] = { "Romper el cuello", "Briser la nuque", "Genickbruch", "Spezzare il collo", "Свернуть шею" },
    ["Up close, on a common enemy that's standing, HUNK's melee becomes his neck break."] = { "De cerca, contra un enemigo común de pie, el golpe de HUNK pasa a ser su ruptura de cuello.",
        "De près, sur un ennemi commun debout, le coup de HUNK devient son brise-nuque.", "Aus der Nähe wird HUNKs Schlag gegen einen stehenden normalen Gegner zu seinem Genickbruch.",
        "Da vicino, su un nemico comune in piedi, il colpo di HUNK diventa la sua rottura del collo.", "Вблизи, против обычного стоящего врага, удар ХАНКа превращается в сворачивание шеи." },
    ["Turned off because the game closed the last time this was in use."] = { "Desactivado porque el juego se cerró la última vez que se usaba.", "Désactivé car le jeu s'est fermé la dernière fois que c'était utilisé.",
        "Ausgeschaltet, weil sich das Spiel bei der letzten Nutzung geschlossen hat.", "Disattivato perché il gioco si è chiuso l'ultima volta che era in uso.", "Отключено: в прошлый раз при использовании игра закрылась." },
    ["Doesn't work in this game: the usual strike stays."] = { "No funciona en este juego: queda el golpe de siempre.", "Ne marche pas dans ce jeu : le coup habituel reste.",
        "Funktioniert in diesem Spiel nicht: Der übliche Schlag bleibt.", "Non funziona in questo gioco: resta il colpo di sempre.", "В этой игре не работает: остаётся обычный удар." },
}
re.on_frame(function()
    if not IDI or type(coop_idiomas_txt) ~= "table" then return end
    for k, v in pairs(IDI) do if not coop_idiomas_txt[k] then coop_idiomas_txt[k] = v end end
    IDI = nil
end)
