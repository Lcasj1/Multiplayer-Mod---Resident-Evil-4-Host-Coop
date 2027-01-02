-- v116: painel que aparece sozinho com a maleta aberta, no lugar da bandeja de descartar (a direita), para dar itens a um amigo.
-- Com a maleta aberta nada sai da grade dela: os cliques so montam a lista (coop_largar_reservar). Quando a maleta fecha, o coop_largar.lua
-- tira os itens e larga aos pes do amigo, um por vez. Assim o desenho da grade e o inventario nunca se desencontram.
-- Como sei que a maleta esta na tela: o jogo chama AcControlBehaviorHub.update a cada quadro. O passo da maleta (AttacheCaseController.CurrStep)
-- diz se a bandeja do jogo esta la (2, 4 e 6): nessa hora o painel sai da frente.
-- O clique no painel nao chega na maleta: AcControlBehaviorHub.updateMouseInput so copia os cliques do mouse para a tela dela, e e pulado
-- enquanto o ponteiro esta em cima do painel.
local TR = coop_tr or function(pt) return pt end
local op = { ligado = true }
pcall(function() local c = json.load_file("coop/mala.json"); if type(c) == "table" and c.ligado ~= nil then op.ligado = c.ligado == true end end)
local linhas, ultima = {}, nil
local function L(s) -- coop/mala_log.json: para saber por que o painel nao apareceu
    if s == ultima or #linhas > 120 then return end
    ultima = s
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. s
    if coop_log_gravar then coop_log_gravar("coop/mala_log.json", linhas) end
end

---------------------------------------------------------------- a maleta do jogo
local hub, hub_em = nil, -10
local em_cima, por_cima = false, false -- ponteiro sobre o painel; painel desenhado agora
pcall(function()
    local td = sdk.find_type_definition("chainsaw.AcControlBehaviorHub")
    sdk.hook(td:get_method("update"), function(args)
        local agora = os.clock()
        pcall(function()
            local a = sdk.to_int64(args[2])
            if not hub or hub:get_address() ~= a then hub = sdk.to_managed_object(args[2]):add_ref() end
            hub_em = agora
        end)
    end, function(r) return r end)
    sdk.hook(td:get_method("updateMouseInput"), function()
        if por_cima and em_cima and os.clock() - hub_em < 0.3 then return sdk.PreHookResult.SKIP_ORIGINAL end
    end, function(r) return r end)
end)
function coop_mala_aberta() return hub ~= nil and os.clock() - hub_em < 0.25 end
local function numero(v) return tonumber(v) and math.floor(tonumber(v)) or nil end
-- nil = nao mostrar; 1 = normal; menos que 1 = apagado (outra janela do jogo por cima)
local LOJAS = { 56, 60, 131, 133, 138 } -- mercador, maquina de escrever (guarda-volumes), enfeites
local function situacao()
    if not coop_mala_aberta() then return nil end
    local ok, v = pcall(function()
        if hub:get_field("_IsArmoury") == true or hub:get_field("_IsCaseSellMode") == true or hub:get_field("_IsCaseCustomMode") == true then L("maleta: outra tela"); return nil end
        local gm = sdk.get_managed_singleton("chainsaw.GuiManager")
        for _, t in ipairs(LOJAS) do if gm:call("isOpenGui(chainsaw.GuiType, chainsaw.RenderOutputType)", t, 2) == true then L("maleta: loja " .. t); return nil end end
        local ac = hub:call("get_AttacheCaseController")
        local passo = ac and numero(ac:call("get_CurrStep"))
        L("maleta: passo " .. tostring(passo))
        if passo ~= 3 then return nil end
        local cm = nil
        pcall(function() local c = hub:call("get_CommandMenuGuiBehavior"); if c and numero(c:call("get_CurrStep")) == 1 then cm = numero(c:call("get_CurrMode")) end end)
        return cm and cm > 0 and 0.3 or 1
    end)
    if not ok then L("situacao: " .. tostring(v)); return nil end
    return v
end

---------------------------------------------------------------- mouse
local tm = sdk.find_type_definition("via.hid.Mouse")
local function dois(p, a, b)
    local ok, x, y = pcall(function() return p:get_field(a), p:get_field(b) end)
    if ok and x then return x, y end
    return p[a], p[b]
