-- coop_placa.lua (v56): placa com o nome de cada jogador acima da cabeca dele.
-- Nome do jogador em branco forte, nome do personagem em lilas, linha fina lilas embaixo
-- que some nas pontas, e uma faixa escura bem leve atras para ler em qualquer fundo.
-- O posicao.lua chama coop_desenhar_placa(x, y, dist, nome, personagem, numero) com o ponto da cabeca na tela.
-- Fontes: reframework\fonts\coop_placa_b.ttf e coop_placa_sb.ttf (o RE4Coop.exe copia
-- a Segoe UI do Windows). Se faltarem, o REFramework usa a fonte padrao.

local fonte_nome = imgui.load_font("coop_placa_b.ttf", 22)
local fonte_pers = imgui.load_font("coop_placa_sb.ttf", 19)

local function cor(a, r, g, b)
    if a < 0 then a = 0 elseif a > 255 then a = 255 end
    return (math.floor(a) << 24) | (b << 16) | (g << 8) | r
end

-- faixa horizontal que fica cheia no meio e some nas duas pontas
local faixas, quantas = {}, 0
local function faixa(x, y, w, h, r, g, b, a_max, passos, cheio)
    cheio = cheio or 1.8
    -- v117 desempenho: os pedacos vizinhos da mesma cor saem num retangulo so (a mesma imagem com perto da metade dos desenhos), e a lista
    -- fica guardada enquanto a largura e a cor nao mudam. x e sempre numero inteiro
    local id = ((math.floor(w) * 64 + passos) * 256 + h) * 1024 + r + g + b -- se duas faixas cairem no mesmo lugar, refaz
    local l = faixas[id]
    if not l or l.w ~= w or l.a ~= a_max or l.r ~= r or l.g ~= g or l.b ~= b or l.cheio ~= cheio or l.passos ~= passos then
        if not l then
            quantas = quantas + 1
            if quantas > 80 then faixas, quantas = {}, 1 end
        end
        l = { w = w, a = a_max, r = r, g = g, b = b, cheio = cheio, passos = passos }
        faixas[id] = l
        local n = 0
        for i = 0, passos - 1 do
            local x0 = math.floor(w * i / passos)
            local x1 = math.floor(w * (i + 1) / passos)
            local c = (i + 0.5) / passos
            local k = math.min(1, (1 - math.abs(c * 2 - 1)) * cheio)
            local a = a_max * k * k * (3 - 2 * k) -- curva suave
            if a >= 1 and x1 > x0 then
                local q = cor(a, r, g, b)
                if n > 0 and l[n] == q and l[n - 2] + l[n - 1] == x0 then l[n - 1] = l[n - 1] + x1 - x0
                else l[n + 1], l[n + 2], l[n + 3] = x0, x1 - x0, q; n = n + 3 end
            end
        end
        l.n = n
    end
    for i = 1, l.n, 3 do draw.filled_rect(x + l[i], y, l[i + 1], h, l[i + 2]) end
end

-- v81: tamanho escolhido no F10 (100 = como sempre foi)
local esc = 1
local TAM = { [fonte_nome] = 22, [fonte_pers] = 19 }
local medidas, medidas_em = {}, -10 -- v117: o tamanho de cada nome fica guardado por 2 s
local function medir(fonte, txt)
    local agora = os.clock()
    if agora - medidas_em > 2 then medidas, medidas_em = {}, agora end
    local chave = (fonte == fonte_nome and "n" or "p") .. esc .. "|" .. txt
    local m = medidas[chave]
    if m then return m[1], m[2] end
    imgui.push_font(fonte, (TAM[fonte] or 20) * esc)
    local ok, t = pcall(imgui.calc_text_size, txt)
    imgui.pop_font()
    if ok and t then medidas[chave] = { t.x, t.y }; return t.x, t.y end
    return #txt * 9, 18
end

