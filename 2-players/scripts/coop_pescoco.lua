-- RE4 Coop v120: o HUNK quebrando pescoco como no modo Mercenarios ("Hunk_execution"), com os dois movimentos do jogo: o dele e o do inimigo.
--
-- O QUE MUDOU: ate a v118 o mod copiava so os giros das juntas do HUNK, parado na frente do inimigo e por pouco mais de 1 s, e o inimigo levava
--   um chute. No movimento de verdade ele DA A VOLTA no inimigo (quadros 0 a 50), segura a cabeca por tras (60 a 100), torce (100 a 110), e so depois
--   o inimigo desaba. Por isso as maos ficavam no ar e a animacao travava. Agora cada corpo toca o seu movimento inteiro, cada um no seu lugar.
-- COMO: o corpo do Leon toca o lado do HUNK (banco 9102, posto pelo coop_movimentos.lua) e o inimigo toca o lado dele (banco 9103, posto aqui nos
--   inimigos comuns por perto). O script leva os dois para os lugares que o movimento manda, quadro a quadro. O golpe que mata sai no
--   quadro 172, com ele ja desabando, que e onde o proprio movimento do jogo o da. Se algo interrompe depois do estalo, ele morre na hora.
-- NAO PRENDE NINGUEM: nao e o par do jogo (que amarra um no outro). Dano, agarrao, queda, cutscene, corpo trocado, save, inimigo que sumiu ou que
--   outro matou antes do estalo, quadro parado ou tempo demais: solta na hora. O inimigo que ainda nao morreu volta para a animacao que tinha.
-- OS OUTROS: quem esta com o HUNK manda no pacote qual inimigo, onde e em que quadro (campo qp). O HUNK chega pela pose de sempre; o inimigo de la
--   toca o mesmo lado dele, no mesmo lugar. Se as mensagens param antes do estalo, solta; depois do estalo, termina sozinho.
-- SO VALE com: HUNK na tela, golpe de perto (900 a 907), inimigo comum de pe e com o corpo pronto, e espaco em volta dele. Senao, o golpe de sempre, e o
--   motivo vai para coop/pescoco_log.json.
-- TRAVA DE SEGURANCA (coop/pescoco.json): se o jogo fechar num dos primeiros usos, na proxima vez isto ja vem desligado, e o menu diz por que.
local ARQ, VERSAO = "coop/pescoco.json", 120
local LISTA = "_Mercenaries/Animation/ch/chc0/motlist/0th/chi3/chc0_grapple_chi3_0th_com.motlist"
local B_HUNK, B_INI, MOV = 9102, 9103, 1210
local FIM_HUNK, FIM_INI = 216, 262          -- quadros (60 por segundo): onde cada um acaba
local TORCEU, MATA = 100, 172               -- o estalo: daqui em diante ele nao se salva mais; e o golpe que mata, ja caindo, no quadro em que o jogo o da
local POR_TRAS = 39                         -- inimigo de costas: comeca daqui, ja chegando por tras dele, sem virar ninguem
local CHEGA, VIRA = 0.35, 0.2               -- segundos ate o HUNK e o inimigo entrarem nos lugares do movimento
local PERTO, LONGE = 0.2, 3.6               -- do Leon ate a cabeca do inimigo
local JANELA, MAXIMO, PARADO = 0.35, 6.0, 1.0
local BRACO = 1.35                          -- a que distancia o movimento comeca
-- lugar de cada um no par (quadro, x, z, giro em graus), com o inimigo no zero e o HUNK vindo de -z. Lido do arquivo do jogo.
local HUNK = { {0,-0.05,-1.35,0},{5,-0.07,-1.25,0},{10,-0.08,-1.17,0},{15,-0.12,-1.01,0},{20,-0.25,-0.73,0},{25,-0.33,-0.53,0},{30,-0.36,-0.38,0},
    {35,-0.35,-0.14,19},{40,-0.32,0.05,63},{45,-0.28,0.22,117},{50,-0.16,0.39,161},{55,-0.09,0.48,180},{60,-0.07,0.51,180},{65,-0.06,0.52,180},
    {80,-0.10,0.54,180},{100,-0.07,0.56,180},{120,-0.06,0.55,180},{150,-0.06,0.55,180},{160,-0.09,0.56,180},{165,-0.08,0.57,175},{170,-0.01,0.58,161},
    {175,0.06,0.61,141},{180,0.09,0.63,117},{185,0.13,0.63,90},{190,0.19,0.65,63},{195,0.24,0.69,39},{200,0.27,0.72,19},{210,0.29,0.74,0},{220,0.24,0.73,0} }
local INI = { {0,0.01,0.02,180},{20,0.06,0.01,180},{40,0.05,0.07,180},{50,0.04,0.11,180},{60,0.01,0.11,180},{80,-0.02,0.08,180},{100,-0.03,0.05,180},
    {120,-0.03,-0.01,180},{140,0,-0.14,180},{150,0.03,-0.22,180},{160,0.03,-0.28,180},{170,-0.02,-0.36,180},{180,-0.12,-0.48,180},{190,-0.20,-0.64,180},
    {200,-0.23,-0.84,180},{210,-0.22,-0.98,180},{220,-0.24,-1.04,180},{240,-0.22,-1.05,180},{270,-0.23,-1.05,180} }

local cfg, motivo = { ligado = true, usos = 0 }, nil
pcall(function()
    local c = json.load_file(ARQ)
    if type(c) ~= "table" then return end
    cfg.ligado = c.ligado ~= false
    if c.v == VERSAO then
        cfg.usos = tonumber(c.usos) or 0
        if c.abrindo then cfg.ligado, motivo = false, "fechou" end
    elseif c.abrindo then cfg.ligado = true end -- quem fechou foi o jeito antigo, que nao existe mais
end)
local function salvar(abrindo) pcall(json.dump_file, ARQ, { v = VERSAO, ligado = cfg.ligado, usos = cfg.usos, abrindo = abrindo or nil }) end
if motivo then salvar(nil) end
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 60 then table.remove(linhas, 1) end
    if coop_rastro then coop_rastro("pescoco: " .. m) end
    if coop_log_gravar then coop_log_gravar("coop/pescoco_log.json", linhas) end
end
if motivo then L("o jogo fechou da ultima vez que isto estava sendo usado: desligado") end
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local function unico(n) return sdk.get_managed_singleton(n) end
local MUDAR = "changeMotion(System.UInt32, System.UInt32, System.Single, System.Single, via.motion.InterpolationMode, via.motion.InterpolationCurve)"
local TEM = "getMotionInfo(System.UInt32, System.UInt32, via.motion.MotionInfo)"
local T_MOT, T_CC = sdk.typeof("via.motion.Motion"), sdk.typeof("via.physics.CharacterController")
local function trocar(lay, b, m, f, mistura) lay:call(MUDAR, b, m, f + 0.0, mistura + 0.0, 2, 0) end
local quadro = 0

