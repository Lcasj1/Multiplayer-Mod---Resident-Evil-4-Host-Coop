-- coop_mapa.lua (v115): onde estao os amigos. O mesmo arquivo nas versoes de 2 e de 4.
-- 1) No mapa do jogo: um marcador para cada amigo, na cor dele, com o nome e a distancia. Se ele estiver fora do pedaco que aparece, a
--    marca fica na beirada, apontando para ele. O jogo usa 1 m = 1 unidade no mapa (MapManager.ConvertGamePosToGuiPos = x, z), entao basta
--    saber onde dois pontos do mapa estao na tela: a origem (o painel que segura os icones) e o icone do proprio Leon.
-- 2) Minimapa quadrado no canto (F10 > Tela): o desenho das areas vem do coop_mapa_dados.lua. O norte fica sempre para cima, como no mapa do jogo.
-- Este arquivo so le: nao muda nada no jogo e nao tem gancho. O que e do jogo e lido no LateUpdateBehavior; o desenho so usa numeros prontos.
-- Campo no pacote: mz = numero da area (fase) em que estou, para o outro saber se estamos na mesma parte (vila, castelo, ilha).
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local op = { marca = true, mini = true, canto = "ie", tam = 100, alcance = 35, forca = 70 }
pcall(function()
    local c = json.load_file("coop/mapa.json")
    if type(c) ~= "table" then return end
    if c.marca ~= nil then op.marca = c.marca == true end
    if c.mini ~= nil then op.mini = c.mini == true end
    if c.canto == "ie" or c.canto == "me" or c.canto == "sd" then op.canto = c.canto end
    op.tam = math.max(60, math.min(180, tonumber(c.tam) or op.tam))
    op.alcance = math.max(15, math.min(100, tonumber(c.alcance) or op.alcance))
    op.forca = math.max(20, math.min(100, tonumber(c.forca) or op.forca))
end)
local function salvar() pcall(json.dump_file, "coop/mapa.json", op) end

