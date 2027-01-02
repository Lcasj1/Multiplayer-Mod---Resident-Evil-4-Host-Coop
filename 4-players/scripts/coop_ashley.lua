-- RE4 Coop v115: uma Ashley so, a mesma para todos, e qualquer um manda nela.
-- Ate a v114 cada jogo tinha a Ashley dele: cada um via ela num lugar, e a ordem de um nao valia para o outro.
--
-- Um jogador por vez e o GUIA. No jogo dele a Ashley e a de verdade (a inteligencia do proprio jogo, atras do Leon dele). Nos outros ela
-- continua viva por dentro, mas o lugar, a direcao e a pose que aparecem sao os do jogo do guia, do mesmo jeito que o boneco dos parceiros.
--   * mandou nela (ficar perto / se afastar): voce vira o guia e ela vai com voce. O modo (perto ou afastada) passa a valer para todos;
--   * usou ela aqui (ajudar a subir, alavanca, esconder no armario, levantar do chao) ou um inimigo agarrou ela aqui: este jogo vira o
--     guia enquanto durar, porque e nele que a cena dos dois acontece;
--   * o guia saiu, pausou, entrou numa cutscene ou esta sem ela: o jogador mais perto dela assume, e devolve quando ele volta;
--   * caida: caiu em um, caiu em todos; qualquer um levanta. Depois da queda ela fica 2,5 s sem levar dano, para o mesmo golpe, que chega
--     um pouco depois no jogo do outro, nao contar como o segundo (que mata);
--   * levada: os outros veem ela no ombro do inimigo. Tiro de qualquer um em quem esta levando faz ele soltar;
--   * longe: nao tem limite, ela fica com quem chamou por ultimo. Quem esta a mais de 80 m (ou onde a area dela nao esta carregada) nao ve
--     nenhuma. A daquele jogo continua atras do Leon dele, escondida, sem levar dano e sem falar: e ela que deixa abrir as portas e subidas
--     que esperam a Ashley, entao ninguem fica preso. Chamou de longe, ou usou ela numa acao: ela aparece com ele e some de onde estava;
--   * usou ela sem ter chamado (uma subida, uma alavanca): quando ela termina e volta para o lado dele, volta para quem chamou por ultimo;
--   * capitulos diferentes: cada um com a sua, ate os dois estarem no mesmo.
-- Morta ou levada embora = game over, que o coop_reviver.lua ja passa para todos.
-- Na parte em que se joga com a Ashley este script nao faz nada: la e uma para cada jogador.
--
-- No pacote: ab = { v versao, o e d = posse (numero e jogador), a = 1 pode ser guia, n = nivel (0 livre, 1 ocupada, 2 agarrada), m e mt =
--   ordem (numero e tipo), q e l = quedas e levantadas, ds = distancia do meu Leon ate ela, e = pedidos,
--   cp = capitulo, de = para quem ela volta quando terminar de ajudar aqui,
--   so do guia: p lugar, r direcao, j juntas x1000, jp lugar das 4 primeiras juntas em mm, c = 1 em cima de barco, elevador ou vagao }
--   abo = opcao de quem hospeda
local jogador_eu = coop_eu or function() local cm = sdk.get_managed_singleton("chainsaw.CharacterManager"); return cm and cm:call("getPlayerContextRef") or nil end -- v120: coop_0_pecas.lua
local VERSAO, KIND, KIND_JOGAVEL = 2, 200030, 110000
local LONGE, PERTO, CALADO, GRACA = 80, 65, 1.5, 2.5
local TRAZ = 25 -- veio de mais longe que isto: aparece perto de quem chamou, em vez de atravessar o mapa andando
local cfg = { ligado = true }
pcall(function() local c = json.load_file("coop/ashley.json"); if type(c) == "table" and c.ligado ~= nil then cfg.ligado = c.ligado == true end end)

local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 200 then table.remove(linhas, 21) end
    if coop_log_gravar then coop_log_gravar("coop/ashley_log.json", linhas) end
end
local erros = 0
local function tentar(onde, f, ...)
    local ok, a = pcall(f, ...)
    if ok then return a end
    erros = erros + 1
    if erros <= 12 then L("erro em " .. onde .. ": " .. tostring(a):sub(1, 200)) end
end
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local function unico(n) return sdk.get_managed_singleton(n) end
-- O mesmo arquivo nas versoes de 2 e de 4 jogadores. Na de 2 so ha um parceiro (coop_ler_remoto): quem hospeda e o 1, quem entrou e o 2.
local modo2, modo2_em = "parado", -10
local function sessao()
    if coop_novos then return coop_sessao and coop_sessao() or "parado" end
    if os.clock() - modo2_em > 1 then
        modo2_em = os.clock()
        pcall(function() modo2 = (json.load_file("coop/status.json") or {}).modo or "parado" end)
    end
    return modo2
end
local function eu_n()
    if coop_novos then return coop_eu_slot or 1 end
    return sessao() == "entrar" and 2 or 1
end
local visto2, eu2 = nil, nil
local function novos(vistos, f)
    if coop_novos then coop_novos(vistos, f); return end
    if not coop_ler_remoto then return end
    local r = coop_ler_remoto()
    if r and (coop_remoto_seq or 0) ~= visto2 then visto2 = coop_remoto_seq; f(3 - eu_n(), r) end
end
local function do_host()
    if coop_novos then return coop_do_host and coop_do_host(3) end
    local r = coop_ler_remoto and coop_ler_remoto()
    if eu_n() == 2 and r and coop_remoto_chegou and os.clock() - coop_remoto_chegou < 3 then return r end