-- ===== contas =====
local function no_quadro(t, f) -- x, z e giro (graus) do lugar no quadro f
    if f <= t[1][1] then return t[1][2], t[1][3], t[1][4] end
    for i = 2, #t do
        local a, b = t[i - 1], t[i]
        if f <= b[1] then
            local k = (f - a[1]) / (b[1] - a[1])
            return a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, a[4] + (b[4] - a[4]) * k
        end
    end
    return t[#t][2], t[#t][3], t[#t][4]
end
local function volta(a) return (a + math.pi) % (2 * math.pi) - math.pi end -- entre -180 e 180 graus
local function yaw(q) return math.atan(2 * (q.x * q.z + q.w * q.y), 1 - 2 * (q.x * q.x + q.y * q.y)) end
local function no_mundo(o, x, z) -- do par para o mundo. o = { x, y, z, th }
    local s, c = math.sin(o.th), math.cos(o.th)
    return o.x + x * c + z * s, o.z - x * s + z * c
end
local function suave(t) t = math.max(0, math.min(1, t)); return t * t * (3 - 2 * t) end
-- leva o corpo de modo que a junta "root" dele fique em (x, z), olhando para "a". Vale tanto se o jogo passa o passo do movimento para o corpo
-- como se deixa na junta. A altura e a do jogo: o chao continua sendo dele.
local function por_no_lugar(tr, x, z, a)
    local j = tr:call("getJointByName", "root")
    local p, q = tr:call("get_Position"), tr:call("get_Rotation")
    local jp, jq = j and j:call("get_Position") or p, j and j:call("get_Rotation") or q
    local d = volta(a - yaw(jq))
    local s, c = math.sin(d / 2), math.cos(d / 2) -- giro em volta do eixo de cima, por fora: (0, s, 0, c) * q
    q.x, q.y, q.z, q.w = c * q.x + s * q.z, c * q.y + s * q.w, c * q.z - s * q.x, c * q.w - s * q.y
    local ox, oz = jp.x - p.x, jp.z - p.z
    local sd, cd = math.sin(d), math.cos(d)
    p.x, p.z = x - (ox * cd + oz * sd), z - (-ox * sd + oz * cd)
    tr:call("set_Rotation", q)
    tr:call("set_Position", p)
end

-- ===== quem e quem =====
local function leon()
    local ctx = unico("chainsaw.CharacterManager"):call("getPlayerContextRef")
    return ctx, ctx and ctx:call("get_BodyGameObject")
end
local function livre(ctx)
    if coop_caido and coop_caido() then return false end
    if ctx:call("get_IsJacked") == true or ctx:call("get_IsInGrappleDamage") == true or ((not coop_ctx_inteiro or coop_ctx_inteiro(ctx)) and ctx:call("get_IsEventLocked") == true) then return false end
    return unico("chainsaw.GuiManager"):call("get_IsPlayingEvent") ~= true
end
-- v120: no agarrao o jogo toca um movimento em dupla, um lado em cada corpo. Se um dos dois recebe outro movimento, a dupla nao termina: quem foi
-- agarrado fica preso ate o golpe de faca do fim. Por isso, com um agarrao no meio, este script nao toca em nenhum dos dois.
local function agarrado(ctx) return ctx:call("get_IsJacked") == true or ctx:call("get_IsInGrappleDamage") == true end
local function segura_mim(c, s, ja) -- este inimigo esta me segurando agora? ja = vale assim que ele me escolhe, antes de o meu corpo saber
    local ok, r = pcall(function()
        local ctx, corpo = leon()
        if not corpo then return false end
        local alvo = c:call("get_GrappleTarget")
        local eu = alvo ~= nil and alvo:get_address() == corpo:get_address()
        if ja and eu then return true end
        return agarrado(ctx) and (eu or s ~= nil and s.preso == true)
    end)
    return ok and r == true
end
local function num_agarrao(c, s) return s ~= nil and s.h_dono == 2 or segura_mim(c, s) end -- em mim, ou em outro jogador (o dono dele avisa no pacote)
local function corpo_pronto(go)
    if coop_corpo_estado then return coop_corpo_estado(go, true) == "pronto" end
    return go:call("get_UpdateSelf") ~= false
end
local function junta(go, n) local j = go:call("get_Transform"):call("getJointByName", n); return j and j:call("get_Position") end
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
local function vida_de(c) local h = c:call("get_HitPoint"); return h and h:call("get_CurrentHitPoint") or 0 end
local function por_codigo(id) if not coop_estado then return nil end local S, p = coop_estado(); return p and p[id], S and S[id] end
local function codigo_de(c)
    if not coop_estado then return nil end
    local _, p = coop_estado()
    for id, x in pairs(p or {}) do if x:get_address() == c:get_address() then return id end end
end

-- ===== o movimento do inimigo nos inimigos por perto =====
-- O jogo so termina de montar um banco depois que ele esta num corpo; por isso entra antes, nos que estao perto, enquanto alguem joga com o HUNK.
-- Um banco tirado de um inimigo serve para outro: so ha mais de MAX_BANCOS enquanto houver caidos na pose final.
local MAX_BANCOS = 8
local arquivo, info = nil, nil
local marca = nil          -- hora em que o primeiro banco entrou num inimigo (trava de seguranca)
local avisei = false
local soltos, nos = {}, {} -- bancos livres; endereco do corpo -> { go, mot, b, pronto }
local function banco_novo()
    if #soltos > 0 then return table.remove(soltos) end
    if arquivo == nil then
        local ok, h = pcall(function() return sdk.create_resource("via.motion.MotionListResource", LISTA):add_ref():create_holder("via.motion.MotionListResourceHolder"):add_ref() end)
        arquivo = ok and h or false
        if not arquivo then L("o movimento do inimigo nao abriu neste jogo") end
    end
    if not arquivo then return nil end
    local b = sdk.create_instance("via.motion.DynamicMotionBank"):add_ref()
    b:call(".ctor"); b:call("set_MotionList", arquivo)
    b:call("set_OverwriteBankID", true); b:call("set_BankID", B_INI)
    return b
end
local function vivo(o) local ok, v = pcall(function() return o:read_qword(0x10) ~= 0 end); return ok and v end
local function lugar_do_banco(mot, b)
    for i = 0, mot:call("getDynamicMotionBankCount") - 1 do
        local x = mot:call("getDynamicMotionBank", i)
        if x and x:get_address() == b:get_address() then return i end
    end
end
local function tirar_banco(a)
    local n = nos[a]
    nos[a] = nil
    if not n then return end
    if vivo(n.go) then
        pcall(function()
            local i, u = lugar_do_banco(n.mot, n.b), n.mot:call("getDynamicMotionBankCount") - 1
            if not i then return end
            for k = i, u - 1 do n.mot:call("setDynamicMotionBank", k, n.mot:call("getDynamicMotionBank", k + 1)) end
            n.mot:call("setDynamicMotionBank", u, nil)
            n.mot:call("setDynamicMotionBankCount", u)
        end)
    end
    soltos[#soltos + 1] = n.b
end
-- Este movimento e so deste script. O controle de inimigos copia a animacao do dono e guarda para sempre que o corpo "tem" um movimento; se o
-- banco saisse depois, tocar este fecharia o jogo. Entao ele fica sempre marcado como "nao tem" para o resto do mod.
local function so_meu(s, agora) if s then s.tem = s.tem or {}; s.tem[B_INI .. "/" .. MOV] = agora end end
local function por_banco(go, c, agora)
    local a = go:get_address()
    local n = nos[a]
    if not n then
        local mot = go:call("getComponent(System.Type)", T_MOT)
        local b = mot and banco_novo()
        if not b then return end
        n = { go = go, mot = mot, b = b, c = c }
        nos[a] = n
    end
    n.id = codigo_de(c)
    local _, s = por_codigo(n.id)
    so_meu(s, agora)
    if not lugar_do_banco(n.mot, n.b) and not num_agarrao(c, s) then -- entrou agora, ou o jogo refez a lista dele. v120: no meio de um agarrao, espera
        if cfg.usos < 3 and not marca then marca = os.clock(); salvar(true) end
        local k = n.mot:call("getDynamicMotionBankCount")
        n.mot:call("setDynamicMotionBankCount", k + 1); n.mot:call("setDynamicMotionBank", k, n.b)
        n.pronto = nil
    end
    return n
end
local function pronto_no(go) -- o motor do inimigo, se ele ja sabe tocar o movimento
    local n = nos[go:get_address()]
    if not n then return nil end
    info = info or sdk.create_instance("via.motion.MotionInfo", true):add_ref()
    local ok, r = pcall(function() return lugar_do_banco(n.mot, n.b) and n.mot:call(TEM, B_INI, MOV, info) == true and info:call("get_MotionEndFrame") > 250 end)
    n.pronto = ok and r or nil
    return n.pronto and n.mot or nil
end
local H = nil    -- a quebra que eu estou fazendo
local cai = nil  -- o inimigo que ja morreu no estalo e ainda esta caindo: o movimento do HUNK acaba no 216 e o dele no 262
local R = {}     -- a quebra de cada um dos outros: jogador -> { ... }
local deles = {} -- jogador -> { x, z, em }: esta com o HUNK agora
local ativos = {} -- codigo do inimigo -> ultima vez em que algum dos outros disse que estava quebrando o pescoco dele
local function em_uso(a)
    if H and H.ga == a or cai and cai.ga == a then return true end
    for _, p in pairs(R) do if p.ga == a then return true end end
    return false
end
local function aquecer(eu, agora) -- poe o banco nos inimigos comuns perto de quem esta com o HUNK
    local centros = {}
    if eu then centros[1] = eu end
    for k, d in pairs(deles) do if agora - d.em < 2 then if d.x then centros[#centros + 1] = d end else deles[k] = nil end end
    local perto = {}
    if #centros > 0 then
        local l = unico("chainsaw.CharacterManager"):call("get_EnemyContextList")
        for i = 0, (l and l:call("get_Count") or 0) - 1 do
            pcall(function()
                local c = l:call("get_Item", i)
                local go = c and c:call("get_BodyGameObject")
                if not go or not comum(c) or vida_de(c) <= 0 then return end
                local p, d = go:call("get_Transform"):call("get_Position"), 1e9
                for _, o in ipairs(centros) do d = math.min(d, (p.x - o.x) ^ 2 + (p.z - o.z) ^ 2) end
                if d < 100 and corpo_pronto(go) then perto[#perto + 1] = { d, go, c } end
            end)
        end
        table.sort(perto, function(a, b) return a[1] < b[1] end)
    end
    local fica = {}
    for i = 1, math.min(#perto, MAX_BANCOS) do fica[perto[i][2]:get_address()] = true end
    for a, n in pairs(nos) do
        local uso, tocando, dupla = em_uso(a), false, false
        if not vivo(n.go) then n.id = nil
        elseif not uso then pcall(function()
            local _, s = por_codigo(n.id)
            so_meu(s, agora)
            dupla = num_agarrao(n.c, s) -- v120: segurando alguem: nem o banco sai agora, nem a animacao dele muda
            local l = n.mot:call("getLayer", 0)
            local b = l:call("get_MotionBankID")
            tocando = b == B_INI -- um caido pode ter ficado na pose final: o banco so sai dele com o corpo
            if b ~= B_INI then if b < 0xFFFF then n.ult = { b, l:call("get_MotionID"), l:call("get_Frame") or 0 } end
            elseif n.ult and not dupla and vida_de(n.c) > 0 and agora - (ativos[n.id] or -9) > 0.7 then trocar(l, n.ult[1], n.ult[2], n.ult[3], 12) end -- sobrou a pose da quebra em quem nao morreu
        end) end
        if not fica[a] and not uso and not tocando and not dupla then tirar_banco(a) end
    end
    for i = 1, math.min(#perto, MAX_BANCOS) do
        local ok, e = pcall(por_banco, perto[i][2], perto[i][3], agora)
        if not ok and not avisei then avisei = true; L("o movimento nao entrou num inimigo: " .. tostring(e):sub(1, 120)) end
    end
end

-- ===== o alvo e o espaco em volta =====
-- de pe: altura do quadril e da cabeca a partir do chao dele. Atordoado de pe fica curvado: cabeca de 1,0 a 1,45 e quadril de 0,7 a 0,9;
-- ajoelhado: cabeca abaixo de 1,0 e quadril abaixo de 0,55
local DE_PE, CAB_MIN, CAB_MAX = 0.6, 1.0, 2.05
local function achar_alvo(ctx, tr) -- o inimigo do golpe, ou nil e por que o mais perto nao serve
    local p, q = tr:call("get_Position"), tr:call("get_Rotation")
    local a0 = yaw(q)
    local fx, fz = math.sin(a0), math.cos(a0)
    local l, dele = unico("chainsaw.CharacterManager"):call("get_EnemyContextList"), do_jogo(ctx)
    local melhor, nota, porque, dp = nil, 1e9, "ninguem por perto", 5
    for i = 0, (l and l:call("get_Count") or 0) - 1 do
        local ok, e = pcall(function()
            local c = l:call("get_Item", i)
            local go = c and c:call("get_BodyGameObject")
            if not go then return end
            local et = go:call("get_Transform")
            local t = et:call("get_Position")
            local dx, dz = t.x - p.x, t.z - p.z
            if math.abs(dx) > 5 or math.abs(dz) > 5 or math.abs(t.y - p.y) > 2 then return end
            local d, jogo = math.sqrt(dx * dx + dz * dz), dele[c:get_address()] or dele[go:get_address()] or false
            local function nao(r) -- guarda o motivo do mais perto (o que o jogo escolheu conta como mais perto)
                local k = d - (jogo and 2 or 0)
                if k < dp then dp = k; porque = string.format("%s a %.1f m%s: %s", c:get_type_definition():get_name(), d, jogo and " (o do jogo)" or "", r) end
            end
            local hp = c:call("get_HitPoint")
            if not hp then return end
            if hp:call("get_CurrentHitPoint") <= 0 then return nao("ja morto") end
            if not comum(c) then return nao("nao e inimigo comum") end
            if hp:call("get_DefaultHitPoint") >= 20000 then return nao("vida de chefe") end
            if math.abs(t.y - p.y) > 0.6 then return nao(string.format("%.1f m mais alto ou mais baixo", t.y - p.y)) end
            if not corpo_pronto(go) then return nao("corpo ainda nao pronto") end
            local _, s = por_codigo(codigo_de(c)) -- v120: o golpe de sempre solta o amigo na hora; a quebra levaria 3 s
            if num_agarrao(c, s) then return nao("esta segurando alguem") end
            local h, b = junta(go, "Head"), junta(go, "Hip")
            if not h then return nao("sem cabeca") end
            local ah, ab = h.y - t.y, b and b.y - t.y or 1
            if ah < CAB_MIN or ah > CAB_MAX or ab < DE_PE then return nao(string.format("nao esta de pe (cabeca %.2f, quadril %.2f)", ah, ab)) end
            dx, dz = h.x - p.x, h.z - p.z
            local dh = math.sqrt(dx * dx + dz * dz)
            if dh < PERTO then return nao("perto demais") end
            if dh > (jogo and LONGE or 2.6) then return nao(string.format("longe (%.1f m ate a cabeca)", dh)) end
            local lado = (dx * fx + dz * fz) / dh
            if lado < (jogo and 0.2 or 0.5) then return nao(string.format("de lado ou atras (%.0f graus)", math.deg(math.acos(math.max(-1, math.min(1, lado)))))) end
            if not pronto_no(go) then return nao("o movimento ainda nao foi lido nele") end
            local k = dh - (jogo and 1 or 0)
            if k >= nota then return end
            local j = et:call("getJointByName", "root")
            local jp = j and j:call("get_Position") or t
            melhor, nota = { c = c, a = c:get_address(), go = go, ga = go:get_address(), tr = et, jogo = jogo, d = dh,
                x = jp.x, y = t.y, z = jp.z, yaw = yaw(j and j:call("get_Rotation") or et:call("get_Rotation")) }, k
        end)
        if not ok and porque == "ninguem por perto" then porque = "erro ao olhar um inimigo: " .. tostring(e):sub(1, 80) end
    end
    return melhor, porque
end
local raio_q, raio_r, raio_m
local function parede(corpo, x, y, z, x2, z2) -- ha parede entre os dois pontos? Os corpos (de inimigo ou de jogador) nao contam
    raio_q = raio_q or sdk.create_instance("via.physics.CastRayQuery", true):add_ref()
    raio_r = raio_r or sdk.create_instance("via.physics.CastRayResult", true):add_ref()
    raio_m = raio_m or sdk.find_type_definition("via.physics.System"):get_method("castRay(via.physics.CastRayQuery, via.physics.CastRayResult)")
    raio_q:call("clearOptions"); raio_q:call("enableAllHits"); raio_q:call("enableNearSort")
    raio_q:call("setRay(via.vec3, via.vec3)", Vector3f.new(x, y, z), Vector3f.new(x2, y, z2))
    raio_q:call("set_FilterInfo", corpo:call("getComponent(System.Type)", T_CC):call("get_FilterInfo"))
    raio_r:call("clear")
    raio_m:call(nil, raio_q, raio_r)
    for i = 0, math.min(raio_r:call("get_NumContactPoints") or 0, 16) - 1 do
        local ok, corpo_vivo = pcall(function() return raio_r:call("getContactCollidable", i):call("get_GameObject"):call("getComponent(System.Type)", T_CC) ~= nil end)
        if not ok then -- nao deu para saber de quem e: colado no inimigo e ele mesmo
            local p = raio_r:call("getContactPoint", i):get_field("Position")
            corpo_vivo = (p.x - x) ^ 2 + (p.z - z) ^ 2 < 0.45 ^ 2
        end
        if not corpo_vivo then return true end
    end
    return false
end
-- em volta do inimigo: do lado por onde ele passa, atras, e onde ele termina. Com folga para o corpo dele
local ESPACO = { { -0.75, -0.1 }, { -0.1, 0.95 }, { 0.5, 0.9 } }
local function cabe(corpo, o, atras)
    if not coop_chao then return false, "sem como medir o chao" end
    for i = atras and 2 or 1, #ESPACO do
        local x, z = no_mundo(o, ESPACO[i][1], ESPACO[i][2])
        local h = coop_chao(x, o.y, z, 1.0)
        if not h then return false, h == nil and "sem chao em volta" or "chao nao medido" end
        if math.abs(h - o.y) > 0.4 then return false, string.format("chao %.1f m diferente em volta", h - o.y) end
        if parede(corpo, o.x, o.y + 1.0, o.z, x, z) then return false, "parede em volta" end
    end
    return true
end

-- ===== o lado do inimigo: igual aqui e no jogo dos outros =====
-- p = { id, c, ca, go, ga, tr, mot, lay, o = { x, y, z, th }, yaw0, em, orig, matou, largou }
local function vazio(n) return n ~= nil and n & 0xFFFFFFFF == 0xFFFFFFFF end
local function comecar_inimigo(p, f)
    if coop_rastro then coop_rastro("quebra de pescoco comecou em " .. tostring(p.id), true) end
    p.lay = p.mot:call("getLayer", 0)
    p.orig = { p.lay:call("get_MotionBankID"), p.lay:call("get_MotionID"), p.lay:call("get_Frame") or 0 }
    if p.orig[1] == B_INI then p.orig = nos[p.ga] and nos[p.ga].ult end
    trocar(p.lay, B_INI, MOV, f, 10)
    p.em, p.posto_em, p.refiz = os.clock(), quadro, 0
end
local function inimigo_ok(p) -- ainda e o mesmo corpo, neste jogo?
    local ok, r = pcall(function()
        local c = por_codigo(p.id)
        local go = c and c:call("get_BodyGameObject")
        return go and go:get_address() == p.ga and vivo(p.go)
    end)
    return ok and r == true
end
local function mandar_nele(p) -- morrendo aqui: o resto do mod nao poe outra queda por cima desta
    local _, s = por_codigo(p.id)
    if s then s.queda_ok, s.queda_mot = true, { B_INI, MOV } end
end
local function tocar_inimigo(p, f) -- antes da animacao do quadro. Devolve false quando a morte do jogo assumiu
    if p.largou then return false end
    local b, m = p.lay:call("get_MotionBankID"), p.lay:call("get_MotionID")
    local morto = vida_de(p.c) <= 0
    local _, s = por_codigo(p.id)
    if morto and f >= TORCEU then mandar_nele(p) end
    if vazio(b) or vazio(m) or morto and b == 1002 then p.largou = true; return false end -- corpo mole: daqui em diante e do jogo
    if b ~= B_INI or m ~= MOV then
        if quadro - p.posto_em < 1 then return true end -- o pedido deste quadro so aparece no proximo
        if not morto and segura_mim(p.c, s, true) then p.largou, p.agarrou = true, true; return false end -- v120: ele me agarrou: daqui em diante e do jogo
        if p.refiz >= (morto and 12 or 40) then p.largou = morto or nil; return not morto end
        p.refiz, p.posto_em = p.refiz + 1, quadro
        if not pronto_no(p.go) then p.largou = true; return false end -- o jogo refez as listas dele: tocar o que nao esta la fecha o jogo
        trocar(p.lay, B_INI, MOV, math.min(f, FIM_INI), 3)
    elseif quadro - p.posto_em >= 1 then
        local q = p.lay:call("get_Frame") or f
        if math.abs(q - f) > 3 and f < FIM_INI then p.lay:call("set_Frame", math.min(f, FIM_INI) + 0.0) end
    end
    return true
end
local function lugar_inimigo(p, f)
    if p.largou then return end
    local x, z, a = no_quadro(INI, f)
    x, z = no_mundo(p.o, x, z)
    local alvo = p.o.th + math.rad(a)
    local w = suave((os.clock() - p.em) / VIRA)
    por_no_lugar(p.tr, x + p.dx * (1 - w), z + p.dz * (1 - w), alvo + volta(p.yaw0 - alvo) * (1 - w))
end
-- v120: o jogo interrompeu (agarrao, dano, cena). O movimento que ele pediu so aparece no quadro seguinte, ou depois: devolver a animacao de antes
-- nessa hora apagava o pedido, e o HUNK ficava agarrado com a animacao da quebra. Agora espera, e so devolve se a quebra sobrou sozinha no corpo.
local devolver = {} -- { go = corpo, lay, banco = o da quebra, orig, q = quadro, em = hora, c = o inimigo, id, meu = e o meu corpo }
local function devolver_depois(d) d.q, d.em = quadro + 3, os.clock(); devolver[#devolver + 1] = d end
local function conferir_devolver(agora)
    for i = #devolver, 1, -1 do
        local d = devolver[i]
        local outra = d.meu and H ~= nil or not d.meu and em_uso(d.go:get_address())
        if outra or not vivo(d.go) then table.remove(devolver, i)
        elseif quadro >= d.q then
            if d.lay:call("get_MotionBankID") ~= d.banco or d.c and vida_de(d.c) <= 0 then table.remove(devolver, i)
            else
                local _, s = por_codigo(d.id)
                local ctx, corpo = leon()
                local espera
                if d.meu then espera = corpo and corpo:get_address() == d.go:get_address() and not livre(ctx) else espera = num_agarrao(d.c, s) end
                if not espera or agora - d.em >= 1.5 then -- ainda agarrado ou em cena: o jogo e que manda
                    table.remove(devolver, i)
                    trocar(d.lay, d.orig[1], d.orig[2], d.orig[3], 10)
                end
            end
        end
    end
end
local function soltar_inimigo(p, jogo) -- devolve o inimigo para o jogo. jogo = foi o jogo que interrompeu
    if p.largou or not inimigo_ok(p) then return end
    pcall(function()
        local _, s = por_codigo(p.id)
        if s and s.queda_mot and s.queda_mot[1] == B_INI then
            local ok, proc = pcall(function() return p.c:call("get_IsProcessedCharacterOnDead") end)
            if not (ok and proc == true) then s.queda_mot, s.vg, s.vg_ok = nil, nil, nil end -- a morte dele ainda nao terminou: o resto do mod volta a olhar
            if vida_de(p.c) > 0 then s.queda_ok = nil end
        end
        if vida_de(p.c) <= 0 or p.lay:call("get_MotionBankID") ~= B_INI then return end
        if p.orig and (jogo or segura_mim(p.c, s, true)) then devolver_depois({ go = p.go, lay = p.lay, banco = B_INI, orig = p.orig, c = p.c, id = p.id })
        elseif p.orig then trocar(p.lay, p.orig[1], p.orig[2], p.orig[3], 12) end
    end)
end

-- ===== o meu lado =====
coop_pescoco = nil -- para o coop_troca.lua: { w = quanto } enquanto as maos estao no inimigo, e nao na arma
local visto = nil  -- o golpe que o jogo esta fazendo: { id, q, t, usou, porque }. Cada golpe vira quebra no maximo uma vez
local numero, conta = 0, os.time() % 100000 * 10
local function pesos(h, quanto) -- camadas dos bracos e da mao: 0 enquanto dura, depois como o jogo tinha deixado
    if not h.pesos then
        h.pesos = {}
        for i = 1, 6 do pcall(function() h.pesos[i] = h.motor:call("getLayer", i):call("get_BlendRate") end) end
    end
    for i = 1, 6 do pcall(function() h.motor:call("getLayer", i):call("set_BlendRate", quanto * (h.pesos[i] or 1.0)) end) end
end
local function acerto_de(fim) -- em que quadro o golpe do jogo acerta: os dois do HUNK (97 e 187 quadros) e os do Leon (135 a 145)
    if fim and math.abs(fim - 97) < 2 then return 23 elseif fim and math.abs(fim - 187) < 2 then return 40 end
    return 55
end
local function matar(p) -- o golpe de verdade, pelo mesmo caminho de quando um parceiro mata
    p.matou = os.clock()
    if coop_inimigos_golpe_teste and corpo_pronto(p.go) then pcall(coop_inimigos_golpe_teste, p.id) end
end
local fica = nil -- { tr, x, z, a, ate, corpo }: o corpo segura o lugar enquanto a animacao mistura de volta
local function terminar(porque, corpo_foi, jogo)
    local h = H
    H, coop_pescoco = nil, nil
    if not h then return end
    if not corpo_foi then
        pcall(pesos, h, 1.0)
        pcall(function() -- o golpe que o jogo acha que esta tocando volta no fim dele, e o jogo segue a vida
            if jogo then devolver_depois({ go = h.corpo, lay = h.lay, banco = B_HUNK, orig = { h.orig[1], h.orig[2], math.max(h.orig[3], h.orig[4] - 8) }, meu = true })
            elseif h.lay:call("get_MotionBankID") == B_HUNK then trocar(h.lay, h.orig[1], h.orig[2], math.max(h.orig[3], h.orig[4] - 8), 10) end
        end)
    end
    if not corpo_foi and not jogo then
        local x, z, a = no_quadro(HUNK, h.f)
        x, z = no_mundo(h.p.o, x, z)
        fica = { tr = h.tr, x = x, z = z, a = h.p.o.th + math.rad(a), ate = os.clock() + 0.2, corpo = h.corpo }
    end
    local p = h.p
    if h.f >= TORCEU and not p.matou and not p.fim and inimigo_ok(p) then matar(p) end
    if p.matou and not p.largou and not p.fim then p.f, p.desde = h.f, os.clock(); cai = p -- ja morreu: termina de cair, mesmo com o HUNK interrompido
    elseif not p.fim then soltar_inimigo(p, jogo) end
    if h.marcado then cfg.usos = cfg.usos + 1; salvar(nil) end
    L(string.format("golpe %d: quebrou (inimigo a %.1f m%s%s), ate o quadro %.0f de 220 em %.1f s, %s%s, %s", h.id, h.d, h.jogo and ", o do jogo" or "", h.atras and ", por tras" or "",
        h.f, os.clock() - h.t, h.p.matou and "ele morreu" or "nao chegou no estalo", h.refiz > 0 and ", refeito " .. h.refiz .. " vezes" or "", porque or "fim"))
end
local function largar_visto() -- o golpe acabou sem virar quebra: diz por que
    local v = visto
    visto = nil
    if v and not v.usou then L(string.format("golpe %d (%.0f quadros): ficou o de sempre, %s", v.id, v.fim or 0, v.porque or "sem motivo")) end
end
local function dos_outros(id) for k, p in pairs(R) do if p.id == id then return k end end end
local function comecar(ctx, corpo, id, q, fim, agora)
    local motor = coop_mov_tem and coop_mov_tem(B_HUNK, MOV)
    if not motor then visto.porque = "o movimento dele ainda nao foi lido"; return end
    if not livre(ctx) then visto.porque = "cutscene, agarrao ou queda"; return end
    local tr = corpo:call("get_Transform")
    local a, porque = achar_alvo(ctx, tr)
    if not a then visto.porque = porque; return end -- sem ninguem no jeito: tenta de novo no quadro seguinte
    a.id = codigo_de(a.c)
    if not a.id then visto.porque = "inimigo que o mod ainda nao conhece"; return end
    if dos_outros(a.id) then visto.porque = "outro jogador ja esta com ele"; return end
    local j = tr:call("getJointByName", "root")
    local p = j and j:call("get_Position") or tr:call("get_Position")
    local dir = math.atan(a.x - p.x, a.z - p.z)
    local d = math.sqrt((a.x - p.x) ^ 2 + (a.z - p.z) ^ 2)
    -- de frente ou de lado: ele se vira para o HUNK, que da a volta. De costas: o HUNK ja chega por tras, e ninguem se vira
    local atras = math.abs(volta(a.yaw - dir)) < math.rad(75)
    local o = { x = a.x, y = a.y, z = a.z, th = atras and a.yaw - math.pi or dir }
    local ok, cp, pq = pcall(cabe, corpo, o, atras)
    if not ok then cp, pq = false, "erro ao medir o espaco: " .. tostring(cp):sub(1, 80) end
    if not cp then visto.porque = pq; return end
    local f = 0
    if atras then f = POR_TRAS
    elseif d < BRACO then -- ja perto: comeca do quadro em que o movimento esta a essa distancia
        while f < 24 do local x, z = no_quadro(HUNK, f); if math.sqrt(x * x + z * z) <= d then break end f = f + 1 end
    end
    a.mot = pronto_no(a.go)
    if not a.mot then visto.porque = "o movimento ainda nao foi lido nele"; return end
    if cfg.usos < 3 then salvar(true) end
    if coop_inimigos_segurar then coop_inimigos_segurar(a.id, 5) end
    local hx, hz = no_quadro(HUNK, f)
    hx, hz = no_mundo(o, hx, hz)
    local ix, iz = no_quadro(INI, f)
    ix, iz = no_mundo(o, ix, iz)
    a.o, a.yaw0, a.dx, a.dz = o, a.yaw, a.x - ix, a.z - iz
    comecar_inimigo(a, f)
    conta = conta + 1
    numero = conta
    H = { p = a, ga = a.ga, id = id, orig = { 1000, id, q, fim or 90 }, corpo = corpo, ca = corpo:get_address(), tr = tr, motor = motor, lay = motor:call("getLayer", 0), t = agora, f = f, f0 = f,
        visto_f = f, anda_em = agora, d = d, jogo = a.jogo, atras = atras, dx = p.x - hx, dz = p.z - hz, yaw0 = yaw(j and j:call("get_Rotation") or tr:call("get_Rotation")),
        posto_em = quadro, refiz = 0, marcado = cfg.usos < 3 }
    pcall(function() H.cc = corpo:call("getComponent(System.Type)", T_CC) end)
    trocar(H.lay, B_HUNK, MOV, f, 6)
    visto.usou = true
end
local function zerar(p) -- o golpe nao tirou tudo
    p.zerou = true
    pcall(function() p.c:call("get_HitPoint"):call("set_CurrentHitPoint", 0) end)
    pcall(function() p.go:call("getComponent(System.Type)", sdk.typeof("chainsaw.HitController")):call("checkKill", 0) end)
end
local function meu_quadro(agora) -- uma vez por quadro, antes do comportamento
    local quem = coop_troca_montado and coop_troca_montado()
    local ctx, corpo = leon()
    if H and (not corpo or corpo:get_address() ~= H.ca or not vivo(H.corpo)) then terminar("o corpo do HUNK trocou", true) end
    if quem ~= "hunk" or not cfg.ligado then
        if H then terminar("trocou de personagem ou desligou") end
        visto = nil
        return nil
    end
    if not ctx or not corpo then return nil end
    local eu = corpo:call("get_Transform"):call("get_Position")
    local id, q, fim = nil, 0, nil
    if coop_mov_golpe then local de, i, a, b = coop_mov_golpe(); if de == "hunk" and i >= 900 and i <= 907 then id, q, fim = i, a, b end end
    if not H then
        if visto and (not id or id ~= visto.id or q < visto.q - 2) then largar_visto() end
        if id and not visto then visto = { id = id, fim = fim, q = q, t = agora } end
        if visto then visto.q = q end
        if id and not visto.usou and agora - visto.t < JANELA and acerto_de(fim) - q >= 3 then comecar(ctx, corpo, id, q, fim, agora) end
        return eu
    end
    local h, p = H, H.p
    if not livre(ctx) then terminar("cutscene, agarrao ou queda", nil, true); return eu end
    if agora - h.t > MAXIMO then terminar("tempo maximo"); return eu end
    if not inimigo_ok(p) then
        p.fim = true
        if h.f < TORCEU then terminar("o inimigo saiu"); return eu end
    end
    if p.fim then return eu end
    local v = vida_de(p.c)
    if v <= 0 and not p.matou then
        if h.f < TORCEU then terminar("outro matou antes"); return eu end
        p.matou = agora
    end
    if h.f < TORCEU then
        local k = dos_outros(p.id)
        if k and k < (coop_eu_slot or 1) then terminar("outro jogador pegou primeiro"); return eu end
    end
    if h.f >= MATA and not p.matou then matar(p)
    elseif p.matou and not p.zerou and v > 0 and agora - p.matou > 0.1 then zerar(p) end
    return eu
end
local function minha_animacao(agora) -- antes da animacao do quadro
    local h = H
    if not h then return end
    local ctx, corpo = leon()
    if not corpo or corpo:get_address() ~= h.ca then return end -- a troca de corpo e vista no comeco do quadro que vem
    if agarrado(ctx) then terminar("agarrado neste quadro", nil, true); return end -- v120: o agarrao comecou depois da conferencia do comeco do quadro
    local b, m = h.lay:call("get_MotionBankID"), h.lay:call("get_MotionID")
    if b == B_HUNK and m == MOV then
        if quadro - h.posto_em >= 1 then h.f = math.max(h.f, math.min(h.lay:call("get_Frame") or h.f, 220)) end
        if h.f > h.visto_f + 0.01 then h.visto_f, h.anda_em = h.f, agora elseif agora - h.anda_em > PARADO then terminar("a animacao parou"); return end
        if h.f >= FIM_HUNK then terminar("inteira"); return end
    elseif quadro - h.posto_em >= 1 then
        if b == 5000 then terminar("levou dano", nil, true); return end
        -- v120: so insiste por cima do andar e dos golpes do Leon (banco 1000). Qualquer outro e coisa do jogo que nao pode ser cortada: um agarrao
        -- que ainda nao se anunciou, um botao na hora certa, uma escada
        if b ~= 1000 and not vazio(b) then terminar("o jogo comecou outra animacao (" .. b .. "/" .. m .. ")", nil, true); return end
        if h.f >= 195 then terminar("inteira, o jogo seguiu"); return end
        if h.refiz >= 6 then terminar("o jogo insistiu em outra animacao (" .. b .. "/" .. m .. ")"); return end
        h.refiz, h.posto_em = h.refiz + 1, quadro
        if h.motor:call(TEM, B_HUNK, MOV, info) ~= true then terminar("o movimento dele saiu do corpo", nil, true); return end
        trocar(h.lay, B_HUNK, MOV, h.f + 1, 3)
    end
    pesos(h, 0.0)
    local w = math.min(1, (agora - h.t) / 0.15)
    if h.f > 185 then w = math.max(0, 1 - (h.f - 185) / 25) end
    coop_pescoco = { w = w }
    if not h.p.fim then tocar_inimigo(h.p, h.f) end
end
local function meus_lugares()
    local h = H
    if fica and (h or os.clock() > fica.ate or not vivo(fica.corpo)) then fica = nil end
    if fica then por_no_lugar(fica.tr, fica.x, fica.z, fica.a) end
    if not h then return end
    local x, z, a = no_quadro(HUNK, h.f)
    x, z = no_mundo(h.p.o, x, z)
    local w = suave((os.clock() - h.t) / CHEGA)
    local alvo = h.p.o.th + math.rad(a)
    por_no_lugar(h.tr, x + h.dx * (1 - w), z + h.dz * (1 - w), alvo + volta(h.yaw0 - alvo) * (1 - w))
    if h.cc then pcall(function() h.cc:call("warp") end) end
    if not h.p.fim then lugar_inimigo(h.p, h.f) end
end

local function resto_da_queda(agora, fase)
    local p = cai
    if not p then return end
    local f = p.f + (agora - p.desde) * 60
    if not inimigo_ok(p) then cai = nil; return end
    if fase == "anima" then
        if f >= FIM_INI or not tocar_inimigo(p, f) then soltar_inimigo(p); cai = nil end
    else lugar_inimigo(p, f) end
end

-- ===== os outros =====
-- pacote: qp = { 0 } = estou com o HUNK; { n, codigo do inimigo, x, y, z, giro, quadro } = quebrando. Vale nas versoes de 2 e de 4
local function r3(v) return math.floor(v * 1000 + 0.5) / 1000 end
coop_extras = coop_extras or {}
coop_extras.qp = function()
    if H and not H.p.fim then local p, o = H.p, H.p.o; return { numero, p.id, r3(o.x), r3(o.y), r3(o.z), r3(volta(o.th)), math.floor(H.f) } end
    if cfg.ligado and coop_troca_montado and coop_troca_montado() == "hunk" then return { 0 } end
end
local vistos, visto2 = {}, nil
local function novos(f)
    if coop_novos then coop_novos(vistos, f); return end
    if not coop_ler_remoto then return end
    local r = coop_ler_remoto()
    if r and (coop_remoto_seq or 0) ~= visto2 then visto2 = coop_remoto_seq; f(2, r) end
end
local feito = {} -- jogador -> numero da ultima quebra dele que ja acabou aqui
local function soltar_dele(k, porque)
    local p = R[k]
    R[k] = nil
    if not p then return end
    feito[k] = p.n
    if porque ~= "sem corpo" then soltar_inimigo(p) end
    L(string.format("quebra do P%d: ate o quadro %.0f, %s", k, p.f, porque))
end
local function receber(k, r, agora)
    local q = type(r) == "table" and r.qp
    if type(q) ~= "table" then deles[k] = nil; return end
    deles[k] = { x = tonumber(r.x), z = tonumber(r.z), em = agora }
    local n, p = tonumber(q[1]) or 0, R[k]
    -- parou antes do estalo. Uma mensagem velha pode chegar fora de ordem: so vale se a quebra nao aparece ha 0,2 s, ou se ja e outra
    if p and p.n ~= n and p.f < TORCEU and (n ~= 0 or agora - p.chegou > 0.2) then soltar_dele(k, "ele parou"); p = nil end
    if n == 0 or type(q[2]) ~= "string" then return end
    ativos[q[2]] = agora
    if feito[k] == n then return end
    for i = 3, 7 do if type(q[i]) ~= "number" or q[i] ~= q[i] then return end end
    if p then
        if p.n == n then p.chegou = agora; local f = q[7]; if math.abs(f - (p.f1 + (agora - p.em1) * 60)) > 6 then p.f1, p.em1 = f, agora end end
        return
    end
    local c = por_codigo(q[2])
    local go = c and c:call("get_BodyGameObject")
    if not go or not comum(c) or vida_de(c) <= 0 or not corpo_pronto(go) then return end
    if H and H.p.id == q[2] and k > (coop_eu_slot or 1) then return end -- os dois no mesmo: fica com o de numero menor
    local tr = go:call("get_Transform")
    local j = tr:call("getJointByName", "root")
    local jp = j and j:call("get_Position") or tr:call("get_Position")
    if (jp.x - q[3]) ^ 2 + (jp.z - q[5]) ^ 2 > 9 then return end -- em outro lugar neste jogo: a posicao vem pelo caminho de sempre
    local mot = pronto_no(go)
    if not mot then return end
    local _, s = por_codigo(q[2])
    if segura_mim(c, s) then return end -- v120: aqui ele esta me segurando: o par do jogo termina primeiro. A morte chega pelo caminho de sempre e me solta
    p = { n = n, id = q[2], c = c, go = go, ga = go:get_address(), tr = tr, mot = mot, o = { x = q[3], y = q[4], z = q[5], th = q[6] }, f = q[7], f1 = q[7], em1 = agora, chegou = agora,
        yaw0 = yaw(j and j:call("get_Rotation") or tr:call("get_Rotation")) }
    local x, z = no_quadro(INI, p.f)
    x, z = no_mundo(p.o, x, z)
    p.dx, p.dz = jp.x - x, jp.z - z
    comecar_inimigo(p, p.f)
    R[k] = p
end
local function quadros_deles(agora, fase)
    for k, p in pairs(R) do
        local ok, e = pcall(function()
            if not inimigo_ok(p) then soltar_dele(k, "sem corpo"); return end
            p.f = math.max(p.f, p.f1 + (agora - p.em1) * 60)
            if fase == "anima" then
                if p.f < TORCEU and agora - p.chegou > 0.7 then soltar_dele(k, "as mensagens pararam"); return end
                if p.f >= FIM_INI then soltar_dele(k, vida_de(p.c) > 0 and "a morte nao chegou" or "inteira"); return end
                if not tocar_inimigo(p, p.f) then soltar_dele(k, p.agarrou and "ele me agarrou" or "a morte do jogo assumiu") end
            else lugar_inimigo(p, p.f) end
        end)
        if not ok then L("quebra do P" .. k .. ": " .. tostring(e):sub(1, 120)); R[k] = nil; feito[k] = p.n end
    end
end

-- ===== a cada quadro =====
local parou = nil -- erro: nao tenta mais neste jogo
local function seguro(f, ...)
    local ok, e = pcall(f, ...)
    if ok then return e end
    L("erro: " .. tostring(e):sub(1, 160))
    parou = "erro"
    pcall(terminar, "erro")
    if cai then pcall(soltar_inimigo, cai) end
    H, coop_pescoco, cai = nil, nil, nil
    for k in pairs(R) do pcall(soltar_dele, k, "erro") end
    salvar(nil)
end
local aquece_em = 0
re.on_pre_application_entry("UpdateBehavior", function()
    if parou then return end
    quadro = quadro + 1
    local agora = os.clock()
    seguro(function()
        local eu = meu_quadro(agora)
        novos(function(k, r) receber(k, r, agora) end)
        -- antes de o resto do mod escolher uma queda para quem o parceiro acabou de matar
        for _, p in pairs(R) do if p.f >= TORCEU and not p.largou then mandar_nele(p) end end
        if agora - aquece_em > 0.25 or agora < aquece_em then
            aquece_em = agora
            if marca and marca > 0 and agora - marca > 2 and not H then marca = 0; salvar(nil) end
            if (eu or next(deles) or next(nos)) and not motivo then aquecer(eu, agora) end -- fechou da ultima vez: nem os bancos entram
            if not next(deles) then ativos = {} end
        end
    end)
end)
re.on_pre_application_entry("UpdateMotion", function()
    if parou or not (H or cai or fica or #devolver > 0 or next(R)) then return end
    local agora = os.clock()
    seguro(function()
        minha_animacao(agora)
        conferir_devolver(agora)
        resto_da_queda(agora, "anima")
        quadros_deles(agora, "anima")
    end)
end)
re.on_pre_application_entry("LateUpdateBehavior", function()
    if parou or not (H or cai or fica or next(R)) then return end
    local agora = os.clock()
    seguro(function() meus_lugares(); resto_da_queda(agora, "lugar"); quadros_deles(agora, "lugar") end)
end)
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() -- save carregado: os corpos de antes nao existem mais
    if H and H.marcado then salvar(nil) end
    H, coop_pescoco, visto, cai, fica, devolver, R, deles, ativos = nil, nil, nil, nil, nil, {}, {}, {}, {}
    for a, n in pairs(nos) do soltos[#soltos + 1] = n.b; nos[a] = nil end
end
if re.on_script_reset then re.on_script_reset(function()
    local usados = {}
    for a, n in pairs(nos) do
        local ok, b = pcall(function() return n.mot:call("getLayer", 0):call("get_MotionBankID") end)
        usados[a] = em_uso(a) or not ok or b == B_INI -- tocando agora: o banco fica no corpo, e vai embora com ele
    end
    if H then terminar("reset") end
    if cai then soltar_inimigo(cai); cai = nil end
    for k in pairs(R) do soltar_dele(k, "reset") end
    for a in pairs(nos) do if not usados[a] then tirar_banco(a) end end
end) end
function coop_pescoco_estado() return { H = H, R = R, cai = cai, nos = nos, soltos = soltos, parou = parou, cfg = cfg } end -- para teste

-- ===== menu: no cartao "Seu personagem", so com o HUNK =====
function coop_pescoco_menu(U)
    local m, v = U.chave("pescoco", TR("Quebrar pescoço", "Neck break"),
        TR("De perto, num inimigo comum de pé, o golpe do HUNK vira a quebra de pescoço dele.", "Up close, on a common enemy that's standing, HUNK's melee becomes his neck break."), cfg.ligado)
    if m then cfg.ligado, motivo = v, nil; if v then cfg.usos = 0 end; salvar(nil) end
    if motivo then U.info(TR("Desligado porque o jogo fechou na última vez em que isto estava em uso.", "Turned off because the game closed the last time this was in use."), U.AMARELO)
    elseif cfg.ligado and (parou or arquivo == false) then U.info(TR("Não funciona neste jogo: fica o golpe de sempre.", "Doesn't work in this game: the usual strike stays."), U.AMARELO) end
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