local linhas, erros, pausado = {}, 0, false
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 60 then table.remove(linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/mapa_log.json", linhas) end
end
local function tentar(onde, f, ...)
    if pausado then return end
    local ok, a, b = pcall(f, ...)
    if ok then return a, b end
    erros = erros + 1
    if erros <= 8 then L("erro em " .. onde .. ": " .. tostring(a):sub(1, 200)) end
    if erros >= 40 then pausado = true; L("parei: erros demais nesta sessao") end
end
local function unico(n) return sdk.get_managed_singleton(n) end
local floor, sqrt, abs, max, min = math.floor, math.sqrt, math.abs, math.max, math.min

---------------------------------------------------------------- quem esta na sessao
local eu = nil        -- { x, y, z, fx, fz (para onde o corpo olha), cx, cz (para onde a camera olha), est, cena, andar }
local amigos = {}     -- lista de { k, nome, cor = {r,g,b}, x, y, z, fx, fz, dist, cena, andar }
local lisos = {}      -- posicao suavizada por jogador
local function outros()
    if coop_outros then return coop_outros(3) end
    local M = coop_mundo_lib
    return M and M.outros(3) or {}
end
local function nome_de(J)
    local n
    if coop_nome_de then n = coop_nome_de(J.k)
    else
        n = coop_nome_dele
        if not n or #n == 0 then n = type(J.r.nm) == "string" and J.r.nm or nil end
    end
    if not n or #n == 0 then n = TR("Amigo", "Friend") end
    return coop_cortar and coop_cortar(n, 16) or n:sub(1, 16)
end
local ROXO = { 160, 118, 255 }
local function cor_de(k) return coop_cor_jogador and coop_cor_jogador(k) or ROXO end
local function giro(x, y, z, w) return 2 * (x * z + w * y), 1 - 2 * (x * x + y * y) end

---------------------------------------------------------------- cena (vila, castelo, ilha) e andar
local CENAS = { [4] = 1, [5] = 2, [6] = 3 }
local function cena_de(est) return est and CENAS[floor(est / 10000)] or nil end
local EST = nil -- numero da area -> andares em que ela aparece no mapa
local function andares_de(est)
    if not EST then
        EST = {}
        for ch, d in pairs(coop_mapa_dados or {}) do
            local a = tonumber(ch:match(":(%-?%d+)$"))
            for _, e in ipairs(d.e) do EST[e] = EST[e] or {}; EST[e][#EST[e] + 1] = a end
        end
        for _, l in pairs(EST) do table.sort(l) end
    end
    return EST[est]
end
local function inteiro(v)
    v = tonumber(v)
    if not v then return nil end
    v = floor(v)
    return v >= 0x80000000 and v - 0x100000000 or v
end
-- o andar, pela mesma conta que o jogo faz quando abre o mapa; antes = o ultimo andar que valeu
local function andar_de(x, y, z, est, antes)
    local cena = cena_de(est)
    if not cena then return nil, nil end
    local l, f = andares_de(est), nil
    if l and #l == 1 then return cena, l[1] end
    pcall(function()
        if unico("chainsaw.LevelMapDataManager"):call("get_HasInitialized") ~= true then return end
        local mm = unico("chainsaw.MapManager")
        local s = mm:call("findSectionFromPos", Vector3f.new(x, y, z), est)
        f = s and inteiro(mm:call("getSectionToFloor", s))
    end)
    if f and f ~= 0 and coop_mapa_dados and coop_mapa_dados[cena .. ":" .. f] then return cena, f end
    if l then
        for _, a in ipairs(l) do if a == antes then return cena, a end end
        return cena, l[1]
    end
    return cena, antes
end

---------------------------------------------------------------- leitura do jogo
local motivo = "" -- por que o minimapa nao aparece agora (linha no F10)
-- telas do jogo que cobrem tudo (chainsaw.GuiType): menu inicial, salvar, documentos, fim de jogo, Esc, mercador, maleta, examinar, carregando,
-- opcoes, tutorial grande, mapa, fim de capitulo, binoculo, modo foto
local TELAS = { 53, 61, 62, 105, 107, 5, 8, 9, 10, 12, 41, 42, 43, 46, 56, 60, 65, 71, 73, 82, 83, 84, 112, 113, 114, 123, 124, 125 }
local CERTAS = { [53] = true, [61] = true, [62] = true, [105] = true, [107] = true } -- ja usadas pelo mod no jogo real
local ignoradas = {}  -- tela que o jogo diz aberta com o Leon andando: nao cobre nada, deixa de contar
local andando = { t = nil, m = 0, x = 0, z = 0 }
local function porque_esconder()
    local gm = unico("chainsaw.GuiManager")
    if not gm then return TR("o jogo ainda está carregando", "the game is still loading") end
    if gm:call("get_IsPlayingEvent") == true or gm:call("get_IsCameraDemo") == true then andando.t = nil; return TR("cutscene", "cutscene") end
    if unico("share.PauseManager"):call("isPaused()") == true then andando.t = nil; return TR("jogo pausado", "game paused") end
    for _, t in ipairs(TELAS) do
        if not ignoradas[t] and gm:call("isOpenGui(chainsaw.GuiType, chainsaw.RenderOutputType)", t, 2) == true then
            if not CERTAS[t] and eu then
                if andando.t ~= t then andando.t, andando.m = t, 0
                else
                    local d = abs(eu.x - andando.x) + abs(eu.z - andando.z)
                    if d < 2 then andando.m = andando.m + d end
                    if andando.m > 6 then ignoradas[t] = true; L("tela " .. t .. " aberta com o Leon andando: nao conta mais") end
                end
                andando.x, andando.z = eu.x, eu.z
            end
            return TR("menu do jogo aberto", "game menu open") .. " (" .. t .. ")"
        end
    end
    andando.t = nil
    return nil
end
local mz = nil
local function ler_jogador(quadro)
    local cm = unico("chainsaw.CharacterManager")
    local ctx = cm and cm:call("getPlayerContextRef")
    local p = ctx and ctx:call("get_Position")
    if not p then eu, mz = nil, nil; return end
    local e = eu or { visto = -1 }
    e.x, e.y, e.z = p.x, p.y, p.z
    local q = ctx:call("get_Rotation")
    if q then e.fx, e.fz = giro(q.x, q.y, q.z, q.w) end
    local ok, a = pcall(function() return sdk.get_primary_camera():call("get_GameObject"):call("get_Transform"):call("get_AxisZ") end)
    if ok and a then
        local n = sqrt(a.x * a.x + a.z * a.z)
        if n > 0.05 then e.cx, e.cz = -a.x / n, -a.z / n end
    end
    if quadro >= e.visto then
        e.visto = quadro + 20
        local est = inteiro(ctx:call("get_CurrentStageID"))
        if est and est > 0 then
            mz = est
            local c, f = andar_de(e.x, e.y, e.z, est, e.cena == cena_de(est) and e.andar or nil)
            e.est, e.cena, e.andar = est, c, f
        end
    end
    eu = e
end
local info = {} -- por jogador: cena e andar, olhados de vez em quando
local function ler_amigos(quadro)
    local l, vistos = {}, {}
    local function por(k, nome, x, y, z, q, est)
        x, y, z = tonumber(x), tonumber(y), tonumber(z)
        if not (x and y and z) or x ~= x or y ~= y or z ~= z then return end
        vistos[k] = true
        local s = lisos[k]
        if not s or abs(s.x - x) + abs(s.z - z) > 12 then s = { x = x, y = y, z = z }; lisos[k] = s end
        s.x, s.y, s.z = s.x + (x - s.x) * 0.25, s.y + (y - s.y) * 0.25, s.z + (z - s.z) * 0.25
        local a = { k = k, nome = nome, cor = cor_de(k), x = s.x, y = s.y, z = s.z }
        if type(q) == "table" and tonumber(q[4]) then a.fx, a.fz = giro(q[1], q[2], q[3], q[4]) end
        a.dist = sqrt((s.x - eu.x) ^ 2 + (s.y - eu.y) ^ 2 + (s.z - eu.z) ^ 2)
        local i = info[k] or { visto = -1 }
        info[k] = i
        if quadro >= i.visto or i.est ~= est then
            i.visto, i.est = quadro + 40 + k * 3, est
            if est then i.cena, i.andar = andar_de(x, y, z, est, i.cena == cena_de(est) and i.andar or nil) else i.cena, i.andar = eu.cena, nil end
        end
        a.cena, a.andar = i.cena, i.andar
        l[#l + 1] = a
    end
    for _, J in ipairs(outros()) do
        if J.r and J.r.x then por(J.k, nome_de(J), J.r.x, J.r.y, J.r.z, J.r.r, tonumber(J.r.mz)) end
    end
    local t = coop_parceiro_teste -- o boneco do teste sozinho
    if type(t) == "table" and t.x and #l == 0 then por(coop_slot_teste and coop_slot_teste() or 2, TR("Teste", "Test"), t.x, t.y, t.z, nil, mz) end
    for k in pairs(lisos) do if not vistos[k] then lisos[k], info[k] = nil, nil end end
    amigos = l
end

---------------------------------------------------------------- o mapa grande do jogo
-- conta que leva (x, z) da fase para a tela do jogo (1920 x 1080): tx = ox + a*x - b*z ; ty = oy + b*x + a*z
local grande = nil
local avisei = {}
local function uma_vez(m) if not avisei[m] then avisei[m] = true; L(m) end end
local function vec(o, m) local v = o:call(m); return v.x, v.y end
local function conta(painel)
    if not painel then return nil end
    local lx, ly = vec(painel, "get_Position")
    if abs(lx - eu.x) + abs(ly - eu.z) > 40 then return nil end -- nao e o painel que anda com o Leon
    local n = lx * lx + ly * ly
    if n < 16 then return nil end -- Leon quase na origem do mundo: os dois pontos ficam juntos demais
    local pai = painel:call("get_Parent")
    if not pai then return nil end
    local ox, oy = vec(pai, "get_GlobalPosition")
    local gx, gy = vec(painel, "get_GlobalPosition")
    local dx, dy = gx - ox, gy - oy
    local a, b = (dx * lx + dy * ly) / n, (dy * lx - dx * ly) / n
    local esc = sqrt(a * a + b * b)
    if not (esc > 0.05 and esc < 500) then return nil end
    return { ox = ox, oy = oy, a = a, b = b, esc = esc }
end
local ultima = nil -- giro e tamanho que valeram por ultimo, para quando o Leon esta na origem
local function ler_grande()
    grande = nil
    if not op.marca or #amigos == 0 then return end
    local mm = unico("chainsaw.MapManager")
    if not mm or mm:call("isMapGuiOpen") ~= true then return end
    local ib = mm:call("get_IconBehavior")
    if not ib or inteiro(ib:call("get_CurrStep")) ~= 1 then return end -- 1 = mapa pronto, com os icones andando
    local p = ib:get_field("PlayerIconPanel")
    local pai = p and p:call("get_Parent")
    if not pai or pai:call("get_ActualVisible") == false then return end
    local g = conta(p) or conta(ib:get_field("PlayerIconIconMapPanel")) or conta(pai)
    if g then ultima = g; uma_vez(string.format("mapa: escala %.3f, giro %.0f graus", g.esc, math.deg(math.atan(g.b, g.a))))
    elseif ultima and abs(eu.x) + abs(eu.z) < 8 then
        local gx, gy = vec(p, "get_GlobalPosition")
        g = { a = ultima.a, b = ultima.b, esc = ultima.esc, ox = gx - (ultima.a * eu.x - ultima.b * eu.z), oy = gy - (ultima.b * eu.x + ultima.a * eu.z) }
    else
        local x, y = vec(p, "get_Position")
        uma_vez(string.format("mapa: nao achei a posicao do icone do Leon (icone %.1f %.1f, Leon %.1f %.1f)", x, y, eu.x, eu.z))
        return
    end
    g.cena = inteiro(mm:call("get_CurrMapSceneID"))
    g.cena = g.cena and g.cena >= 10000 and g.cena <= 30000 and floor(g.cena / 10000) or nil
    g.andar = inteiro(mm:call("get_CurrMapFloorID"))
    if not g.andar or g.andar == 0 or abs(g.andar) > 10 then g.andar = nil end
    grande = g
end

local quadro, esconder, lido = 0, true, 0
re.on_application_entry("LateUpdateBehavior", function()
    quadro = quadro + 1
    lido = os.clock()
    if pausado or not (op.mini or op.marca) then eu, amigos, grande = nil, {}, nil; return end
    tentar("jogador", ler_jogador, quadro)
    if not eu then amigos, grande, esconder = {}, nil, true; motivo = TR("fora da campanha", "not in the campaign"); return end
    tentar("amigos", ler_amigos, quadro)
    if quadro % 5 == 0 then
        local ok, m = pcall(porque_esconder)
        esconder, motivo = not ok or m ~= nil, ok and m or ""
    end
    -- o mapa grande so e olhado com um menu do jogo aberto
    if esconder and op.marca then tentar("mapa do jogo", ler_grande) else grande = nil end
end)

---------------------------------------------------------------- desenho
local function cor(r, g, b, a) a = a < 0 and 0 or a > 1 and 1 or a; return (floor(a * 255 + 0.5) << 24) | (b << 16) | (g << 8) | r end
local fonte = nil
pcall(function() fonte = imgui.load_font("coop_placa_sb.ttf", 16) end)
local D = nil
local pa, pb, pc = { 0, 0 }, { 0, 0 }, { 0, 0 } -- pontos reaproveitados: nada de criar tabela por linha em todo quadro
local function linha(x1, y1, x2, y2, c, e) pa[1], pa[2], pb[1], pb[2] = x1, y1, x2, y2; D:add_line(pa, pb, c, e) end
local function ret(x1, y1, x2, y2, c, r) pa[1], pa[2], pb[1], pb[2] = x1, y1, x2, y2; D:add_rect_filled(pa, pb, c, r or 0, 0) end
local function bola(x, y, r, c) pa[1], pa[2] = x, y; D:add_circle_filled(pa, r, c, 0) end
local function tri(x1, y1, x2, y2, x3, y3, c) pa[1], pa[2], pb[1], pb[2], pc[1], pc[2] = x1, y1, x2, y2, x3, y3; D:add_triangle_filled(pa, pb, pc, c) end
local medidas = {}
local function texto(s, x, y, c, tam, meio, sombra)
    if fonte then imgui.push_font(fonte, tam) end
    pcall(function()
        if meio then
            local k = floor(tam * 4) .. s
            local w = medidas[k]
            if not w then
                if (medidas.n or 0) > 300 then medidas = {} end
                w = imgui.calc_text_size(s).x; medidas[k] = w; medidas.n = (medidas.n or 0) + 1
            end
            x = x - w * meio
        end
        x, y = floor(x + 0.5), floor(y + 0.5)
        if sombra then pa[1], pa[2] = x + 1, y + 1; D:add_text(pa, sombra, s) end
        pa[1], pa[2] = x, y; D:add_text(pa, c, s)
    end)
    if fonte then imgui.pop_font() end
end
-- seta que aponta para (dx, dy), com contorno escuro
local function seta(x, y, dx, dy, r, c, borda)
    local n = sqrt(dx * dx + dy * dy)
    if n < 0.001 then bola(x, y, r * 0.7, c); return end
    dx, dy = dx / n, dy / n
    for i = borda and 1 or 2, 2 do
        local R, w = i == 1 and r + 2.2 or r, i == 1 and borda or c
        local bx, by = x - dx * R * 0.75, y - dy * R * 0.75
        tri(x + dx * R * 1.15, y + dy * R * 1.15, bx - dy * R * 0.8, by + dx * R * 0.8, x - dx * R * 0.35, y - dy * R * 0.35, w)
        tri(x + dx * R * 1.15, y + dy * R * 1.15, bx + dy * R * 0.8, by - dx * R * 0.8, x - dx * R * 0.35, y - dy * R * 0.35, w)
    end
end

---------------------------------------------------------------- desenho das areas
local CEL = 16 -- metros de cada quadradinho do indice
local prontos, ordem = {}, {} -- andares ja abertos (no maximo 3 na memoria)
local function abrir(ch)
    local p = prontos[ch]
    if p ~= nil then return p end
    local d = coop_mapa_dados and coop_mapa_dados[ch]
    if not d then prontos[ch] = false; return false end
    local seg, idx, chao, idc = {}, {}, {}, {}
    local function marcar(t, i, x1, y1, x2, y2)
        if x1 > x2 then x1, x2 = x2, x1 end
        if y1 > y2 then y1, y2 = y2, y1 end
        for cx = floor(x1 / CEL), floor(x2 / CEL) do
            for cy = floor(y1 / CEL), floor(y2 / CEL) do
                local k = cx * 4096 + cy
                local l = t[k]
                if not l then l = {}; t[k] = l end
                l[#l + 1] = i
            end
        end
    end
    for tr in d.l:gmatch("[^;]+") do
        local x, y = nil, nil
        for a, b in tr:gmatch("(%-?%d+) (%-?%d+)") do
            a, b = a / 10, b / 10
            if x then
                local nx, ny = x + a, y + b
                local i = #seg + 1
                seg[i], seg[i + 1], seg[i + 2], seg[i + 3] = x, y, nx, ny
                marcar(idx, i, x, y, nx, ny)
                x, y = nx, ny
            else x, y = a, b end
        end
    end
    for a, b, w, h in d.r:gmatch("(%-?%d+) (%-?%d+) (%d+) (%d+)") do
        a, b, w, h = tonumber(a), tonumber(b), tonumber(w), tonumber(h)
        local i = #chao + 1
        chao[i], chao[i + 1], chao[i + 2], chao[i + 3] = a, b, a + w, b + h
        marcar(idc, i, a, b, a + w - 0.01, b + h - 0.01)
    end
    p = { seg = seg, idx = idx, chao = chao, idc = idc }
    prontos[ch] = p
    ordem[#ordem + 1] = ch
    if #ordem > 3 then prontos[table.remove(ordem, 1)] = nil end
    return p
end
-- o que esta perto: refeito so quando o Leon muda de quadradinho
local perto = { ch = nil, s = {}, c = {} }
local function juntar(ch, x, z, r)
    local cx, cz = floor(x / 8), floor(z / 8)
    if perto.ch == ch and perto.cx == cx and perto.cz == cz and perto.r == r then return perto end
    local p = abrir(ch)
    perto = { ch = ch, cx = cx, cz = cz, r = r, s = {}, c = {} }
    if not p then return perto end
    local x1, z1, x2, z2 = cx * 8 - r, cz * 8 - r, cx * 8 + 8 + r, cz * 8 + 8 + r
    local function pegar(t, orig, dest)
        local ja, n = {}, 0
        for a = floor(x1 / CEL), floor(x2 / CEL) do
            for b = floor(z1 / CEL), floor(z2 / CEL) do
                local l = t[a * 4096 + b]
                if l then
                    for q = 1, #l do
                        local i = l[q]
                        if not ja[i] then
                            ja[i] = true
                            dest[n + 1], dest[n + 2], dest[n + 3], dest[n + 4] = orig[i], orig[i + 1], orig[i + 2], orig[i + 3]
                            n = n + 4
                        end
                    end
                end
            end
        end
    end
    pegar(p.idx, p.seg, perto.s)
    pegar(p.idc, p.chao, perto.c)
    return perto
end

local alfa = 0
local function desenhar_mini(W, H, dt)
    local quer = op.mini and eu and not esconder and (#amigos > 0 or eu.andar ~= nil)
    alfa = max(0, min(1, alfa + (quer and dt or -dt) * 5))
    if alfa <= 0.01 or not eu then return end
    local e = min(W / 1920, H / 1080)
    local T = floor(200 * e * op.tam / 100)
    local mg = floor(30 * e)
    local X, Y = mg, H - mg - T
    if op.canto == "me" then Y = floor((H - T) / 2) elseif op.canto == "sd" then X, Y = W - mg - T, mg end
    local f = alfa * op.forca / 100
    local r, k = op.alcance, T / (2 * op.alcance)
    local CX, CY = X + T / 2, Y + T / 2
    ret(X, Y, X + T, Y + T, cor(10, 11, 14, 0.62 * f), 4 * e)
    pa[1], pa[2], pb[1], pb[2] = X + 1, Y + 1, X + T - 1, Y + T - 1
    D:push_clip_rect(pa, pb, true)
    local ok, erro = pcall(function()
        local bx, bz = CX - eu.x * k, CY - eu.z * k
        if eu.andar then
            local p = juntar(eu.cena .. ":" .. eu.andar, eu.x, eu.z, r)
            local c, s = p.c, p.s
            local x1, y1, x2, y2 = X, Y, X + T, Y + T
            local cc = cor(170, 176, 190, 0.26 * f)
            for i = 1, #c, 4 do
                local a, b, a2, b2 = floor(bx + c[i] * k + 0.5), floor(bz + c[i + 1] * k + 0.5), floor(bx + c[i + 2] * k + 0.5), floor(bz + c[i + 3] * k + 0.5)
                if a2 > x1 and a < x2 and b2 > y1 and b < y2 then ret(a, b, a2, b2, cc) end
            end
            local cl, esp = cor(226, 228, 236, 0.72 * f), max(1, 1.3 * e)
            for i = 1, #s, 4 do
                local a, b, a2, b2 = bx + s[i] * k, bz + s[i + 1] * k, bx + s[i + 2] * k, bz + s[i + 3] * k
                if (a > x1 or a2 > x1) and (a < x2 or a2 < x2) and (b > y1 or b2 > y1) and (b < y2 or b2 < y2) then linha(a, b, a2, b2, cl, esp) end
            end
        end
        -- para onde a camera olha: um leque bem fraco
        if eu.cx then
            local R, c, s = 30 * e, 0.88, 0.47
            tri(CX, CY, CX + (eu.cx * c - eu.cz * s) * R, CY + (eu.cz * c + eu.cx * s) * R, CX + (eu.cx * c + eu.cz * s) * R, CY + (eu.cz * c - eu.cx * s) * R, cor(255, 255, 255, 0.16 * f))
        end
    end)
    D:pop_clip_rect()
    pa[1], pa[2], pb[1], pb[2] = X, Y, X + T, Y + T
    D:add_rect(pa, pb, cor(255, 255, 255, 0.22 * f), 4 * e, 0, 1)
    if not ok then error(erro, 0) end
    -- eu e os amigos, com um pouco mais de forca que o desenho
    local fm = alfa * min(1, op.forca / 100 + 0.25)
    local escuro = cor(0, 0, 0, 0.6 * fm)
    seta(CX, CY, eu.fx or 0, eu.fz or -1, 6.5 * e, cor(255, 255, 255, 0.95 * fm), escuro)
    local lim = T / 2 - 9 * e
    for _, a in ipairs(amigos) do
        if a.cena == eu.cena or not a.cena or not eu.cena then
            local dx, dy = (a.x - eu.x) * k, (a.z - eu.z) * k
            local c, m = cor(a.cor[1], a.cor[2], a.cor[3], fm), max(abs(dx), abs(dy))
            if m <= lim then
                local x, y = CX + dx, CY + dy
                if a.fx then seta(x, y, a.fx, a.fz, 6.5 * e, c, escuro) else bola(x, y, 6 * e, escuro); bola(x, y, 4.5 * e, c) end
                local dh = a.y - eu.y
                if abs(dh) > 2.5 then -- mais alto ou mais baixo que eu
                    local s, tx = dh > 0 and -1 or 1, x + 11 * e
                    tri(tx - 3.5 * e, y - 2 * e * s, tx + 3.5 * e, y - 2 * e * s, tx, y + 3.5 * e * s, c)
                end
            else
                local q = lim / m
                local x, y = CX + dx * q, CY + dy * q
                seta(x, y, dx, dy, 5 * e, c, escuro)
                local fora, tam = floor(a.dist + 0.5) .. " m", 12 * e
                local n = sqrt(dx * dx + dy * dy)
                local tx, ty = x - dx / n * 17 * e, y - dy / n * 15 * e
                tx, ty = max(X + 18 * e, min(X + T - 18 * e, tx)), max(Y + 8 * e, min(Y + T - 8 * e, ty))
                texto(fora, tx, ty - tam * 0.55, c, tam, 0.5, escuro)
            end
        end
    end
end

local LUGAR = { { "Vila", "Village" }, { "Castelo", "Castle" }, { "Ilha", "Island" } }
local function desenhar_grande(W, H)
    local g = grande
    if not g or not eu then return end
    local e = min(W / 1920, H / 1080)
    local ex, ey = (W - 1920 * e) / 2, (H - 1080 * e) / 2
    local x1, x2, y1, y2 = 70, 1850, 135, 960 -- a beirada onde a marca para (abas em cima, comandos embaixo)
    local longe = 0
    for _, a in ipairs(amigos) do
        local c, sombra = cor(a.cor[1], a.cor[2], a.cor[3], 1), cor(0, 0, 0, 0.75)
        if a.cena and g.cena and a.cena ~= g.cena then
            longe = longe + 1
            local l = LUGAR[a.cena]
            texto(a.nome .. ": " .. TR(l[1], l[2]), ex + 60 * e, ey + (930 - longe * 26) * e, c, 18 * e, nil, sombra)
        else
            local tx, ty = g.ox + g.a * a.x - g.b * a.z, g.oy + g.b * a.x + g.a * a.z
            local px, py = max(x1, min(x2, tx)), max(y1, min(y2, ty))
            local fora = px ~= tx or py ~= ty
            local x, y = ex + px * e, ey + py * e
            local outro = g.andar and a.andar and a.andar ~= g.andar
            if fora then seta(x, y, tx - px, ty - py, 11 * e, c, sombra)
            else
                bola(x, y, 15 * e, cor(a.cor[1], a.cor[2], a.cor[3], 0.22))
                if a.fx then seta(x, y, g.a * a.fx - g.b * a.fz, g.b * a.fx + g.a * a.fz, 11 * e, c, sombra)
                else bola(x, y, 10 * e, sombra); bola(x, y, 8 * e, c) end
            end
            local s = a.nome .. "  " .. floor(a.dist + 0.5) .. " m"
            if outro and not fora then s = s .. (a.andar > g.andar and TR("  (andar de cima)", "  (floor above)") or TR("  (andar de baixo)", "  (floor below)")) end
            local meio = px < 220 and 0 or px > 1700 and 1 or 0.5
            texto(s, x + (meio == 0 and 18 or meio == 1 and -18 or 0) * e, y + (py > 900 and -38 or 16) * e, c, 17 * e, meio, sombra)
        end
    end
end

local t_ant = os.clock()
re.on_frame(function()
    local t = os.clock()
    local dt = min(0.1, t - t_ant); t_ant = t
    if t - lido > 0.5 then eu, amigos, grande = nil, {}, nil end -- o jogo parou de andar (carregando): nao desenhar numero velho
    if pausado or not eu and alfa <= 0.01 then alfa = 0; return end
    if not (op.mini or grande) and alfa <= 0.01 then return end
    D = nil
    pcall(function() D = imgui.get_foreground_draw_list() end)
    if not D then return end
    local tela = imgui.get_display_size()
    if op.mini or alfa > 0.01 then tentar("minimapa", desenhar_mini, tela.x, tela.y, dt) end
    if grande then tentar("marcador", desenhar_grande, tela.x, tela.y) end
end)

---------------------------------------------------------------- pacote, reset e F10 > Tela
coop_extras = coop_extras or {}
coop_extras.mz = function() return mz end
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    lisos, info, amigos, grande, eu = {}, {}, {}, nil, nil
    if coop_reset_manual then erros, pausado, avisei, ultima = 0, false, {}, nil end
end
function coop_mapa_menu(U)
    U.cartao("tel_mapa", TR("Mapa e minimapa", "Map and minimap"), function()
        local m, v = U.chave("mapm", TR("Mostrar os amigos no mapa", "Show friends on the map"), TR("Marca no mapa do jogo onde cada um está.", "Marks where everyone is on the game's map."), op.marca)
        if m then op.marca = v; salvar() end
        m, v = U.chave("mapq", TR("Minimapa", "Minimap"), TR("Quadrado pequeno no canto. Some nas cutscenes e nos menus.", "Small square in the corner. Hidden in cutscenes and menus."), op.mini)
        if m then op.mini = v; salvar() end
        if op.mini then
            m, v = U.escolha("mapc", TR("Lugar na tela", "Place on screen"), { { "ie", TR("Embaixo, à esquerda", "Bottom left") }, { "me", TR("No meio, à esquerda", "Middle left") }, { "sd", TR("Em cima, à direita", "Top right") } }, op.canto)
            if m then op.canto = v; salvar() end
            m, v = U.barra("mapt", TR("Tamanho do minimapa", "Minimap size"), op.tam, 60, 180, 5, "%"); if m then op.tam = v; salvar() end
            m, v = U.barra("mapa", TR("Distância que aparece", "Distance shown"), op.alcance, 15, 100, 5, " m"); if m then op.alcance = v; salvar() end
            m, v = U.barra("mapf", TR("Força do minimapa", "Minimap opacity"), op.forca, 20, 100, 5, "%"); if m then op.forca = v; salvar() end
        end
        if pausado then U.info(TR("O mapa parou por causa de erros. Use Reiniciar o co-op.", "The map stopped because of errors. Use Restart co-op."), U.AMARELO)
        elseif op.mini and motivo ~= "" then U.info(TR("Escondido agora: ", "Hidden right now: ") .. motivo) end
    end)
end
-- so para os testes
coop_mapa_teste = { ver = function() return { eu = eu, amigos = amigos, grande = grande, esconder = esconder, motivo = motivo, alfa = alfa, pausado = pausado, erros = erros, perto = perto, op = op, linhas = linhas } end }