end
-- pedidos numerados que o outro repete por 2 s: cada um vale uma vez
local function eventos(ultimo, k, lista, f)
    if coop_eventos then coop_eventos(ultimo, k, lista, f); return end
    if type(lista) ~= "table" or #lista == 0 then return end
    local maior = type(lista[#lista]) == "table" and tonumber(lista[#lista][1]) or 0
    if not ultimo[k] or maior < ultimo[k] then ultimo[k] = 0 end
    for _, ev in ipairs(lista) do
        if type(ev) == "table" and type(ev[1]) == "number" and ev[1] > ultimo[k] then ultimo[k] = ev[1]; f(ev) end
    end
end
local function nome_de(k)
    if coop_nome_de then return coop_nome_de(k) end
    if coop_nome_dele and #coop_nome_dele > 0 then return coop_nome_dele end
    return (coop_tr and coop_tr("Jogador ", "Player ") or "Jogador ") .. k
end
local function perg(o, m) -- pergunta de sim ou nao que pode faltar nesta versao do jogo
    local ok, v = pcall(function() return o:call(m) end)
    return ok and v == true
end

-- ===== a Ashley deste jogo =====
local JUNTAS = { "root", "Null_Offset", "COG", "Hip", "Spine_0", "Spine_1", "Spine_2", "Spine_3", "Neck_0", "Neck_1", "Head",
    "L_Shoulder", "L_UpperArm", "L_Forearm", "L_Hand", "R_Shoulder", "R_UpperArm", "R_Forearm", "R_Hand",
    "L_Thigh", "L_Shin", "L_Foot", "L_Toe", "R_Thigh", "R_Shin", "R_Foot", "R_Toe" }
local COM_LUGAR = { root = true, Null_Offset = true, COG = true, Hip = true }
local J_gr, J_sr, J_gp, J_sp
pcall(function()
    local t = sdk.find_type_definition("via.Joint")
    J_gr, J_sr = t:get_method("get_LocalRotation"), t:get_method("set_LocalRotation")
    J_gp, J_sp = t:get_method("get_LocalPosition"), t:get_method("set_LocalPosition")
end)
local A = nil -- { c contexto, h cabeca, b corpo, ba, tr, js = { { junta, com lugar } }, drv, desde }
local frame, fora, meu = 0, "esperando", nil -- fora = por que este jogo nao pode ser guia agora; meu = lugar do meu Leon
local lo = { n = 0 } -- o que acontece com ela AQUI: n nivel, solta (escada, pulo), veic, caida, levada, resgate
local cena, pausa, cap = false, false, nil -- cap = capitulo deste jogo

-- ===== o que vale para todos =====
local P -- o = numero da posse, d = quem e o guia, m / mt = ordem, q / l = quedas e levantadas
local R -- por jogador: { o que ele mandou por ultimo, em }
local buf -- por jogador: amostras do lugar e da pose
local cl -- por jogador: { off, jit }
local vistos, ult_ev = {}, {}
local V -- o que este script esta fazendo com a daqui
local function zerar()
    P = { o = 0, d = 0, m = 0, mt = nil, q = 0, l = 0 }
    R, buf, cl = {}, { {}, {}, {}, {} }, {}
    V = { ouvi = os.clock(), ex = 0, ey = 0, ez = 0 }
end
zerar()
local meus_ev, n_ev = {}, 0
local function pedir(tipo)
    n_ev = math.max(n_ev + 1, (os.time() % 100000) * 100)
    meus_ev[#meus_ev + 1] = { n_ev, tipo, em = os.clock() }
end

local function valendo()
    if sessao() == "entrar" then
        local r = do_host()
        return r ~= nil and r.abo == 1
    end
    return cfg.ligado
end
local function ativo(k, agora) return R[k] ~= nil and agora - R[k].em < CALADO and R[k].a == 1 and not R[k].outro end -- outro = noutro capitulo
local function guia_ativo(agora)
    if P.d == 0 then return false end
    if P.d == eu_n() then return fora == nil end
    return ativo(P.d, agora)
end
local function nivel_do_guia() if P.d == eu_n() then return lo.n end return R[P.d] and R[P.d].n or 0 end
local function tomar(porque)
    V.de = nil
    P.o, P.d = P.o + 1, eu_n()
    V.guia_em = os.clock()
    L("agora ela esta comigo (" .. porque .. ") posse " .. P.o)
end

-- ===== esconder a daqui, e trazer ela para perto =====
local function pecas(go, l, nivel) -- o corpo e tudo que esta pendurado nele
    l[#l + 1] = go
    if nivel >= 4 then return l end
    local f = go:call("get_Transform"):call("get_Child")
    while f and #l < 60 do
        local g = f:call("get_GameObject")
        if g then pecas(g, l, nivel + 1) end
        f = f:call("get_Next")
    end
    return l
end
local function aparecer()
    if not A or not A.oc then return end
    for _, g in ipairs(A.oc) do pcall(function() g:call("set_DrawSelf", true) end) end
    A.oc, A.oc_l, A.oc_t = nil, nil, nil
end
local function esconder() -- todo quadro: o jogo pode ligar uma peca de novo
    if not A.oc then A.oc, A.oc_l = {}, {} end
    if not A.oc_t or frame - A.oc_t > 20 then A.oc_t, A.oc_l = frame, pecas(A.go, {}, 0) end
    for _, g in ipairs(A.oc_l) do
        if g:call("get_DrawSelf") == true then
            g:call("set_DrawSelf", false)
            local ja = false
            for _, x in ipairs(A.oc) do if x == g or x:get_address() == g:get_address() then ja = true; break end end
            if not ja then A.oc[#A.oc + 1] = g end
        end
    end
end
local rastro = {} -- por onde o meu Leon andou: chao certo para ela aparecer
local function dist(p, x, y, z) return math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2) end
local function guardar_rastro()
    if not meu then return end
    local u = rastro[#rastro]
    local d = u and dist(meu, u.x, u.y, u.z) or 1
    if d > 5 then
        rastro = {}
        if d > TRAZ then V.saltou = os.clock() end -- puxado por outro jogador (F5), ou trocou de lugar de uma vez
    end
    if d < 0.5 then return end
    rastro[#rastro + 1] = { x = meu.x, y = meu.y, z = meu.z }
    if #rastro > 30 then table.remove(rastro, 1) end
end
local function trazer(agora) -- so se o corpo dela estiver longe do meu Leon
    if not meu then return end
    local p = V.w and { x = V.w[1], y = V.w[2], z = V.w[3] } or A.tr:call("get_Position")
    if dist(meu, p.x, p.y, p.z) <= TRAZ then return end
    local x, y, z = meu.x, meu.y, meu.z
    for i = #rastro, 1, -1 do
        local c = rastro[i]
        local d = dist(meu, c.x, c.y, c.z)
        if d > 6 or math.abs(c.y - meu.y) > 1.5 then break end
        if d >= 1.3 and not (coop_chao and coop_chao(c.x, c.y, c.z, 1.5) == nil) then x, y, z = c.x, c.y, c.z; break end
    end
    V.w, V.segue, V.lev = nil, nil, agora
    A.c:call("setTransform(via.vec3, via.Quaternion)", Vector3f.new(x, y, z), A.tr:call("get_Rotation"))
    L("ela veio para perto do meu Leon")
end

local function largar_corpo() -- corpo novo ou script parado: o que foi ligado no corpo antigo some com ele
    V.inv, V.permite, V.ataque, V.segue, V.w, V.oculta = nil, nil, nil, nil, nil, nil
end
local function ler_corpo(agora)
    local cm = unico("chainsaw.CharacterManager")
    local eu = jogador_eu()
    meu = nil
    if not eu then A = nil; return "sem Leon" end
    if eu:call("get_KindID") == KIND_JOGAVEL then A = nil; return "jogando com ela" end
    meu = eu:call("get_Position")
    local c = cm:call("getPartnerContextRef")
    if not c or c:call("get_KindID") ~= KIND then A = nil; return "sem ela" end
    local go = c:call("get_BodyGameObject")
    if not go then A = nil; return "sem corpo" end
    local ca, ba = c:get_address(), go:get_address()
    if not A or A.ca ~= ca or A.ba ~= ba then
        aparecer()
        A = { c = c, ca = ca, ba = ba, go = go, desde = agora }
        largar_corpo()
        if P.q > P.l then P.l = P.q end -- corpo novo dela: em pe para todos
        lo = { n = 0 }
    end
    if agora - A.desde < 1 then return "carregando" end
    if not A.tr then
        A.h, A.b = c:call("get_HeadUpdater"), c:get_field("_BodyUpdater")
        if not A.h or not A.b then return "carregando" end
        A.drv = A.h:call("get_CautionWaitDriver")
        A.tr = go:call("get_Transform")
        A.js = {}
        for _, n in ipairs(JUNTAS) do
            local j = A.tr:call("getJointByName", n)
            if j then A.js[#A.js + 1] = { j, COM_LUGAR[n] == true } end
        end
        L("Ashley aqui, " .. #A.js .. " juntas")
    end
    if cm:call("get_RequestedGameOver") == true then return "game over" end
    if cena then return "cutscene" end
    if pausa then return "pausa" end
    return nil
end

-- o que ela esta fazendo aqui. "mao" = foi por causa deste jogo (o meu Leon ou um inimigo daqui), e por isso este jogo tem de ser o guia
local MAO = { "get_IsUseHandleGimmick", "get_IsUseHidingGimmick", "get_IsUsePuzzleChairGimmick", "get_IsIronBallCrane", "get_IsCatchLegHoldTrap",
    "get_IsRescueFromLegHoldTrap", "get_IsCautionWait_Rescue" }
local SOLTA = { "get_IsLadder", "get_IsTerrainAction" }
local VEICULO = { "get_IsMoveGimmickRide", "get_IsBoat" }
local function algum(c, l) for _, m in ipairs(l) do if perg(c, m) then return m end end end
local function ler_estado()
    local c = A.c
    local n, porque = 0, algum(c, MAO)
    lo.seguindo = false
    if not porque and perg(A.h, "get_IsJacked") then porque = "em dupla" end
    if not porque then
        local ex = A.h:call("get_ExecuteAction")
        local tipo = ex and ex:call("get_Type")
        lo.seguindo = tipo == 2 or tipo == 6 or tipo == 7 -- andando atras do Leon, ou esperando na luta
        if ex and (ex:call("get_RequesterType") == 3 or ex:call("get_Type") == 42) then porque = "acao com ela" end
    end
    if porque then n = 1 end
    lo.levada = perg(c, "get_IsKidnapped")
    if lo.levada then n, porque = 2, "agarrada" end
    if n > lo.n then L("aqui: " .. porque) end
    lo.n, lo.porque = n, porque
    lo.solta, lo.veic = algum(c, SOLTA) ~= nil, algum(c, VEICULO) ~= nil
    lo.resgate = A.drv ~= nil and A.drv:call("get_NowRescueState") ~= 0
    lo.tipo = c:call("get_CurrentPositioningType")
end

-- ===== o que chega =====
local function menor(a, b) return a < b and a or b end
local function chegou(k, r)
    local x, agora = r.ab, os.clock()
    if type(x) ~= "table" or x.v ~= VERSAO then R[k] = nil; return end
    x.em = agora
    x.outro = cap ~= nil and x.cp ~= nil and x.cp ~= cap or nil
    R[k] = x
    if x.p == nil then buf[k] = {} end -- nao e mais o guia: o que ele mandou antes nao vale
    if x.outro then buf[k] = {}; return end -- noutro capitulo a historia e outra: la ela e outra
    local o, d = tonumber(x.o) or 0, tonumber(x.d) or 0
    if o > P.o or (o == P.o and d > 0 and (P.d == 0 or d < P.d)) then
        if P.d == eu_n() and d ~= P.d then L("ela agora esta com o P" .. d .. " (posse " .. o .. ")") end
        P.o, P.d = o, d
    end
    local m = tonumber(x.m) or 0
    if m > P.m or (m == P.m and k == P.d and x.mt ~= nil) then P.m, P.mt = m, x.mt end
    P.q, P.l = math.max(P.q, tonumber(x.q) or 0), math.max(P.l, tonumber(x.l) or 0)
    do
        eventos(ult_ev, k, x.e, function(ev)
            if ev[2] == "c" and P.d == eu_n() and A and A.tr and perg(A.h, "isUseGimmick") and perg(A.h, "get_IsGimmickCancelable") then
                A.h:call("set_IsGimmickCancelRequested", true)
                L("o P" .. k .. " chamou ela: larga o que esta fazendo")
            end
        end)
    end
    if type(x.p) ~= "table" or type(r.t) ~= "number" then return end
    local D = cl[k]
    local dif = agora - r.t
    if not D or math.abs(dif - D.off) > 2 then D = { off = dif, jit = 0.01 }; cl[k] = D; buf[k] = {} end
    D.jit = D.jit + (math.abs(dif - D.off) - D.jit) * 0.05
    if dif < D.off then D.off = dif else D.off = D.off + (dif - D.off) * 0.01 end
    local b = buf[k]
    if #b > 0 and r.t <= b[#b].t then return end
    b[#b + 1] = { t = r.t, p = x.p, r = x.r, j = x.j, jp = x.jp, c = x.c == 1 }
    while #b > 30 do table.remove(b, 1) end
end

local function nq(a, b, t) -- mistura de duas rotacoes { x, y, z, w }
    local s = a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4] < 0 and -1 or 1
    local x, y, z, w = a[1] + (b[1] * s - a[1]) * t, a[2] + (b[2] * s - a[2]) * t, a[3] + (b[3] * s - a[3]) * t, a[4] + (b[4] * s - a[4]) * t
    local n = math.sqrt(x * x + y * y + z * z + w * w)
    if n < 1e-6 then return b[1], b[2], b[3], b[4] end
    return x / n, y / n, z / n, w / n
end
-- as duas amostras em volta do momento mostrado, e quanto entre elas; depois da ultima, segue em frente ate 0,12 s
local function amostra(k, agora)
    local b, D = buf[k], cl[k]
    if not D or #b == 0 then return end
    local t = agora - D.off - math.max(0.05, menor(0.04 + 2.5 * D.jit, 0.25))
    for i = #b, 1, -1 do
        if b[i].t <= t then
            local a, z = b[i], b[i + 1]
            if z then
                local f = (t - a.t) / (z.t - a.t)
                if math.abs(z.p[1] - a.p[1]) + math.abs(z.p[2] - a.p[2]) + math.abs(z.p[3] - a.p[3]) > 3 then return z, z, 0, 0 end -- pulo dela la
                return a, z, f, 0
            end
            return a, b[i - 1], 0, menor(t - a.t, 0.12)
        end
    end
    return b[1], b[1], 0, 0
end
local function ponto(k, agora)
    local a, z, f, mais = amostra(k, agora)
    if not a then return end
    local x, y, w = a.p[1], a.p[2], a.p[3]
    if mais > 0 and z then
        local v = mais / (a.t - z.t)
        local dx, dy, dz = (a.p[1] - z.p[1]) * v, (a.p[2] - z.p[2]) * v, (a.p[3] - z.p[3]) * v
        if math.abs(dx) + math.abs(dy) + math.abs(dz) < 1.2 then x, y, w = x + dx, y + dy, w + dz end
        z = a
    elseif z then x, y, w = x + (z.p[1] - x) * f, y + (z.p[2] - y) * f, w + (z.p[3] - w) * f end
    return x, y, w, a, z or a, f
end

-- ===== seguir a do guia =====
local function posso_seguir(agora)
    return V.liga and A and A.tr and fora == nil and P.d ~= 0 and P.d ~= eu_n() and ativo(P.d, agora) and not V.longe
        and lo.n == 0 and not lo.resgate and not lo.veic and #buf[P.d] > 0
end
local function levar(x, y, z, agora, ja) -- o corpo fisico vai junto (o jogo sempre puxa a imagem de volta para ele)
    if not ja and agora - (V.lev or -1) < 0.25 then return end
    local g = A.b:call("get_GroundAdsorber")
    if not g or g:call("get_RecoveryInfo") == nil or g:call("get_GroundInfo") == nil then return end
    V.lev = agora
    g:call("warp(via.vec3, via.Quaternion, System.Boolean)", Vector3f.new(x, y, z), A.tr:call("get_Rotation"), true)
end
-- deixou de seguir (agora ela e a de verdade aqui): o corpo fica onde ela esta aparecendo, sem pulo
local function largar_aqui(agora)
    local w = V.w
    V.segue, V.w = nil, nil
    if not w or frame - (V.w_q or 0) > 3 or lo.n > 0 or lo.resgate or lo.veic or fora then return end
    levar(w[1], w[2], w[3], agora, true)
    local p = A.tr:call("get_Position")
    p.x, p.y, p.z = w[1], w[2], w[3]
    A.tr:call("set_Position", p)
end
local function por_lugar(agora, dt)
    local x, y, z, a, b, f = ponto(P.d, agora)
    if not x then return end
    local p = A.tr:call("get_Position")
    if not V.segue or V.segue ~= P.d or frame - (V.seg_q or 0) > 3 then
        local px, py, pz = p.x, p.y, p.z
        if V.w and frame - (V.w_q or 0) <= 3 then px, py, pz = V.w[1], V.w[2], V.w[3] end
        V.ex, V.ey, V.ez = px - x, py - y, pz - z
        if not V.segue or frame - (V.seg_q or 0) > 3 then V.ini = agora end
        V.segue, V.tx = P.d, nil
    end
    V.seg_q = frame
    if V.tx then -- pacote que atrasou: o caminho previsto e o certo nao se encontram; a sobra some aos poucos
        local dx, dy, dz = V.tx - x, V.ty - y, V.tz - z
        local m, lim = math.sqrt(dx * dx + dy * dy + dz * dz), 5.5 * dt + 0.05
        if m > lim and m < 3 then local k = (m - lim) / m; V.ex, V.ey, V.ez = V.ex + dx * k, V.ey + dy * k, V.ez + dz * k end
    end
    V.tx, V.ty, V.tz = x, y, z
    local d = math.sqrt(V.ex * V.ex + V.ey * V.ey + V.ez * V.ez)
    if d > 6 then V.ex, V.ey, V.ez = 0, 0, 0
    elseif d > 0.001 then
        local k = menor(math.exp(-dt / 0.15), math.max(0, d - 1.0 * dt) / d)
        V.ex, V.ey, V.ez = V.ex * k, V.ey * k, V.ez * k
    end
    x, y, z = x + V.ex, y + V.ey, z + V.ez
    local q = nil
    if a.r and b.r then q = { nq(a.r, b.r, f) } end
    local fora_do_lugar = math.abs(p.x - x) + math.abs(p.y - y) + math.abs(p.z - z)
    if fora_do_lugar > 5 then -- longe: o jeito do proprio jogo de mudar alguem de lugar (leva a roupa junto)
        if agora - (V.lev or -1) > 0.5 then
            V.lev = agora
            if agora - (V.pux_t or -10) > 8 then V.pux_t, V.pux = agora, 0 end
            V.pux = V.pux + 1
            if V.pux >= 6 then -- o jogo daqui insiste em trazer o corpo para o meu Leon: por um tempo vai so a imagem, que ja basta
                V.lev, V.pux_t = agora + 10, nil
                L("o jogo daqui puxa o corpo dela: fica so a imagem por 10 s")
            end
            local r = A.tr:call("get_Rotation")
            if q then r.x, r.y, r.z, r.w = q[1], q[2], q[3], q[4] end
            A.c:call("setTransform(via.vec3, via.Quaternion)", Vector3f.new(x, y, z), r)
        end
    elseif fora_do_lugar > 0.5 then levar(x, y, z, agora) end
    p.x, p.y, p.z = x, y, z
    A.tr:call("set_Position", p)
    if q then
        local r = A.tr:call("get_Rotation")
        r.x, r.y, r.z, r.w = q[1], q[2], q[3], q[4]
        A.tr:call("set_Rotation", r)
    end
    V.w, V.w_q, V.am = { x, y, z, q }, frame, { a, b, f }
end
local function por_pose(agora)
    local a, b, f = V.am[1], V.am[2], V.am[3]
    local n = #A.js
    if not a.j or #a.j ~= n * 4 then return end -- corpo diferente: fica so o lugar
    local bj, bp = b.j and #b.j == n * 4 and b.j or a.j, b.jp or a.jp
    local entra = menor(1, (agora - (V.ini or 0)) / 0.2)
    local ip = 0
    local qa, qb, ql = { 0, 0, 0, 1 }, { 0, 0, 0, 1 }, { 0, 0, 0, 1 }
    for i, jt in ipairs(A.js) do
        local o = i * 4 - 4
        for c = 1, 4 do qa[c], qb[c] = a.j[o + c], bj[o + c] end
        local x, y, z, w = nq(qa, qb, f)
        local r = J_gr:call(jt[1])
        if entra < 1 then
            ql[1], ql[2], ql[3], ql[4] = r.x, r.y, r.z, r.w
            qa[1], qa[2], qa[3], qa[4] = x, y, z, w
            x, y, z, w = nq(ql, qa, entra)
        end
        r.x, r.y, r.z, r.w = x, y, z, w
        J_sr:call(jt[1], r)
        if jt[2] then
            if a.jp and a.jp[ip + 3] and bp[ip + 3] then
                local v = J_gp:call(jt[1])
                v.x = v.x + ((a.jp[ip + 1] + (bp[ip + 1] - a.jp[ip + 1]) * f) / 1000 - v.x) * entra
                v.y = v.y + ((a.jp[ip + 2] + (bp[ip + 2] - a.jp[ip + 2]) * f) / 1000 - v.y) * entra
                v.z = v.z + ((a.jp[ip + 3] + (bp[ip + 3] - a.jp[ip + 3]) * f) / 1000 - v.z) * entra
                J_sp:call(jt[1], v)
            end
            ip = ip + 3
        end
    end
end

-- ===== decisoes de cada quadro =====
local function avisar(pt, en, fim) V.av, V.av_ate = { pt, en, fim }, os.clock() + 4 end
local function longe_dela(agora)
    if P.d == eu_n() or P.d == 0 then V.longe, V.dl, V.sc = false, nil, nil; return end
    local x, y, z
    if meu and ativo(P.d, agora) then x, y, z = ponto(P.d, agora) end
    if not x then return end
    V.dl = dist(meu, x, y, z)
    -- lugar que este jogo nao tem carregado: nao tem chao embaixo dela
    if V.dl <= TRAZ then V.sc = 0
    elseif coop_chao and agora - (V.sc_t or -1) > 0.4 then
        V.sc_t = agora
        V.sc = coop_chao(x, y, z, 6) == nil and (V.sc or 0) + 1 or 0
    end
    if lo.n > 0 then return end
    local sem_chao = (V.sc or 0) >= 3
    if not V.longe and (V.dl > LONGE or sem_chao) then
        V.longe = true
        L(string.format("longe dela (%.0f m%s): a daqui some da tela", V.dl, sem_chao and ", area nao carregada" or ""))
        trazer(agora)
    elseif V.longe and V.dl < PERTO and (V.sc or 0) == 0 then V.longe = false; L("perto de novo: aparece onde ela esta") end
end
local function tomar_de(porque) -- a que esta ajudando aqui volta depois para quem chamou por ultimo
    local de = P.d
    local x = R[de]
    if x and x.de and x.de ~= eu_n() and x.de ~= 0 then de = x.de elseif x and x.de == eu_n() then de = 0 end
    tomar(porque)
    if de ~= 0 and de ~= eu_n() then V.de, V.de_em, V.de_o = de, os.clock(), P.o end
end
local function cuidar_chamada(agora)
    local e, ga = eu_n(), guia_ativo(agora)
    if V.ordem and agora - V.ordem < 0.5 and not V.ordem_ok then
        V.ordem_ok = true
        if P.d == e then V.de = nil -- ja estava ajudando aqui, e agora fica
        elseif ga then V.quero, V.pedi = agora, nil end
    end
    if not V.quero then return end
    if P.d == e or not ga or agora - V.quero > 5 then V.quero = nil; return end
    local n = nivel_do_guia()
    if n == 2 then V.quero = nil; avisar("A Ashley está sendo levada", "Ashley is being taken")
    elseif P.q > P.l then V.quero = nil; avisar("A Ashley caiu: alguém precisa levantar ela primeiro", "Ashley is down: someone has to help her up first")
    elseif n > 0 or R[P.d].b == 1 then if not V.pedi then V.pedi = true; pedir("c") end -- ocupada: larga o que puder, e vem quando terminar
    else
        V.quero = nil
        trazer(agora)
        tomar("chamei ela")
    end
end
local function decidir_guia(agora)
    local e = eu_n()
    longe_dela(agora)
    if fora then V.sem = nil; return end
    -- o meu Leon mudou de lugar de uma vez (F5): a que esta com ele vem junto, em vez de atravessar o mapa andando
    if V.saltou and P.q > P.l then V.saltou = math.max(V.saltou, agora - 2) end -- caida nao vem: so depois de levantada
    if V.saltou and agora - V.saltou > 1 then
        if agora - V.saltou > 15 then V.saltou = nil
        elseif (P.d == e or V.longe) and lo.n == 0 and P.q <= P.l and not lo.solta and not lo.veic and not (coop_teleportando and coop_teleportando()) then
            trazer(agora)
            V.saltou = nil
        end
    end
    cuidar_chamada(agora)
    local ga = guia_ativo(agora)
    -- aconteceu aqui: este jogo vira o guia. A escondida so aparece para ajudar numa acao, e nao enquanto a outra esta caida ou sendo levada
    if lo.n > 0 and P.d ~= e and (not ga or lo.n > nivel_do_guia()) and (not V.longe or lo.n == 1 and P.q <= P.l) then
        trazer(agora)
        tomar_de(lo.porque or "aqui")
        V.uso, V.livre = true, nil
    end
    -- ela volta para quem chamou por ultimo: ou ele so abriu um menu ou viu uma cutscene, ou ela so veio ajudar aqui
    if V.de and (P.d ~= e or P.o ~= V.de_o or agora - V.de_em > (V.uso and 300 or 60)) then V.de = nil end
    if P.d ~= e or not V.de then V.uso = nil end
    if V.de then
        local pode = ativo(V.de, agora) and lo.n == 0 and P.q <= P.l
        if pode and V.uso then -- terminou mesmo: esta de volta atras do meu Leon, do lado dele
            local p = A.tr:call("get_Position")
            pode = lo.seguindo and not lo.solta and not lo.veic and meu ~= nil and dist(meu, p.x, p.y, p.z) < 7
        end
        if not pode then V.livre = nil
        else
            V.livre = V.livre or agora
            if agora - V.livre > (V.uso and 3 or 0.7) then
                P.o, P.d, V.de, V.livre, V.uso = P.o + 1, V.de, nil, nil, nil
                L("de volta para o P" .. P.d)
                return
            end
        end
    end
    -- sem guia: o mais perto assume. No comeco escuta 1 s antes, para nao tirar de quem ja esta com ela
    if ga then V.sem = nil; return end
    V.sem = V.sem or agora
    if agora - V.sem < 1 or agora - V.ouvi < 1.5 then return end
    local p = A.tr:call("get_Position")
    local mk, md = e, V.longe and V.dl or meu and dist(meu, p.x, p.y, p.z) or 999
    for k = 1, 4 do
        if k ~= e and ativo(k, agora) then
            local d = tonumber(R[k].ds) or 999
            if d < md - 0.5 or (math.abs(d - md) <= 0.5 and k < mk) then mk, md = k, d end
        end
    end
    if mk == e or agora - V.sem > 3 then trazer(agora); tomar_de("ninguem estava com ela") end
end
-- mostrar ou esconder a daqui
local function cuidar_vista(agora)
    local copia = V.liga and fora == nil and P.d ~= eu_n() and guia_ativo(agora) and lo.n == 0 and not lo.resgate
    -- num elevador ou vagao so com a daqui: ela vai junto escondida, porque a que se ve esta com o guia
    local b = copia and buf[P.d]
    local so_aqui = copia and lo.veic and b and #b > 0 and not b[#b].c
    V.vei = so_aqui and (V.vei or agora) or nil
    local quer = copia and (V.longe or V.vei ~= nil and agora - V.vei > 1) or false
    if quer ~= (V.oculta or false) then L(quer and "escondida" or "aparecendo") end
    V.oculta = quer
    if quer then
        esconder()
        A.c:call("requestPartnerRestriction", 8) -- sem falar (o pedido vale um quadro)
    elseif A.oc then aparecer() end
    -- ela foi embora daqui: diz com quem esta
    if P.d ~= V.d_ant then
        local w = V.d_ant and V.d_ant ~= 0 and not quer and P.d ~= 0 and P.d ~= eu_n() and A.tr:call("get_Position") or nil
        V.d_ant, V.foi = P.d, w and { x = w.x, y = w.y, z = w.z, em = agora } or nil
    end
    if V.foi then
        local x, y, z = ponto(P.d, agora)
        if x then
            if dist(V.foi, x, y, z) > TRAZ then avisar("A Ashley foi para ", "Ashley went to ", nome_de(P.d)) end
            V.foi = nil
        elseif agora - V.foi.em > 1 then V.foi = nil end
    end
end
local function cuidar_ordem(agora)
    if fora or lo.tipo == nil then return end
    if V.longe then V.tipo_ant = lo.tipo; return end
    local mudou = V.tipo_ant ~= nil and lo.tipo ~= V.tipo_ant
    V.tipo_ant = lo.tipo
    if P.mt == nil and P.d == eu_n() then P.mt = lo.tipo end
    if P.mt == nil or lo.tipo == P.mt then return end
    local mandei = V.ordem and agora - V.ordem < 4
    if mudou and V.por_mim and V.por_mim == lo.tipo then V.por_mim = nil; mudou = false end
    if mudou and (mandei or P.d == eu_n()) then
        P.m, P.mt = P.m + 1, lo.tipo
        L("ordem " .. P.m .. ": " .. (lo.tipo == 1 and "ficar perto" or "se afastar"))
        return
    end
    if agora - (V.tipo_em or -10) < 1 or lo.n > 0 then return end
    V.tipo_em, V.por_mim = agora, P.mt
    A.c:call("setPositioningType", P.mt)
end
local function cuidar_queda(agora)
    if fora or not A.drv then V.caida = nil; return end
    local caida = A.drv:call("get_CurrentState") == 1
    if V.oculta then
        if caida and agora - (V.queda_em or -10) > 1 then V.queda_em = agora; A.drv:call("finishCautionWaitRecovery") end
        V.caida, V.tent = nil, 0
        return
    end
    if caida and V.caida == false and P.q == P.l then
        P.q = P.q + 1
        V.graca = agora + GRACA
        L("ela caiu aqui (" .. P.q .. ")")
    elseif not caida and V.caida and P.q > P.l and (lo.resgate or agora - (V.aplicada_em or -10) > 1) then
        P.l = P.q
        L("levantada aqui (" .. P.q .. ")")
    end
    V.caida = caida
    if V.q_vista ~= P.q then V.q_vista, V.graca, V.tent = P.q, P.q > P.l and agora + GRACA or V.graca, 0 end
    if agora - (V.queda_em or -10) < 1 then return end
    if P.q > P.l and not caida and lo.n < 2 and (V.tent or 0) < 4 then
        V.queda_em, V.aplicada_em, V.tent = agora, agora, (V.tent or 0) + 1
        V.graca = math.max(V.graca or 0, agora + 1)
        A.drv:call("requestCautionWait", 2, 0)
        L("caida como no jogo do outro")
        V.caida = nil
    elseif P.q == P.l and caida and not lo.resgate then
        V.queda_em = agora
        A.drv:call("finishCautionWaitRecovery")
        L("levantada como no jogo do outro")
    end
end

local function inimigos() if coop_estado then return coop_estado() end return {}, {} end
local function pos_de(c) local ok, p = pcall(function() return c:call("get_Position") end); return ok and p or nil end
-- dano: a copia so apanha de inimigo em que ESTE jogo manda e que esta perto dela. A de longe nao apanha nem e agarrada
local function cuidar_dano(agora)
    local copia = P.d ~= eu_n() and V.liga and (guia_ativo(agora))
    if frame % 10 == 0 or V.meu_perto == nil then
        V.meu_perto = false
        local p = A.tr:call("get_Position")
        local S, ids = inimigos()
        for id, c in pairs(ids or {}) do
            if S[id] and S[id].dono == "eu" and not S[id].morto_em then
                local q = pos_de(c)
                if q and dist(p, q.x, q.y, q.z) < 5 then V.meu_perto = true; break end
            end
        end
    end
    local quer = V.liga and fora == nil and lo.n < 2 and (agora < (V.graca or 0) or copia and (V.oculta or nivel_do_guia() == 2 or not V.meu_perto)) or false
    if quer ~= (V.inv or false) then
        V.inv = quer
        A.b:call(quer and "requestInvinsible" or "cancelInivinsible")
    end
    local livra = copia and fora == nil and lo.n < 2 and (V.oculta or nivel_do_guia() == 2)
    if livra then
        if A.c:call("get_IsPermitKidnapped") == true then V.permite = true; A.c:call("set_IsPermitKidnapped", false) end
    elseif V.permite then V.permite = nil; A.c:call("set_IsPermitKidnapped", true) end
    if V.oculta then -- os inimigos daqui nao vao atras de quem nao se ve
        if A.c:call("get_IsPermitAttacked") == true then V.ataque = true; A.c:call("set_IsPermitAttacked", false) end
    elseif V.ataque then V.ataque = nil; A.c:call("set_IsPermitAttacked", true) end
end
-- quem esta levando ela aqui
local function achar_raptor()
    local S, ids = inimigos()
    local p, m, md = A.tr:call("get_Position"), nil, 2.0
    for id, c in pairs(ids or {}) do
        local ok, g = pcall(function() return c:call("get_GrappleTarget") end)
        if ok and g and g:get_address() == A.ba then return id, c end
        local q = pos_de(c)
        local d = q and dist(p, q.x, q.y, q.z)
        if d and d < md and not (S[id] and S[id].morto_em) then m, md = id, d end
    end
    return m, m and ids[m]
end
local function soltar(c, porque)
    if os.clock() - (V.solta_em or -10) < 1.5 then return end
    V.solta_em = os.clock()
    local h = c:call("get_HeadUpdater")
    local info = h:call("get_ActionDriver"):call("getOccupiedActionInfo", 1)
    local acao = info and info:call("get_Action")
    if not acao then return end
    info:call("requestUnlock")
    h:call("onRejectGrapple", acao)
    L("soltou ela: " .. porque)
end
local function cuidar_levada(agora)
    if not lo.levada or fora then V.rap = nil; return end
    if not V.rap or frame % 20 == 0 then
        local id, c = achar_raptor()
        if id and (not V.rap or V.rap.id ~= id) then V.rap = { id = id, c = c }; L("quem leva: " .. id) end
    end
    local rap = V.rap
    if not rap then return end
    if P.d ~= eu_n() then -- dois agarraram ao mesmo tempo: fica o do guia
        V.dupla = V.dupla or agora
        if guia_ativo(agora) and (V.longe or agora - V.dupla > 0.5 and nivel_do_guia() == 2) then soltar(rap.c, "ela esta no jogo do P" .. P.d) end
        return
    end
    V.dupla = nil
    if coop_inimigos_segurar then coop_inimigos_segurar(rap.id, 1) end
    local s = inimigos()[rap.id]
    local dd = 0
    local dele = s and s.dd_dele or 0 -- na de 4 e uma tabela por jogador; na de 2, um numero
    for _, v in pairs(type(dele) == "table" and dele or { dele }) do dd = dd + (tonumber(v) or 0) end
    if rap.dd and dd > rap.dd + 1 then soltar(rap.c, "tiro de outro jogador") end
    rap.dd = math.max(rap.dd or dd, dd)
end

local function avisos(agora)
    if V.av and agora < V.av_ate then draw.text(TR(V.av[1], V.av[2]) .. (V.av[3] or ""), 20, 104, 0xFFFFB060) end
    if P.d == 0 or P.d == eu_n() or not guia_ativo(agora) then return end
    local levada, caida = nivel_do_guia() == 2, P.q > P.l and V.longe
    if not levada and not caida then return end
    local x, y, z = ponto(P.d, agora)
    if not x then return end
    local t = levada and TR("A Ashley está sendo levada", "Ashley is being taken") or TR("A Ashley caiu", "Ashley is down")
    if meu then t = t .. string.format("  (%.0f m)", dist(meu, x, y, z)) end
    draw.text(t, 20, 84, 0xFF5A5AE6)
    local s = draw.world_to_screen(Vector3f.new(x, y + 1.9, z))
    if s then draw.text("ASHLEY", s.x - 21, s.y, 0xFF5A5AE6) end
end

local function parar() -- desligado ou sozinho: devolve a normal
    if A and A.tr then
        if V.inv then pcall(function() A.b:call("cancelInivinsible") end) end
        if V.permite then pcall(function() A.c:call("set_IsPermitKidnapped", true) end) end
        if V.ataque then pcall(function() A.c:call("set_IsPermitAttacked", true) end) end
        aparecer()
    end
    if V.liga then
        zerar()
        L("parado: cada jogo com a sua")
    end
    largar_corpo()
end
re.on_frame(function()
    frame = frame + 1
    local agora = os.clock()
    if not coop_novos and eu_n() ~= eu2 then -- na de 2: comecou a hospedar, ou entrou em alguem
        eu2 = eu_n()
        P.d, R, buf, cl, V.ouvi = 0, {}, { {}, {}, {}, {} }, {}, agora
    end
    novos(vistos, function(k, r) tentar("chegou", chegou, k, r) end)
    while meus_ev[1] and agora - meus_ev[1].em > 2 do table.remove(meus_ev, 1) end
    if frame % 3 == 0 then
        local ok, v = pcall(function() return unico("share.PauseManager"):call("isPaused()") end)
        pausa = ok and v == true
        ok, v = pcall(function() return unico("chainsaw.GuiManager"):call("get_IsPlayingEvent") end)
        cena = ok and v == true
    end
    if frame % 30 == 1 then
        local ok, c = pcall(function() return unico("chainsaw.CampaignManager"):call("get_CurrentChapter") end)
        if ok and type(c) == "number" and c ~= cap then cap = c; L("capitulo " .. c) end
    end
    local tem_outro = false
    for k = 1, 4 do if R[k] and agora - R[k].em < 10 then tem_outro = true end end
    local liga = tem_outro and valendo()
    if not liga then
        if V.liga then parar() end
        -- sozinho so olha se ela existe, 4 vezes por segundo
        if frame % 15 == 0 then local ok, f = pcall(ler_corpo, agora); fora = ok and f or not ok and "erro" or nil end
        return
    end
    if not V.liga then V.liga, V.ouvi = true, agora; L("uma Ashley para todos") end
    local ok, f = pcall(ler_corpo, agora)
    if not ok then erros = erros + 1; if erros <= 12 then L("erro em corpo: " .. tostring(f):sub(1, 200)) end f, A = "erro", nil end
    if f ~= fora then L(f and "fora: " .. f or "dentro"); V.caida = nil end
    fora = f
    if not A or not A.tr then return end
    if fora ~= nil and fora ~= "pausa" and fora ~= "cutscene" then aparecer(); return end
    guardar_rastro()
    tentar("estado", ler_estado)
    tentar("guia", decidir_guia, agora)
    tentar("vista", cuidar_vista, agora)
    tentar("queda", cuidar_queda, agora)
    tentar("ordem", cuidar_ordem, agora)
    tentar("dano", cuidar_dano, agora)
    tentar("levada", cuidar_levada, agora)
    if not (coop_menu_aberto or fora) then tentar("avisos", avisos, agora) end
end)

-- entre um quadro e outro a area pode ter ido embora com o corpo dela
local function corpo_vivo() local ok, g = pcall(function() return A.c:call("get_BodyGameObject") end); return ok and g ~= nil and g:get_address() == A.ba end
-- v117: os passos dela. Enquanto ela e uma copia (ou esta escondida), o jogo daqui continua andando com a dele por dentro, para voltar para o
-- meu Leon, e cada pe que encostava no chao fazia o som (e a poeira) no lugar da copia, fora do passo que se ve, por alguns segundos.
-- Agora esses sons ficam parados enquanto ela e copia, e por 1,5 s depois de um puxao (F5). A regra e uma so e roda todo quadro: se nao e
-- hora de calar, devolve. Entao virar guia, desligar, cutscene, pausa, corpo novo e reinicio dos scripts devolvem sempre.
local calada = nil -- { ba, go, pe = passos no chao, seq = sons da animacao }: so o que foi desligado aqui
local achar_log = {}
local function dizer(m) if not achar_log[m] then achar_log[m] = true; L(m) end end
local PASSO = "soundlib.SoundJointContactTriggerListBehavior"
local function e_passo(o)
    if o == nil or type(o) == "number" or type(o) == "boolean" or type(o) == "string" then return false end
    local ok, v = pcall(function() return o:get_type_definition():is_a(PASSO) end)
    return ok and v == true
end
local function na_lista(v) -- lista, dicionario ou vetor do jogo
    local r = nil
    pcall(function() for i = 0, v:call("get_Count") - 1 do local o = v:call("get_Item", i); if e_passo(o) then r = o; return end end end)
    if not r then pcall(function() for _, o in ipairs(v:get_elements()) do if e_passo(o) then r = o; return end end end) end
    if not r then pcall(function()
        for _, x in ipairs(v:get_field("_entries"):get_elements()) do local o = x:get_field("value"); if e_passo(o) then r = o; return end end
    end) end
    return r
end
local function achar_passo(som) -- a parte do som que cuida dos pes: nao e um componente, fica dentro do som do corpo
    local td = sdk.find_type_definition("soundlib.SoundContainer")
    local achei
    pcall(function()
        local m = td:get_method("getExtension")
        local tipo = m and m:get_param_types()[1]:get_full_name()
        for _, n in ipairs({ "chainsaw.SoundJointContactTriggerAppListBehavior", PASSO }) do
            local arg = tipo == "System.Type" and sdk.typeof(n) or tipo == "System.String" and n or nil
            local o = arg and m:call(som, arg)
            if e_passo(o) then achei = o; return end
        end
    end)
    if achei then dizer("passos: achados pelo pedido do jogo"); return achei end
    for _, f in ipairs(td:get_fields()) do
        if not f:is_static() and not f:get_type():is_primitive() then
            local ok, o = pcall(function()
                local v = f:get_data(som)
                if v == nil then return nil end
                return e_passo(v) and v or na_lista(v)
            end)
            if ok and o then dizer("passos: achados em " .. f:get_name()); return o end
        end
    end
end
local function vivo(go)
    if coop_go_vivo then return coop_go_vivo(go) end
    local ok, v = pcall(function() return go:call("get_Transform") ~= nil end)
    return ok and v
end
local function devolver_passos()
    local c = calada
    if not c then return end
    calada = nil
    if not vivo(c.go) then return end -- o corpo sumiu, e o que foi desligado foi com ele
    if c.pe then pcall(function() c.pe:call("set_Enabled", true) end) end
    if c.seq then pcall(function() c.seq:call("set_Enabled", true) end) end
end
local function calar_passos()
    if calada and calada.ba ~= A.ba then devolver_passos() end
    if not A.som_visto then
        A.som_visto = true
        for _, g in ipairs(pecas(A.go, {}, 2)) do -- o corpo e o que esta logo abaixo dele
            local som = g:call("getComponent(System.Type)", sdk.typeof("chainsaw.SoundContainerApp"))
            local pe = som and achar_passo(som)
            if pe then
                A.pe = pe:add_ref()
                local s = g:call("getComponent(System.Type)", sdk.typeof("chainsaw.SoundMotionSequenceApp"))
                A.seq = s and s:add_ref() or nil
                break
            end
        end
        if not A.pe then L("passos: nao achei os sons dos pes dela, ficam como antes") end
    end
    if not A.pe then return end
    if not calada then calada = { ba = A.ba, go = A.go } end
    for k, o in pairs({ pe = A.pe, seq = A.seq }) do -- so desliga (e depois so devolve) o que estava ligado
        if o:call("get_Enabled") == true then o:call("set_Enabled", false); calada[k] = o end
    end
end
re.on_frame(function()
    local agora = os.clock()
    local ok, quer = pcall(function()
        if not V.liga or not A or not A.tr or fora ~= nil then return false end
        if V.saltou and agora - V.saltou < 1.5 and lo.n == 0 then return true end
        return P.d ~= eu_n() and guia_ativo(agora) and lo.n == 0 and not lo.resgate
    end)
    if ok and quer and corpo_vivo() then tentar("calar passos", calar_passos)
    elseif calada then devolver_passos() end
end)
if re.on_script_reset then re.on_script_reset(devolver_passos) end
local antes = nil
re.on_pre_application_entry("LateUpdateBehavior", function()
    local agora = os.clock()
    local dt = antes and menor(math.max(agora - antes, 0.001), 0.1) or 0.016
    antes = agora
    V.am = nil
    if not A or not A.tr or not corpo_vivo() then V.segue, V.w = nil, nil; return end
    if not posso_seguir(agora) then
        if V.w then tentar("largar", largar_aqui, agora) end
        V.segue = nil
        return
    end
    tentar("lugar", por_lugar, agora, dt)
    if V.am and J_sp then tentar("pose", por_pose, agora) end
end)
-- na hora de desenhar, de novo: o jogo pode ter mexido no lugar ou na pose entre uma coisa e outra
re.on_pre_application_entry("PrepareRendering", function()
    if V.oculta and A and A.oc and corpo_vivo() then tentar("esconder", esconder); return end
    if not V.am or not A or not A.tr or not corpo_vivo() then return end
    tentar("desenho", function()
        local p = A.tr:call("get_Position")
        local w = V.w
        if math.abs(p.x - w[1]) + math.abs(p.y - w[2]) + math.abs(p.z - w[3]) > 0.01 then
            p.x, p.y, p.z = w[1], w[2], w[3]
            A.tr:call("set_Position", p)
        end
        if J_sp then por_pose(os.clock()) end
    end)
end)

-- a ordem do jogador daqui (o botao de mandar nela)
pcall(function()
    sdk.hook(sdk.find_type_definition("chainsaw.PlayerBehaviorTreeAction_PartnerNpcChangeState"):get_method("onStart"), function(args)
        V.ordem, V.ordem_ok = os.clock(), nil
    end, function(r) return r end)
end)

-- ===== pacote =====
local function mil(v) return math.floor(v * 1000 + 0.5) end
local function cent(v) return math.floor(v * 1000 + 0.5) / 1000 end
coop_extras = coop_extras or {}
coop_extras.abo = function() if sessao() == "hospedar" then return cfg.ligado and 1 or 0 end end
coop_extras.ab = function()
    if sessao() == "parado" then return nil end
    local x = { v = VERSAO, cp = cap, o = P.o, d = P.d, a = fora == nil and 1 or 0, n = lo.n, b = lo.solta and 1 or nil, m = P.m, mt = P.mt, q = P.q, l = P.l }
    if #meus_ev > 0 then x.e = {}; for i, e in ipairs(meus_ev) do x.e[i] = { e[1], e[2] } end end
    if fora or not A or not A.tr then x.n = 0; return x end
    local p = A.tr:call("get_Position")
    if meu then x.ds = math.floor((V.longe and V.dl or dist(meu, p.x, p.y, p.z)) * 10) / 10 end
    x.de = V.de
    if P.d ~= eu_n() or not V.liga then return x end
    local r = A.tr:call("get_Rotation")
    x.p, x.r, x.c = { cent(p.x), cent(p.y), cent(p.z) }, { cent(r.x), cent(r.y), cent(r.z), cent(r.w) }, lo.veic and 1 or nil
    if J_sp and #A.js >= 15 then
        local j, jp, n, m = {}, {}, 0, 0
        for _, jt in ipairs(A.js) do
            local q = J_gr:call(jt[1])
            j[n + 1], j[n + 2], j[n + 3], j[n + 4] = mil(q.x), mil(q.y), mil(q.z), mil(q.w); n = n + 4
            if jt[2] then
                local v = J_gp:call(jt[1])
                jp[m + 1], jp[m + 2], jp[m + 3] = mil(v.x), mil(v.y), mil(v.z); m = m + 3
            end
        end
        x.j, x.jp = j, jp
    end
    return x
end

-- save carregado, area nova pelo save, botao de reiniciar: esquece a partida anterior
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    local q, o, m = math.max(P.q, P.l), P.o, P.m
    parar()
    zerar()
    P.q, P.l, P.o, P.m = q, q, o, m -- os numeros so sobem: quem ainda nao reiniciou nao traz a queda antiga de volta
    A, lo = nil, { n = 0 }
end
-- alguem trocou de numero: a posse e por numero, entao escolhe o guia de novo
coop_ao_mudar_lugar = coop_ao_mudar_lugar or {}
coop_ao_mudar_lugar[#coop_ao_mudar_lugar + 1] = function() P.d = 0; R, buf, cl = {}, { {}, {}, {}, {} }, {}; V.ouvi = os.clock() end
coop_ao_trocar_jogador = coop_ao_trocar_jogador or {}
coop_ao_trocar_jogador[#coop_ao_trocar_jogador + 1] = function(k)
    if type(k) == "number" then R[k], cl[k], buf[k], vistos[k], ult_ev[k] = nil, nil, {}, nil, nil end
end

if re.on_script_reset then re.on_script_reset(function() pcall(parar) end) end

-- F10 > Jogo
function coop_ashley_menu(U)
    U.cartao("ashley", "Ashley", function()
        if sessao() == "entrar" then
            U.info(TR("Uma Ashley para todos: ", "One Ashley for everyone: ") .. (valendo() and TR("ligado", "on") or TR("desligado", "off")))
            U.info(TR("Só quem hospeda muda esta opção.", "Only the host can change this."))
        else
            local m, v = U.chave("ash_uma", TR("Uma Ashley para todos", "One Ashley for everyone"),
                TR("A mesma Ashley em todos os jogos, e qualquer jogador manda nela.",
                    "The same Ashley in every game, and any player can command her."), cfg.ligado)
            if m then cfg.ligado = v; pcall(json.dump_file, "coop/ashley.json", cfg) end
        end
        if V.liga and P.d ~= 0 and guia_ativo(os.clock()) then
            local t = P.d == eu_n() and TR("Ela está com você", "She is with you") or TR("Ela está com ", "She is with ") .. nome_de(P.d)
            if P.d ~= eu_n() then t = t .. TR(". Mande nela e ela vem até você", ". Give her an order and she comes to you") end
            U.info(t)
        end
    end)
end
-- textos nas outras linguas (es, fr, de, it, ru)
local IDI = {
    ["Ashley is being taken"] = { "Se están llevando a Ashley", "Ashley se fait enlever", "Ashley wird verschleppt", "Stanno portando via Ashley", "Эшли уносят" },
    ["Ashley is down"] = { "Ashley ha caído", "Ashley est à terre", "Ashley ist am Boden", "Ashley è a terra", "Эшли упала" },
    ["One Ashley for everyone"] = { "Una sola Ashley para todos", "Une seule Ashley pour tous", "Eine Ashley für alle", "Una sola Ashley per tutti", "Одна Эшли на всех" },
    ["One Ashley for everyone: "] = { "Una sola Ashley para todos: ", "Une seule Ashley pour tous : ", "Eine Ashley für alle: ", "Una sola Ashley per tutti: ", "Одна Эшли на всех: " },
    ["The same Ashley in every game, and any player can command her."] = { "La misma Ashley en todas las partidas, y cualquier jugador puede darle órdenes.",
        "La même Ashley dans toutes les parties, et chaque joueur peut lui donner des ordres.", "Dieselbe Ashley in allen Spielen, und jeder Spieler kann ihr Befehle geben.",
        "La stessa Ashley in tutte le partite, e ogni giocatore può darle ordini.", "Одна и та же Эшли у всех, и командовать ею может любой игрок." },
    ["She is with you"] = { "Está contigo", "Elle est avec toi", "Sie ist bei dir", "È con te", "Она с вами" },
    ["She is with "] = { "Está con ", "Elle est avec ", "Sie ist bei ", "È con ", "Она с игроком " },
    [". Give her an order and she comes to you"] = { ". Dale una orden y vendrá contigo", ". Donne-lui un ordre et elle viendra à toi",
        ". Gib ihr einen Befehl, und sie kommt zu dir", ". Dalle un ordine e verrà da te", ". Отдайте ей приказ, и она придёт к вам" },
    ["Ashley went to "] = { "Ashley se fue con ", "Ashley est partie rejoindre ", "Ashley ist jetzt bei ", "Ashley è andata da ", "Эшли ушла к игроку " },
    ["Ashley is down: someone has to help her up first"] = { "Ashley ha caído: primero alguien tiene que levantarla", "Ashley est à terre : quelqu'un doit d'abord la relever",
        "Ashley ist am Boden: Jemand muss ihr erst aufhelfen", "Ashley è a terra: prima qualcuno deve rialzarla", "Эшли упала: сначала кто-то должен её поднять" },
    ["Only the host can change this."] = { "Solo el anfitrión puede cambiarlo.", "Seul l'hôte peut changer ça.", "Nur der Host kann das ändern.", "Solo l'host può cambiarlo.", "Менять это может только хост." },
}
local idi_feito = false
re.on_frame(function()
    if idi_feito or type(coop_idiomas_txt) ~= "table" then return end
    idi_feito = true
    for k, v in pairs(IDI) do if not coop_idiomas_txt[k] then coop_idiomas_txt[k] = v end end
end)
function coop_ashley_estado() return P, V, lo, R, fora end -- para teste