end
local m1, m2 = { em = -1 }, { em = -1 } -- as duas leituras: o Windows (imgui) e o jogo
local function anotar(m, x, y)
    if not x or not y or x ~= x or y ~= y then m.x = nil; return end
    if m.x and (math.abs(m.x - x) > 0.5 or math.abs(m.y - y) > 0.5) then m.em = os.clock() end
    m.x, m.y = x, y
end
local baixo, clicou, roda = false, false, 0
local function ler_mouse(W, H)
    pcall(function()
        local m = imgui.get_mouse()
        if m.x > -10000 and m.y > -10000 then anotar(m1, m.x, m.y) else m1.x = nil end
    end)
    pcall(function()
        local x, y = dois(tm:get_method("get_ViewCursorPosition"):call(nil), "x", "y")
        local v = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_MainView()"):call("get_Size")
        local w, h = dois(v, "w", "h")
        if w and h and w > 0 and h > 0 then anotar(m2, x / w * W, y / h * H) end
    end)
    -- vale a que se mexeu por ultimo; empate: a do Windows
    local m = m1.x and (not m2.x or m1.em >= m2.em - 0.2) and m1 or m2
    local b = reframework:is_key_down(0x01) == true
    roda = 0
    pcall(function()
        local d = tm:get_method("get_Device"):call(nil)
        roda = d:call("get_WheelDelta") or 0
        if (math.floor(tonumber(d:call("get_Button")) or 0) & 1) == 1 then b = true end
    end)
    clicou, baixo = b and not baixo, b
    return m.x, m.y
end

---------------------------------------------------------------- desenho, com as cores da bandeja do jogo
local function cor(r, g, b, a)
    a = math.max(0, math.min(255, math.floor((a or 1) * 255 + 0.5)))
    return (a << 24) | (b << 16) | (g << 8) | r
end
local D, S, ALFA = nil, 1, 1
local function ret(x, y, w, h, c, r) if D then D:add_rect_filled({ x, y }, { x + w, y + h }, c, r or 0, 0) else draw.filled_rect(x, y, w, h, c) end end
local function borda(x, y, w, h, c, r, e) if D then D:add_rect({ x, y }, { x + w, y + h }, c, r or 0, 0, e or 1) else draw.outline_rect(x, y, w, h, c) end end
local function linha(x1, y1, x2, y2, c, e) if D then D:add_line({ x1, y1 }, { x2, y2 }, c, e or 1) else draw.line(x1, y1, x2, y2, c) end end
local function fonte(tam, forte, f, s)
    local t = coop_fontes and coop_fontes[forte and 1 or 2]
    if coop_fonte then t = coop_fonte(t, s) end -- v119: chines
    if t then imgui.push_font(t, tam) end
    local ok, a, b = pcall(f)
    if t then imgui.pop_font() end
    if ok then return a, b end