local function escrever(fonte, txt, x, y, a, r, g, b)
    imgui.push_font(fonte, (TAM[fonte] or 20) * esc)
    pcall(function()
        draw.text(txt, x + 1, y + 2, cor(a * 0.55, 0, 0, 0)) -- sombra macia
        draw.text(txt, x + 1, y + 1, cor(a * 0.8, 0, 0, 0))  -- sombra
        draw.text(txt, x, y, cor(a, r, g, b))
    end)
    imgui.pop_font()
end

-- ===== v117: vida do amigo, uma linha de batimento embaixo do nome =====
-- Bem: verde, batendo calmo. Ferido (menos de 60%): amarela e mais rapida. Quase caindo (menos de 30%): vermelha e acelerada. Caido: linha reta.
-- Cada um manda a propria vida em % do maximo dele (erva amarela ja contada): campo vi = { %, 1 se caido }. Sem o campo, nada e desenhado.
local minha, minha_em = nil, -1
function coop_vida_minha()
    local agora = os.clock()
    if agora - minha_em < 0.1 and agora >= minha_em then return minha end
    minha_em, minha = agora, nil
    pcall(function()
        local c = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef")
        local hp = c and c:call("get_HitPoint")
        if not hp then return end
        local max, v = tonumber(hp:call("get_DefaultHitPoint")) or 0, tonumber(hp:call("get_CurrentHitPoint")) or 0
        if max <= 0 then return end
        local caido = v <= 0 or coop_caido ~= nil and coop_caido() == true
        minha = { caido and 0 or math.max(1, math.min(100, math.ceil(v / max * 100 - 0.001))), caido and 1 or 0 }
    end)
    return minha
end
-- % e se esta caido; nil = ainda nao sei (sem pacote ha 3 s, ou versao sem o campo)
local function vida_de(k)
    if coop_parceiro_teste and (not coop_slot_teste or coop_slot_teste() == k) then local m = coop_vida_minha(); if m then return m[1], m[2] == 1 end return nil end
    local r
    if coop_jogador then local J = coop_jogador(k); r = J and J.r and os.clock() - (J.chegou or -10) < 3 and J.r or nil
    else r = coop_ler_remoto and coop_ler_remoto(); if r and coop_remoto_chegou and os.clock() - coop_remoto_chegou >= 3 then r = nil end end
    local v = r and r.vi
    if type(v) ~= "table" then return nil end
    local p = tonumber(v[1])
    if not p or p ~= p then return nil end
    return math.max(0, math.min(100, p)), v[2] == 1
end
function coop_vida_ligada() return (coop_placa_op or {}).vida ~= false end
function coop_vida_tem(k) return coop_vida_ligada() and vida_de(k) ~= nil end

-- um batimento: { parte da batida, altura }
local BATIDA = { { 0, 0 }, { 0.10, 0 }, { 0.16, 0.16 }, { 0.22, 0 }, { 0.30, 0 }, { 0.34, -0.18 }, { 0.39, 1 }, { 0.44, -0.42 }, { 0.49, 0 }, { 0.60, 0 }, { 0.69, 0.26 }, { 0.78, 0 } }
local NB = #BATIDA
local JEITO = { -- cor, batidas por minuto, altura
    bem = { 88, 226, 128, 58, 0.80 }, ferido = { 255, 204, 58, 98, 0.92 }, perigo = { 255, 66, 60, 152, 1 }, caido = { 255, 66, 60, 0, 0 },
}
local CORTES = { 0.05, 0.10, 0.16, 0.84, 0.90, 0.95, 2 } -- onde a linha comeca a sumir nas pontas
local est = {} -- jogador -> { fase, cor, ritmo e altura de agora, t }
local P = {} -- pontos da linha, sempre as mesmas tabelas: nada de lixo a cada quadro
for i = 1, 160 do P[i] = { 0, 0 } end
local function ponto(n, x, y) local p = P[n] if not p then p = {}; P[n] = p end p[1], p[2] = x, y return n end
local function onda(f, k) -- altura da linha no ponto f (0 a 1) da batida, que ocupa a parte k; o resto e reto
    f = f / k
    local a = BATIDA[NB]
    if f >= a[1] then return 0 end
    for i = NB - 1, 1, -1 do
        local p = BATIDA[i]
        if f >= p[1] then return p[2] + (a[2] - p[2]) * (f - p[1]) / (a[1] - p[1]) end
        a = p
    end
    return 0