end
local medidas, n_medidas = {}, 0
local function medir(s, tam, forte)
    local k = (forte and "f" or "m") .. math.floor(tam * 10) .. s
    local v = medidas[k]
    if not v then
        if n_medidas > 400 then medidas, n_medidas = {}, 0 end
        local w, h = fonte(tam, forte, function() local t = imgui.calc_text_size(s); return t.x, t.y end, s)
        v = { w or #s * tam * 0.5, h or tam }
        medidas[k] = v; n_medidas = n_medidas + 1
    end
    return v[1], v[2]
end
-- escreve encolhendo ate caber; lado: nil = esquerda, 1 = direita, 0.5 = centro
local function texto(s, x, y, c, tam, larg, forte, lado)
    local w, h = medir(s, tam, forte)
    if larg and w > larg then local t2 = tam * math.max(0.62, larg / w); y = y + (tam - t2) * 0.6; tam = t2; w, h = medir(s, tam, forte) end
    if lado then x = x - w * lado end
    fonte(tam, forte, function()
        x, y = math.floor(x + 0.5), math.floor(y + 0.5)
        if D then D:add_text({ x, y }, c, s) else draw.text(s, x, y, c) end
    end, s)
    return w
end
local function dentro(px, py, x, y, w, h) return px and px >= x and py >= y and px < x + w and py < y + h end

local alvo, aparece, t_ant, repete = nil, 0, os.clock(), 0
local tenho, tenho_em = {}, -1
local function na_lista(para, id) for _, r in ipairs(coop_largar_lista and coop_largar_lista() or {}) do if r.para == para and r.id == id then return r.q end end return 0 end
local function reservado(id) local n = 0; for _, r in ipairs(coop_largar_lista()) do if r.id == id then n = n + r.q end end return n end

local function tem_na_lista(para) for _, r in ipairs(coop_largar_lista()) do if r.para == para or para == nil and r.para ~= 0 then return true end end return false end -- nil: algum amigo

local MOLDURA, FUNDO, GRADE, CLARO, MEDIO, FRACO, VERDE
local function cores(a)
    MOLDURA, FUNDO, GRADE = cor(118, 124, 120, 0.55 * a), cor(33, 37, 35, 0.86 * a), cor(150, 158, 152, 0.10 * a)
    CLARO, MEDIO, FRACO, VERDE = cor(226, 222, 210, a), cor(178, 178, 168, a), cor(132, 134, 126, a), cor(104, 214, 120, a)
end

local function painel(W, H, px, py)
    S = H / 1080
    local w = 352 * S
    local x = math.min(W / 2 + 516 * S, W - w - 14 * S)
    local y = 150 * S
    local ops = coop_largar_para()
    local pad = 14 * S
    if #ops == 0 then -- sem ninguem: so uma faixa fina
        local h = 34 * S
        ret(x, y, w, h, cor(33, 37, 35, 0.62 * ALFA), 4 * S)
        borda(x, y, w, h, cor(118, 124, 120, 0.35 * ALFA), 4 * S, 1)
        texto(TR("Dar ao amigo: ninguém na fase com você", "Give to a friend: nobody in the level with you"), x + pad, y + 9 * S, FRACO, 14 * S, w - 2 * pad)
        return x, y, w, h
    end
    local tem = alvo == 0 -- v117: 0 = largar no chao
    for _, o in ipairs(ops) do if o[1] == alvo then tem = true end end
    if not tem then alvo = ops[1][1] end
    if os.clock() - tenho_em > 0.5 or os.clock() < tenho_em then tenho_em, tenho = os.clock(), coop_largar_tenho() end
    local hv = coop_vida_linha and coop_vida_ligada() and 19 * S or 0 -- v117: a linha de vida embaixo da caixa de cada amigo
    local lh, topo = 33 * S, 40 * S + 27 * S + hv + 6 * S + 29 * S + 9 * S
    local n = math.max(1, #tenho)
    if topo + n * lh + 40 * S > 600 * S then lh = (600 * S - topo - 40 * S) / n end
    local h = topo + n * lh + 40 * S
    -- moldura e fundo, como a bandeja
    ret(x - 3 * S, y - 3 * S, w + 6 * S, h + 6 * S, cor(12, 14, 13, 0.55 * ALFA), 7 * S)
    ret(x, y, w, h, FUNDO, 5 * S)
    borda(x, y, w, h, MOLDURA, 5 * S, 1.6 * S)
    texto(alvo == 0 and TR("Largar no chão", "Drop on the floor") or #ops > 1 and TR("Dar a um amigo", "Give to a friend") or TR("Dar para ", "Give to ") .. ops[1][2], x + pad, y + 12 * S, CLARO, 17 * S, w - 2 * pad, true)
    do
        local bw = (w - 2 * pad - (#ops - 1) * 6 * S) / #ops
        for i, o in ipairs(ops) do
            local bx, by, bh = x + pad + (i - 1) * (bw + 6 * S), y + 40 * S, 27 * S
            local s = dentro(px, py, bx, by, bw, bh)
            ret(bx, by, bw, bh, o[1] == alvo and cor(196, 192, 176, 0.24 * ALFA) or cor(255, 255, 255, (s and 0.10 or 0.04) * ALFA), 3 * S)
            texto(o[2], bx + bw / 2, by + 5.5 * S, o[1] == alvo and CLARO or MEDIO, 14.5 * S, bw - 8 * S, false, 0.5)
            if hv > 0 then coop_vida_linha(D or false, o[1], bx + 4 * S, by + bh + 2 * S, bw - 8 * S, 16 * S, 255 * ALFA, 0.85 * S) end
            if o[1] ~= alvo and tem_na_lista(o[1]) then ret(bx + bw - 9 * S, by + 4 * S, 5 * S, 5 * S, VERDE, 2.5 * S) end
            if s and clicou then alvo = o[1] end
        end
        -- v117: o botao de largar, com uma seta caindo no chao
        local bx, by, bl, bh = x + pad, y + 40 * S + 27 * S + hv + 6 * S, w - 2 * pad, 29 * S
        local s = dentro(px, py, bx, by, bl, bh)
        ret(bx, by, bl, bh, alvo == 0 and cor(196, 192, 176, 0.24 * ALFA) or cor(255, 255, 255, (s and 0.12 or 0.05) * ALFA), 3 * S)
        borda(bx, by, bl, bh, cor(196, 192, 176, (alvo == 0 and 0.75 or 0.30) * ALFA), 3 * S, 1)
        local c, nome = alvo == 0 and CLARO or MEDIO, TR("Largar no chão", "Drop on the floor")
        local tw = math.min(medir(nome, 14.5 * S), bl - 44 * S)
        local ix, iy = bx + (bl - tw - 22 * S) / 2 + 6 * S, by + bh / 2
        linha(ix, iy - 7 * S, ix, iy + 2.5 * S, c, 1.8 * S)
        linha(ix - 4 * S, iy - 1.5 * S, ix, iy + 2.5 * S, c, 1.8 * S); linha(ix + 4 * S, iy - 1.5 * S, ix, iy + 2.5 * S, c, 1.8 * S)
        linha(ix - 6 * S, iy + 7 * S, ix + 6 * S, iy + 7 * S, c, 1.8 * S)
        texto(nome, ix + 16 * S, by + 6.5 * S, c, 14.5 * S, bl - 44 * S)
        if alvo ~= 0 and tem_na_lista(0) then ret(bx + bl - 9 * S, by + 4 * S, 5 * S, 5 * S, VERDE, 2.5 * S) end
        if s and clicou then alvo = 0 end
    end
    local ly = y + topo
    if #tenho == 0 then texto(TR("Nada para dar agora", "Nothing to give right now"), x + pad, ly + lh / 2 - 9 * S, FRACO, 14.5 * S, w - 2 * pad) end
    local total = 0
    for _, t in ipairs(tenho) do
        local id, q, max, nome = t[1], t[2], t[3], t[4]
        local lista = na_lista(alvo, id)
        local cabe = math.max(0, math.min(q - (reservado(id) - lista), max * 4))
        if lista > cabe then lista = coop_largar_reservar(alvo, id, cabe) end -- gastou enquanto isso
        local s = dentro(px, py, x, ly, w, lh)
        linha(x + 1, ly, x + w - 1, ly, GRADE, 1)
        if s then ret(x + 2 * S, ly + 1, w - 4 * S, lh - 1, cor(255, 255, 255, 0.06 * ALFA)) end
        local passo = max > 1 and math.min(max, 10) or 1
        local ty, bt, novo = ly + lh / 2 - 9.5 * S, math.min(24 * S, lh - 5 * S), nil
        if lista > 0 then
            ret(x + 2 * S, ly + 1, 3 * S, lh - 1, VERDE)
            local by, b1, b2 = ly + (lh - bt) / 2, x + w - pad - bt, x + w - pad - bt * 2 - 44 * S
            for i, bx in ipairs({ b2, b1 }) do
                local sb = dentro(px, py, bx - 3 * S, ly, bt + 6 * S, lh)
                ret(bx, by, bt, bt, cor(255, 255, 255, (sb and 0.20 or 0.08) * ALFA), 3 * S)
                local cx, cy = bx + bt / 2, by + bt / 2
                linha(cx - 5 * S, cy, cx + 5 * S, cy, CLARO, 1.8 * S)
                if i == 2 then linha(cx, cy - 5 * S, cx, cy + 5 * S, CLARO, 1.8 * S) end
                if sb and clicou then novo = i == 1 and lista - passo or lista + passo end
            end
            texto(tostring(lista), (b1 + b2 + bt) / 2, ty, VERDE, 16 * S, 42 * S, true, 0.5)
            texto(nome, x + pad, ty + 1 * S, CLARO, 15 * S, b2 - x - pad - 10 * S)
        else
            texto(tostring(q), x + w - pad, ty, MEDIO, 15.5 * S, nil, false, 1)
            texto(nome, x + pad, ty + 1 * S, s and CLARO or MEDIO, 15 * S, w - 2 * pad - 60 * S)
        end
        if s and clicou and not novo then novo = lista + passo end
        if novo then lista = coop_largar_reservar(alvo, id, math.max(0, math.min(cabe, novo))) end
        total = total + lista
        ly = ly + lh
    end
    linha(x + 1, ly, x + w - 1, ly, GRADE, 1)
    local rod = tem_na_lista(0) and (alvo == 0 or not tem_na_lista()) and TR("Cai no chão, aos seus pés, quando a maleta fechar", "Drops at your feet when you close the case")
        or tem_na_lista() and TR("Cai aos pés dele quando a maleta fechar", "Drops at their feet when you close the case")
        or coop_largar_andando() and TR("Entregando...", "Delivering...") or alvo == 0 and TR("Clique no item para largar", "Click an item to drop it") or TR("Clique no item para dar", "Click an item to give it")
    texto(rod, x + pad, ly + 11 * S, #coop_largar_lista() > 0 and VERDE or FRACO, 13.5 * S, w - 2 * pad)
    return x, y, w, h
end

local ultimo_erro
re.on_frame(function()
    local t = os.clock()
    local dt = math.min(0.1, math.max(0, t - t_ant)); t_ant = t
    if alvo == 0 and not coop_mala_aberta() then alvo = nil end -- v117: ao abrir de novo, comeca em dar ao amigo
    local quer = op.ligado and not coop_menu_aberto and coop_largar_para and situacao() or nil
    if not quer then por_cima, em_cima, aparece, baixo = false, false, 0, true; return end -- (baixo: o botao ja apertado ao abrir nao conta como clique)
    aparece = aparece + (quer - aparece) * math.min(1, dt * 12)
    ALFA = aparece
    D = nil
    pcall(function() D = imgui.get_foreground_draw_list() end)
    local tela = imgui.get_display_size()
    local px, py = ler_mouse(tela.x, tela.y)
    if quer < 1 or aparece < 0.6 then px, clicou = nil, false end -- outra janela do jogo por cima: so aparece apagado
    cores(ALFA)
    local ok, x, y, w, h = pcall(painel, tela.x, tela.y, px, py)
    if not ok then
        if x ~= ultimo_erro then ultimo_erro = x; L("erro: " .. tostring(x)) end
        por_cima, em_cima = false, false
        return
    end
    por_cima = true
    local antes = em_cima
    em_cima = dentro(px, py, x - 4 * S, y - 4 * S, w + 8 * S, h + 8 * S) == true
    if em_cima and not antes then L(string.format("ponteiro no painel: windows %s,%s jogo %s,%s tela %d,%d", tostring(m1.x), tostring(m1.y), tostring(m2.x), tostring(m2.y), tela.x, tela.y)) end
    -- o ponteiro do jogo fica por baixo do painel: desenha um igual por cima
    if em_cima and D and t - math.max(m1.em, m2.em) < 4 then
        local k = math.max(1, S)
        local function seta(o, e, c) D:add_triangle_filled({ px - o, py - o * 2 }, { px - o, py + 17 * k + e }, { px + 12 * k + e, py + 12 * k + e * 0.6 }, c) end
        seta(1.4 * k, 2 * k, cor(20, 20, 20, 0.9)); seta(0, 0, cor(235, 235, 228, 1))
    end
end)
L("script carregado")

function coop_mala_menu(U)
    local m, v = U.chave("mala_on", TR("Painel na maleta", "Panel in the case"),
        TR("Aparece sozinho à direita quando você abre a maleta.", "Shows up on the right by itself when you open the case."), op.ligado)
    if m then op.ligado = v; pcall(json.dump_file, "coop/mala.json", op) end
end
function coop_mala_estado() return { hub = hub, por_cima = por_cima, em_cima = em_cima, op = op, alvo = alvo, m1 = m1, m2 = m2 } end