end
-- D = lista de desenho (nil: a do fundo, como o nome). x, y, w, h = a faixa; e = escala; devolve false se nao ha o que mostrar
function coop_vida_linha(D, k, x, y, w, h, alfa, e)
    if not coop_vida_ligada() then return false end
    local pct, caido = vida_de(k)
    if not pct then est[k] = nil; return false end
    local J = JEITO[caido and "caido" or pct >= 60 and "bem" or pct >= 30 and "ferido" or "perigo"]
    local agora, s = os.clock(), est[k]
    if not s then s = { f = k * 0.31, t = agora, J[1], J[2], J[3], J[4] > 0 and J[4] or 58, J[5] }; est[k] = s end
    local dt = math.max(0, math.min(0.1, agora - s.t)); s.t = agora
    local q = 1 - math.exp(-dt * 6) -- muda de um jeito para o outro aos poucos
    for i = 1, 5 do if i ~= 4 or J[4] > 0 then s[i] = s[i] + (J[i] - s[i]) * q end end
    s.f = (s.f + dt * s[4] / 60) % 1
    local alt = s[5]
    local onde = w * 0.72 * 60 / s[4] -- largura de uma batida: a linha anda sempre na mesma velocidade, coracao rapido = batidas juntas
    local jk = math.min(1, w * 0.29 / onde) -- o pulo tem sempre a mesma largura; devagar = mais linha reta entre um e outro
    local base, sobe = y + h * 0.70, h * 0.66 * alt
    -- os pontos, da esquerda para a direita; a ponta direita e o agora
    local n = 0
    local f0 = s.f - w / onde
    local b, cx, cy, ic = math.floor(f0), x, base - onda(f0 - math.floor(f0), jk) * sobe, 1
    n = ponto(1, cx, cy)
    local fim, i = false, 1
    while not fim do
        local p = BATIDA[i]
        local px, py = x + (b + p[1] * jk - f0) * onde, base - p[2] * sobe
        if px > cx then
            if px >= x + w then px, py, fim = x + w, base - onda(s.f, jk) * sobe, true end
            while x + CORTES[ic] * w < px do
                local xc = x + CORTES[ic] * w; ic = ic + 1
                if xc > cx then n = ponto(n + 1, xc, cy + (py - cy) * (xc - cx) / (px - cx)) end
            end
            n = ponto(n + 1, px, py)
            cx, cy = px, py
        end
        i = i + 1
        if i > NB then i, b = 1, b + 1 end
    end
    if D == nil then pcall(function() D = imgui.get_background_draw_list() end) end
    local r, g, bl = math.floor(s[1]), math.floor(s[2]), math.floor(s[3])
    if caido then alfa = alfa * (0.72 + 0.28 * math.sin(agora * 2.4)) end
    local function trecho(e1, a_, r_, g_, b_)
        local cheia = cor(a_, r_, g_, b_)
        for j = 2, n do
            local p, q_ = P[j - 1], P[j]
            local m, c = ((p[1] + q_[1]) / 2 - x) / w, cheia
            if m < 0.16 then c = cor(a_ * math.max(0, m / 0.16), r_, g_, b_) elseif m > 0.90 then c = cor(a_ * (0.55 + (1 - m) * 4.5), r_, g_, b_) end
            if D then D:add_line(p, q_, c, e1)
            else draw.line(p[1], p[2], q_[1], q_[2], c); if e1 > 1.5 then draw.line(p[1], p[2] + 1, q_[1], q_[2] + 1, c) end end
        end
    end
    trecho(4.6 * e, alfa * 0.62, 6, 5, 9)          -- contorno escuro, para ler em fundo claro
    trecho(math.max(1.4, 2 * e), alfa, r, g, bl)
    -- a ponta brilha a cada batida
    if D and alt > 0.05 then
        local bate = math.max(0, 1 - math.abs(s.f - 0.39 * jk) / 0.16)
        D:add_circle_filled(P[n], (2.1 + 1.6 * bate) * e, cor(alfa, r + (255 - r) * 45 // 100, g + (255 - g) * 45 // 100, bl + (255 - bl) * 45 // 100), 10)
    end
    return true
end

-- a linha embaixo do nome tem uma cor para cada jogador
local CORES = { { 160, 118, 255 }, { 80, 200, 255 }, { 255, 190, 70 }, { 110, 225, 120 } }
function coop_cor_jogador(k) return CORES[k] or CORES[1] end
function coop_desenhar_placa(cx, cy, dist, nome, pers, k)
    nome = coop_cortar and coop_cortar(nome, 16) or nome:sub(1, 16)
    local c = coop_cor_jogador(k)
    local op = coop_placa_op or {}
    esc = (op.tam or 100) / 100
    if op.pers == false then pers = "" end

    -- some aos poucos de longe (mas nunca fica invisivel antes dos 60 m)
    local alfa = 255
    if dist and dist > 15 then alfa = 255 * math.max(0.35, 1 - (dist - 15) / 45 * 0.65) end

    -- v117: a vida embaixo da caixa do nome; a placa sobe um pouco para dar o lugar
    local quem = k
    local hv = coop_vida_tem(quem) and math.floor(21 * esc + 0.5) or 0
    if hv > 0 then cy = cy - hv - 4 end

    local w1, h1 = medir(fonte_nome, nome)
    local w2, h2 = 0, 0
    if pers ~= "" then w2, h2 = medir(fonte_pers, pers) end
    local gap = pers ~= "" and 16 or 0
    local W = w1 + gap + w2

    -- v117: fora da tela nao ha o que desenhar
    local okt, tela = pcall(imgui.get_display_size)
    if okt and tela and tela.x > 0 and (cx + W / 2 < -40 or cx - W / 2 > tela.x + 40 or cy < -40 or cy - h1 - 8 > tela.y + 40) then return end

    local x = math.floor(cx - W / 2)
    local y = math.floor(cy - h1 - 8)
    local ly = math.floor(cy - 3) -- linha embaixo dos nomes

    -- faixa escura atras (bem leve)
    faixa(x - 26, y - 2, W + 52, ly - y + 8 + hv, 8, 6, 14, alfa * 0.42, 30, 2.2)

    -- textos
    escrever(fonte_nome, nome, x, y, alfa, 255, 255, 255)
    if pers ~= "" then
        -- pontinho entre os dois nomes
        local px = math.floor(x + w1 + gap / 2 - 1.5)
        local py = math.floor(y + h1 / 2)
        draw.filled_rect(px, py, 3, 3, cor(alfa * 0.9, 185, 150, 255))
        escrever(fonte_pers, pers, x + w1 + gap, y + (h1 - h2) - 1, alfa, 196, 168, 255)
    end

    -- linha fina na cor do jogador que some nas pontas, com um brilho fraco embaixo
    faixa(x - 18, ly, W + 36, 2, c[1], c[2], c[3], alfa, 36, 2.0)
    faixa(x - 6, ly, W + 12, 1, 235, 230, 255, alfa * 0.75, 24, 1.6)
    faixa(x - 12, ly + 2, W + 24, 2, c[1], c[2], c[3], alfa * 0.28, 24, 1.6)
    if hv > 0 then
        local lw = math.floor(math.max(100 * esc, math.min(170 * esc, W + 10)))
        coop_vida_linha(nil, quem, math.floor(x + W / 2 - lw / 2), ly + 5, lw, hv - 1, math.max(150, alfa), esc)
    end
end

coop_extras = coop_extras or {}
coop_extras.vi = coop_vida_minha -- v117: { % da vida, 1 se caido }
