-- Menu do co-op dentro do jogo (F10 abre e fecha).
-- v81: menu novo, desenhado inteiro por este script (maior, com cartoes, chaves e abas), com ponteiro proprio:
-- o mouse aparece so com o F10, sem precisar abrir a janela do REFramework (Insert). Enquanto o menu esta aberto
-- os comandos do jogo ficam parados (o clique nao atira e o Leon nao anda).
-- v81: o nome vem da Steam (via.Steam do proprio jogo); da para usar outro nome desligando a chave.
-- O menu so escreve o pedido em coop/conexao.json; quem conecta e o RE4Coop.exe, que precisa estar aberto.
-- As opcoes ficam em coop/menu.json (as antigas continuam valendo). Os textos dos outros idiomas: coop_idiomas.lua.

---------------------------------------------------------------- opcoes
local ip_digitado, nome_manual, copiado_ip, copiado_ate, itens_msg, colar_msg = "", "", nil, 0, nil, nil
local CORES_MENU = {
    { "lilas", 160, 118, 255 }, { "vermelho", 228, 70, 74 }, { "azul", 74, 150, 255 }, { "verde", 62, 196, 128 }, { "dourado", 226, 176, 78 },
}
local op = { cor = "lilas", tam = 100, opac = 94, mouse = 100, steam = true }
coop_idioma = nil
coop_apelidos = coop_apelidos or {} -- nome que a pessoa usa -> apelido que so voce ve
coop_placa_op = { mostrar = true, tam = 100, pers = true, dist = 60 }
coop_hud_linha, coop_sons_parceiro = true, true
pcall(function()
    local c = json.load_file("coop/menu.json")
    if not c then return end
    if c.ip then ip_digitado, op.ultimo_ip = c.ip, c.ip ~= "" and c.ip or nil end
    if type(c.ultimo_ip) == "string" then op.ultimo_ip = c.ultimo_ip end
    if type(c.nome) == "string" then nome_manual = c.nome end
    if type(c.apelidos) == "table" then for n, v in pairs(c.apelidos) do if type(n) == "string" and type(v) == "string" then coop_apelidos[n] = v end end end
    if c.colisao ~= nil then coop_colisao = c.colisao end
    if c.roupa_minha2 ~= nil then coop_roupa_minha = c.roupa_minha2 end -- v57: chave nova, o padrao mudou
    coop_idioma = (COOP_IDIOMA_VALE and COOP_IDIOMA_VALE[c.idioma]) and c.idioma or ((c.idioma == "en") and "en" or "pt")
    if c.previsao ~= nil then coop_previsao = c.previsao end -- v74: prever o movimento dos outros
    -- v81
    if c.nome_steam ~= nil then op.steam = c.nome_steam == true end
    if type(c.menu_cor) == "string" then op.cor = c.menu_cor end
    op.tam = math.max(70, math.min(150, tonumber(c.menu_tam) or op.tam))
    op.opac = math.max(50, math.min(100, tonumber(c.menu_opac) or op.opac))
    op.mouse = math.max(30, math.min(300, tonumber(c.menu_mouse) or op.mouse))
    if c.hud_linha ~= nil then coop_hud_linha = c.hud_linha == true end
    if c.sons_parceiro ~= nil then coop_sons_parceiro = c.sons_parceiro == true end
    if type(c.placa) == "table" then
        if c.placa.mostrar ~= nil then coop_placa_op.mostrar = c.placa.mostrar == true end
        if c.placa.pers ~= nil then coop_placa_op.pers = c.placa.pers == true end
        if c.placa.vida ~= nil then coop_placa_op.vida = c.placa.vida == true end -- v117
        coop_placa_op.tam = math.max(60, math.min(180, tonumber(c.placa.tam) or 100))
        coop_placa_op.dist = math.max(10, math.min(150, tonumber(c.placa.dist) or 60))
    end
end)
if coop_idioma == nil then coop_idioma = "en" end
coop_colisao = coop_colisao or false
coop_hud_limpo = true -- v121: o botao "Mostrar textos de teste" saiu; os registros em arquivo continuam
if coop_roupa_minha == nil then coop_roupa_minha = false end

-- corta em n letras sem partir um acento no meio (cada letra acentuada ocupa 2 bytes)
function coop_cortar(s, n)
    local i, k = 1, 0
    while i <= #s and k < n do
        local b = s:byte(i)
        i = i + ((b >= 240 and 4) or (b >= 224 and 3) or (b >= 192 and 2) or 1)
        k = k + 1
    end
    return s:sub(1, i - 1)
end

-- acha um IP valido dentro de um texto (ignora espacos e o resto)
local function so_ip(t)
    local a, b, c, d = t:match("(%d+)%.(%d+)%.(%d+)%.(%d+)")
    if not a or #a > 3 or #b > 3 or #c > 3 or #d > 3 then return nil end
    for _, n in ipairs({ a, b, c, d }) do if tonumber(n) > 255 then return nil end end
    return a .. "." .. b .. "." .. c .. "." .. d
end

-- nome da Steam, lido do proprio jogo
local nome_steam = nil
local function ler_nome_steam()
    if nome_steam then return end
    pcall(function()
        local n = sdk.find_type_definition("via.Steam"):get_method("get_PersonaName"):call(nil)
        if type(n) == "string" and #n > 0 then nome_steam = coop_cortar(n, 16) end
    end)
end
local function aplicar_nome()
    if op.steam and nome_steam then coop_meu_nome = nome_steam else coop_meu_nome = nome_manual end
end
ler_nome_steam()
aplicar_nome()

local function salvar_menu()
    pcall(json.dump_file, "coop/menu.json", { ip = ip_digitado, nome = nome_manual, apelidos = next(coop_apelidos) and coop_apelidos or nil,
        colisao = coop_colisao, roupa_minha2 = coop_roupa_minha, idioma = coop_idioma, previsao = coop_previsao,
        ultimo_ip = op.ultimo_ip, nome_steam = op.steam, menu_cor = op.cor, menu_tam = op.tam, menu_opac = op.opac, menu_mouse = op.mouse,
        hud_linha = coop_hud_linha, sons_parceiro = coop_sons_parceiro, placa = coop_placa_op })
end

-- v71: texto no idioma escolhido (os outros scripts tem a mesma funcao, local)
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local function pedir(t) json.dump_file("coop/conexao.json", t) end

---------------------------------------------------------------- desenho
local function rgba(r, g, b, a)
    a = math.floor((a or 1) * 255 + 0.5); if a > 255 then a = 255 elseif a < 0 then a = 0 end
    return (a << 24) | (math.floor(b) << 16) | (math.floor(g) << 8) | math.floor(r)
end
local BRANCO, TEXTO, FRACO, APAGADO = rgba(255, 255, 255), rgba(228, 228, 236), rgba(166, 166, 182), rgba(130, 130, 148)
local VERDE, AMARELO, VERMELHO = rgba(96, 214, 128), rgba(240, 196, 92), rgba(238, 94, 94)
local A = { 160, 118, 255 } -- cor do menu
local function ac(a, m) m = m or 1; return rgba(math.min(255, A[1] * m), math.min(255, A[2] * m), math.min(255, A[3] * m), a) end

local F_FORTE, F_MEDIA = nil, nil
pcall(function() F_FORTE = imgui.load_font("coop_placa_b.ttf", 18); F_MEDIA = imgui.load_font("coop_placa_sb.ttf", 16) end)
coop_fontes = { F_FORTE, F_MEDIA } -- v116: o painel da maleta (coop_mala.lua) usa as mesmas
local D, S = nil, 1 -- lista de desenho e escala deste quadro

local function ret(x, y, w, h, cor, r)
    if w <= 0 or h <= 0 then return end
    if D then D:add_rect_filled({ x, y }, { x + w, y + h }, cor, r or 0, 0) else draw.filled_rect(x, y, w, h, cor) end
end
local function borda(x, y, w, h, cor, r, esp)
    if D then D:add_rect({ x, y }, { x + w, y + h }, cor, r or 0, 0, esp or 1) else draw.outline_rect(x, y, w, h, cor) end
end
local function degrade(x, y, w, h, c1, c2, vertical)
    if D then
        if vertical then D:add_rect_filled_multi_color({ x, y }, { x + w, y + h }, c1, c1, c2, c2)
        else D:add_rect_filled_multi_color({ x, y }, { x + w, y + h }, c1, c2, c2, c1) end
    else draw.filled_rect(x, y, w, h, c1) end
end
local function bola(x, y, r, cor) if D then D:add_circle_filled({ x, y }, r, cor, 0) else draw.filled_circle(x, y, r, cor, 24) end end
local function aro(x, y, r, cor, esp) if D then D:add_circle({ x, y }, r, cor, 0, esp or 1) else draw.outline_circle(x, y, r, cor, 24) end end
local function linha(x1, y1, x2, y2, cor, esp) if D then D:add_line({ x1, y1 }, { x2, y2 }, cor, esp or 1) else draw.line(x1, y1, x2, y2, cor) end end
local function tri(x1, y1, x2, y2, x3, y3, cor) if D then D:add_triangle_filled({ x1, y1 }, { x2, y2 }, { x3, y3 }, cor) else draw.filled_quad(x1, y1, x2, y2, x3, y3, x3, y3, cor) end end

-- texto: forte (negrito) ou medio, no tamanho pedido (ja com a escala do menu)
local function com_fonte(forte, tam, fn, s)
    local f = forte and F_FORTE or F_MEDIA
    if coop_fonte then f = coop_fonte(f, s) end -- v119: chines
    if f then imgui.push_font(f, tam) end
    local ok, a, b = pcall(fn)
    if f then imgui.pop_font() end
    if ok then return a, b end
end
local medidas = {}
local function medir(s, tam, forte)
    local k = (forte and "f" or "m") .. math.floor(tam * 10) .. s
    local v = medidas[k]
    if not v then
        local w, h = com_fonte(forte, tam, function() local t = imgui.calc_text_size(s); return t.x, t.y end, s)
        v = { w or #s * tam * 0.5, h or tam }
        medidas[k] = v
    end
    return v[1], v[2]
end
local function escrever(s, x, y, cor, tam, forte)
    com_fonte(forte, tam, function()
        x, y = math.floor(x + 0.5), math.floor(y + 0.5)
        if D then D:add_text({ x, y }, cor, s) else draw.text(s, x, y, cor) end
    end, s)
end
-- escreve encolhendo o texto se ele nao couber na largura (idiomas com palavras mais longas)
local function caber(s, x, y, cor, tam, larg, forte)
    local w = medir(s, tam, forte)
    if w > larg then
        local t2 = tam * math.max(0.6, larg / w)
        y, tam = y + (tam - t2) * 0.6, t2
    end
    escrever(s, x, y, cor, tam, forte)
end
-- quebra o texto em linhas que cabem na largura
local quebras = {}
local function quebrar(s, larg, tam, forte)
    local k = math.floor(larg) .. "|" .. math.floor(tam * 10) .. "|" .. s
    if quebras[k] then return quebras[k] end
    if coop_quebrar and coop_tem_cjk(s) then -- v119: chines nao tem espacos
        quebras[k] = coop_quebrar(s, larg, function(t) return (medir(t, tam, forte)) end)
        return quebras[k]
    end
    local l, atual = {}, ""
    for p in s:gmatch("%S+") do
        local t = atual == "" and p or (atual .. " " .. p)
        if atual ~= "" and medir(t, tam, forte) > larg then l[#l + 1] = atual; atual = p else atual = t end
    end
    if atual ~= "" then l[#l + 1] = atual end
    quebras[k] = l
    return l
end

---------------------------------------------------------------- mouse e teclado
local aberto, soltar_ate = false, 0
coop_menu_aberto = false
local P = { x = nil, y = nil, down = false, clicou = false, soltou = false, roda = 0 }
local tm = sdk.find_type_definition("via.hid.Mouse")
local m_dev, m_cur = tm and tm:get_method("get_Device"), tm and tm:get_method("get_ScreenCursorPosition")
local cur_antes, cru_vivo = nil, false
local function ponto(p) return p:get_field("x") or 0, p:get_field("y") or 0 end

local function ler_mouse(LW, LH)
    if not P.x then P.x, P.y = LW / 2, LH / 2 end
    local baixo = reframework:is_key_down(0x01)
    P.roda = 0
    local dx, dy = 0, 0
    pcall(function()
        local d = m_dev:call(nil)
        if not d then return end
        dx, dy = ponto(d:call("get_RawMovePosition"))
        if dx == 0 and dy == 0 then dx, dy = ponto(d:call("get_DeltaPosition")) end
        if dx ~= 0 or dy ~= 0 then cru_vivo = true end
        P.roda = d:call("get_WheelDelta") or 0
        if (math.floor(tonumber(d:call("get_Button")) or 0) & 1) == 1 then baixo = true end
    end)
    if reframework:is_drawing_ui() then
        -- Insert aberto: o cursor do Windows esta solto, usa ele
        local m = imgui.get_mouse()
        if m.x > -10000 and m.y > -10000 then P.x, P.y = m.x, m.y end
        cur_antes = nil
    elseif dx ~= 0 or dy ~= 0 then
        local v = op.mouse / 100
        P.x, P.y = P.x + dx * v, P.y + dy * v
    elseif not cru_vivo then
        -- sem movimento cru deste mouse: usa quanto o cursor do Windows andou
        pcall(function()
            local cx, cy = ponto(m_cur:call(nil))
            if cur_antes then
                local ax, ay = cx - cur_antes[1], cy - cur_antes[2]
                if math.abs(ax) < 250 and math.abs(ay) < 250 then P.x, P.y = P.x + ax, P.y + ay end
            end
            cur_antes = { cx, cy }
        end)
    end
    P.x, P.y = math.max(0, math.min(LW - 2, P.x)), math.max(0, math.min(LH - 2, P.y))
    P.clicou, P.soltou = baixo and not P.down, P.down and not baixo
    P.down = baixo
end

-- comandos do jogo parados com o menu aberto (e ate soltar o botao depois de fechar, para o clique no X nao atirar)
local function bloqueando() return aberto or os.clock() < soltar_ate or os.clock() < (coop_chat_ate or 0) end -- v119: o chat tambem
pcall(function()
    local t = sdk.find_type_definition("share.hid.KeyAssign")
    for _, m in ipairs(t:get_methods()) do
        if m:get_name() == "update" and m:get_num_params() == 2 then
            sdk.hook(m, function(args)
                if not bloqueando() then return end
                pcall(function() sdk.to_managed_object(args[4]):call("reset") end)
                return sdk.PreHookResult.SKIP_ORIGINAL
            end, function(r) return r end)
        end
    end
end)

local teclas_antes = {}
local function apertou(v)
    local d = reframework:is_key_down(v)
    local r = d and not teclas_antes[v]
    teclas_antes[v] = d
    return r
end

---------------------------------------------------------------- pecas do menu
local U = {}          -- o que os outros scripts usam para desenhar a parte deles (coop_troca, coop_som, coop_inimigos)
coop_ui = U
U.VERDE, U.AMARELO, U.VERMELHO, U.FRACO, U.TEXTO = VERDE, AMARELO, VERMELHO, FRACO, TEXTO
local anim, alturas, dt = {}, {}, 0
local L = { x = 0, y = 0, w = 0 }       -- onde a proxima peca entra
local V = { x = 0, y = 0, w = 0, h = 0 } -- area visivel (rolagem)
local ativo = nil     -- peca que esta segurando o mouse (barra) ou o teclado (caixa de texto)
local foco, foco_txt, foco_max, foco_tipo = nil, "", 16, nil

local function suave(id, alvo, vel)
    local a = anim[id]
    if a == nil then a = alvo end
    a = a + (alvo - a) * math.min(1, dt * (vel or 14))
    if math.abs(alvo - a) < 0.004 then a = alvo end
    anim[id] = a
    return a
end
local livre = false -- fora da area de rolagem (barra lateral, cabecalho)
local pop, atras = nil, false -- v112: janelinha por cima do menu (U.popup); atras = desenhando o que esta por baixo dela
function U.popup(titulo, fn) pop = titulo and { t = titulo, fn = fn, novo = true, rol = 0 } or nil end
local function em_cima(x, y, w, h)
    if atras then return false end
    if P.x < x or P.y < y or P.x > x + w or P.y > y + h then return false end
    if livre then return true end
    return P.x >= V.x and P.x <= V.x + V.w and P.y >= V.y and P.y <= V.y + V.h
end
local function visivel(y, h) return y + h >= V.y - 4 and y <= V.y + V.h + 4 end

local maius_feito = {}
local function maiusculo(t)
    if not maius_feito[t] then
        -- acentos e cirilico: upper() so conhece A-Z
        maius_feito[t] = (t:upper():gsub("[\xC2-\xF4][\x80-\xBF]*", function(c)
            local n = utf8.codepoint(c)
            if (n >= 0xE0 and n <= 0xFE and n ~= 0xF7) or (n >= 0x430 and n <= 0x44F) then return utf8.char(n - 32) end
            if n == 0x451 then return "Ё" elseif n == 0x153 then return "Œ" end
        end))
    end
    return maius_feito[t]
end
local function cartao(id, titulo, corpo)
    local x, y, w = L.x, L.y, L.w
    local h = alturas[id] or 60 * S
    local pad = 16 * S
    ret(x, y, w, h, rgba(255, 255, 255, 0.035), 10 * S)
    borda(x, y, w, h, rgba(255, 255, 255, 0.06), 10 * S, 1)
    L.x, L.w, L.y = x + pad, w - pad * 2, y + 13 * S
    if titulo then
        ret(L.x, L.y + 3 * S, 3 * S, 11 * S, ac(1), 1.5 * S)
        escrever(maiusculo(titulo), L.x + 10 * S, L.y, rgba(196, 196, 210), 13 * S, true)
        L.y = L.y + 25 * S
    end
    pcall(corpo)
    alturas[id] = L.y - y + 7 * S
    L.x, L.w, L.y = x, w, y + alturas[id] + 11 * S
end
U.cartao = cartao

local function info(s, cor)
    for _, l in ipairs(quebrar(s, L.w, 14 * S)) do
        if visivel(L.y, 18 * S) then escrever(l, L.x, L.y, cor or FRACO, 14 * S) end
        L.y = L.y + 18 * S
    end
    L.y = L.y + 6 * S
end
U.info = info

local function chave(id, rotulo, desc, v)
    v = v and true or false
    local tw = 40 * S
    local ld = desc and quebrar(desc, L.w - tw - 18 * S, 13 * S) or {}
    local h = 23 * S + #ld * 16 * S + 7 * S
    local x, y, w = L.x, L.y, L.w
    L.y = y + h + 3 * S
    if not visivel(y, h) then return false, v end
    local sobre = em_cima(x - 8 * S, y, w + 16 * S, h)
    local b = suave("h" .. id, sobre and 1 or 0)
    if b > 0 then ret(x - 8 * S, y - 1 * S, w + 16 * S, h, rgba(255, 255, 255, 0.045 * b), 7 * S) end
    local mudou = sobre and P.clicou
    if mudou then v = not v end
    caber(rotulo, x, y + 2 * S, TEXTO, 15.5 * S, w - tw - 12 * S)
    for i, l in ipairs(ld) do escrever(l, x, y + 22 * S + (i - 1) * 16 * S, APAGADO, 13 * S) end
    local k = suave("k" .. id, v and 1 or 0)
    local bx, by, bh = x + w - tw, y + 3 * S, 21 * S
    ret(bx, by, tw, bh, rgba(70, 70, 84, 0.9), bh / 2)
    if k > 0 then ret(bx, by, tw, bh, ac(k), bh / 2) end
    bola(bx + bh / 2 + (tw - bh) * k, by + bh / 2, bh / 2 - 3 * S, BRANCO)
    return mudou, v
end
U.chave = chave

-- botao numa posicao fixa; estilo: "cheio" (cor do menu), "marcado", "perigo" ou nil
local function botao_em(id, rotulo, x, y, w, h, estilo, tam)
    local sobre = em_cima(x, y, w, h)
    local b = suave("b" .. id, sobre and 1 or 0)
    if estilo == "cheio" or estilo == "marcado" then
        ret(x, y, w, h, ac(0.82 + 0.18 * b), 8 * S)
    elseif estilo == "perigo" then
        ret(x, y, w, h, rgba(228, 70, 74, 0.16 + 0.22 * b), 8 * S)
        borda(x, y, w, h, rgba(238, 94, 94, 0.45), 8 * S, 1)
    else
        ret(x, y, w, h, rgba(255, 255, 255, 0.06 + 0.07 * b), 8 * S)
        borda(x, y, w, h, rgba(255, 255, 255, 0.07), 8 * S, 1)
    end
    tam = (tam or 15) * S
    local tw, th = medir(rotulo, tam)
    if tw > w - 10 * S then tam = tam * (w - 10 * S) / tw; tw, th = medir(rotulo, tam) end
    escrever(rotulo, x + (w - tw) / 2, y + (h - th) / 2, (estilo == "cheio" or estilo == "marcado") and BRANCO or TEXTO, tam)
    return sobre and P.clicou
end
-- fileira de botoes da mesma largura: { { id, rotulo, estilo }, ... }; devolve o id clicado
local function botoes(lista, por_linha, alt)
    por_linha = por_linha or #lista
    local gap, h, clicado = 8 * S, (alt or 34) * S, nil
    local w = (L.w - gap * (por_linha - 1)) / por_linha
    for i, b in ipairs(lista) do
        local c, l = (i - 1) % por_linha, math.floor((i - 1) / por_linha)
        local y = L.y + l * (h + gap)
        if visivel(y, h) and botao_em(b[1], b[2], L.x + c * (w + gap), y, w, h, b[3]) then clicado = b[1] end
    end
    L.y = L.y + math.ceil(#lista / por_linha) * (h + gap) + 4 * S
    return clicado
end
U.botoes = botoes

-- escolha entre opcoes: { { valor, rotulo }, ... }
local function escolha(id, rotulo, opcoes, v)
    if rotulo then escrever(rotulo, L.x, L.y, TEXTO, 15.5 * S); L.y = L.y + 24 * S end
    local n, h = #opcoes, 30 * S
    local w = L.w / n
    if not visivel(L.y, h) then L.y = L.y + h + 10 * S; return false, v end
    ret(L.x, L.y, L.w, h, rgba(0, 0, 0, 0.28), 8 * S)
    local mudou = false
    for i, o in ipairs(opcoes) do
        local x = L.x + (i - 1) * w
        local sobre = em_cima(x, L.y, w, h)
        if o[1] == v then ret(x + 2 * S, L.y + 2 * S, w - 4 * S, h - 4 * S, ac(0.9), 6 * S)
        elseif sobre then ret(x + 2 * S, L.y + 2 * S, w - 4 * S, h - 4 * S, rgba(255, 255, 255, 0.07), 6 * S) end
        local tw, th = medir(o[2], 14 * S)
        escrever(o[2], x + (w - tw) / 2, L.y + (h - th) / 2, o[1] == v and BRANCO or FRACO, 14 * S)
        if sobre and P.clicou and o[1] ~= v then v, mudou = o[1], true end
    end
    L.y = L.y + h + 10 * S
    return mudou, v
end
U.escolha = escolha

local function barra(id, rotulo, v, min, max, passo, sufixo)
    local x, y, w = L.x, L.y, L.w
    local h = 42 * S
    L.y = y + h + 4 * S
    if not visivel(y, h) and ativo ~= id then return false, v end
    local novo = v
    local bx, bw, by = x + 2 * S, w - 4 * S, y + 30 * S
    if P.clicou and em_cima(x - 4 * S, y + 19 * S, w + 8 * S, 22 * S) then ativo = id end
    if ativo == id then
        local k = math.max(0, math.min(1, (P.x - bx) / bw))
        novo = min + math.floor((max - min) * k / passo + 0.5) * passo
        if not P.down then ativo = nil end
    end
    local k = math.max(0, math.min(1, (novo - min) / (max - min)))
    escrever(rotulo, x, y, TEXTO, 15.5 * S)
    local vt = (passo < 1 and string.format("%.1f", novo) or tostring(math.floor(novo + 0.5))) .. (sufixo or "")
    local tw = medir(vt, 14.5 * S)
    escrever(vt, x + w - tw, y + 1 * S, ac(1, 1.25), 14.5 * S)
    ret(bx, by - 2 * S, bw, 4 * S, rgba(255, 255, 255, 0.12), 2 * S)
    ret(bx, by - 2 * S, bw * k, 4 * S, ac(1), 2 * S)
    local r = suave("s" .. id, (ativo == id or em_cima(x, y + 19 * S, w, 22 * S)) and 9 or 7) * S
    bola(bx + bw * k, by, r, BRANCO); bola(bx + bw * k, by, r - 3 * S, ac(1))
    return novo ~= v, novo
end
U.barra = barra

-- caixa de texto: clique para escrever, Enter ou clicar fora termina, Ctrl+V cola
local TECLAS_IP = { [0xBE] = ".", [0x6E] = ".", [0xC2] = "." }
local rep_quando = 0
local function ler_teclado()
    if not foco then return end
    local ctrl, shift = reframework:is_key_down(0x11), reframework:is_key_down(0x10)
    if ctrl then
        if apertou(0x56) then
            local ok, c = pcall(imgui.get_clipboard)
            if ok and type(c) == "string" then
                c = c:gsub("[%c]", "")
                if foco_tipo == "ip" then c = so_ip(c) or ""; if c ~= "" then foco_txt = "" end end
                foco_txt = coop_cortar(foco_txt .. c, foco_max)
            end
        end
        return
    end
    apertou(0x56)
    local novo = ""
    for v = 0x30, 0x39 do if apertou(v) and not shift then novo = novo .. string.char(v) end end
    for v = 0x60, 0x69 do if apertou(v) then novo = novo .. string.char(v - 0x30) end end
    if foco_tipo == "ip" then
        for v, s in pairs(TECLAS_IP) do if apertou(v) then novo = novo .. s end end
    else
        for v = 0x41, 0x5A do
            if v == 0x56 then
                if teclas_antes.v_letra == false and reframework:is_key_down(v) then novo = novo .. (shift and "V" or "v") end
                teclas_antes.v_letra = reframework:is_key_down(v)
            elseif apertou(v) then novo = novo .. (shift and string.char(v) or string.char(v + 32)) end
        end
        if apertou(0x20) then novo = novo .. " " end
        if apertou(0xBD) then novo = novo .. (shift and "_" or "-") end
        if apertou(0xBE) then novo = novo .. "." end
    end
    if novo ~= "" then foco_txt = coop_cortar(foco_txt .. novo, foco_max) end
    local agora = os.clock()
    if apertou(0x08) then rep_quando = agora + 0.4
    elseif reframework:is_key_down(0x08) and agora > rep_quando then rep_quando = agora + 0.05
    else return end
    -- apaga a ultima letra inteira
    local i = #foco_txt
    while i > 1 and foco_txt:byte(i) >= 128 and foco_txt:byte(i) < 192 do i = i - 1 end
    foco_txt = foco_txt:sub(1, i - 1)
end
local function campo(id, rotulo, v, max, tipo, dica)
    local x, y, w = L.x, L.y, L.w
    caber(rotulo, x, y, FRACO, 13.5 * S, w)
    local by, h = y + 19 * S, 34 * S
    L.y = by + h + 10 * S
    local sobre = em_cima(x, by, w, h)
    if sobre and P.clicou and foco ~= id then foco, foco_txt, foco_max, foco_tipo = id, v, max, tipo; teclas_antes.v_letra = true end
    local mudou = false
    if foco == id then
        if foco_txt ~= v then v, mudou = foco_txt, true end
        if (P.clicou and not sobre) or reframework:is_key_down(0x0D) then foco = nil end
    end
    ret(x, by, w, h, rgba(0, 0, 0, 0.32), 8 * S)
    borda(x, by, w, h, foco == id and ac(0.95) or rgba(255, 255, 255, sobre and 0.18 or 0.09), 8 * S, foco == id and 1.6 * S or 1)
    local t = 15.5 * S
    if v == "" and foco ~= id then escrever(dica or "", x + 12 * S, by + 8 * S, APAGADO, t)
    else escrever(v, x + 12 * S, by + 8 * S, TEXTO, t) end
    if foco == id and os.clock() % 1 < 0.55 then
        local tw = v == "" and 0 or medir(v, t)
        ret(x + 13 * S + tw, by + 9 * S, 1.5 * S, h - 18 * S, BRANCO)
    end
    return mudou, v
end
U.campo = campo

---------------------------------------------------------------- estado da conexao
local st, pj, quadro = nil, nil, 0
local st_n, st_em = nil, 0
-- v81: o exe soma 1 em status.json (campo n) duas vezes por segundo. Parado ha 4 s = RE4Coop.exe fechado
-- (antes o menu continuava dizendo "Tentando conectar" com o ultimo estado gravado).
local function exe_aberto() return st ~= nil and (st.n == nil or os.clock() - st_em < 4) end

-- quantos jogadores ha na sessao agora, comigo
local function n_ligados()
    local n = 1
    if exe_aberto() then for k = 1, 4 do if k ~= coop_eu_slot and coop_jog[k] and coop_jog[k].ligado then n = n + 1 end end end
    return n
end
local function status_txt()
    if not exe_aberto() then return TR("Falta a .dll do mod", "The mod's .dll is missing"), AMARELO end
    local modo, n = st.modo or "parado", n_ligados()
    if modo == "hospedar" then
        if n > 1 then return TR("Hospedando", "Hosting") .. "  " .. n .. "/4", VERDE end
        return TR("Hospedando, esperando", "Hosting, waiting"), AMARELO
    elseif modo == "entrar" then
        if st.motivo == "cheio" then return TR("Sala cheia", "Session full"), VERMELHO end
        if st.motivo == "versao" then return TR("Versões diferentes", "Different versions"), VERMELHO end
        if st.h == "steam_saiu" then return TR("Quem hospeda saiu", "The host left"), VERMELHO end
        if st.h == "steam_falhou" then return TR("Não conectou ainda", "Not connected yet"), VERMELHO end
        if st.d == "sem_resposta" and st.h and st.h ~= "" and st.h ~= "steam" or st.d == "seu_ip" then return TR("Sem resposta", "No answer"), VERMELHO end
        if n > 1 then return TR("Conectado", "Connected") .. "  " .. n .. "/4", VERDE end
        return TR("Conectando...", "Connecting..."), AMARELO
    end
    return TR("Desconectado", "Disconnected"), FRACO
end
local function entrar()
    local ip = (ip_digitado or ""):gsub("%s", "")
    if ip:match("^%d+%.%d+%.%d+%.%d+$") then
        pedir({ modo = "entrar", ip = ip })
        ip_digitado, op.ultimo_ip = ip, ip
        salvar_menu()
    end
end

---------------------------------------------------------------- abas
local aba, rolagem, rol_alvo = "inicio", {}, {}

local function grande(id, t1, t2, cheio)
    local x, y, w, h = L.x, L.y, L.w, 58 * S
    local sobre = em_cima(x, y, w, h)
    local b = suave("g" .. id, sobre and 1 or 0)
    if cheio then
        ret(x, y, w, h, ac(0.8 + 0.2 * b), 10 * S)
    else
        ret(x, y, w, h, rgba(255, 255, 255, 0.045 + 0.06 * b), 10 * S)
        borda(x, y, w, h, rgba(255, 255, 255, 0.07), 10 * S, 1)
        ret(x, y + 14 * S, 3 * S, h - 28 * S, ac(0.35 + 0.65 * b), 2 * S)
    end
    escrever(t1, x + 18 * S, y + 9 * S, BRANCO, 17.5 * S, true)
    caber(t2, x + 18 * S, y + 32 * S, cheio and rgba(255, 255, 255, 0.82) or FRACO, 13.5 * S, w - 60 * S)
    local cx, cy = x + w - 22 * S + 4 * S * b, y + h / 2
    local c = cheio and BRANCO or ac(1)
    linha(cx - 4 * S, cy - 6 * S, cx + 2 * S, cy, c, 2 * S); linha(cx + 2 * S, cy, cx - 4 * S, cy + 6 * S, c, 2 * S)
    L.y = y + h + 9 * S
    return sobre and P.clicou
end

local function aviso_exe()
    if exe_aberto() then return end
    cartao("sem_exe", TR("A .dll do mod não está rodando", "The mod's .dll isn't running"), function()
        info(TR("Veja se o arquivo re4_coop_4p.dll está em reframework\\plugins, na pasta do jogo. Se não estiver, o antivírus pode ter tirado. Extraia o zip de novo e reabra o jogo.",
            "Check that re4_coop_4p.dll is in reframework\\plugins, in the game folder. If it isn't, the antivirus may have removed it. Extract the zip again and restart the game."), AMARELO)
    end)
end

-- sala cheia, versoes diferentes, ou o jogo aberto ainda com os scripts de outra versao
local function aviso_versao()
    if coop_refw_velho then
        cartao("refw_velho", TR("REFramework antigo", "Old REFramework"), function()
            info(TR("O REFramework deste PC é antigo e pode fechar o jogo. Use o que vem com o mod.", "The REFramework on this PC is old and can close the game. Use the one that comes with the mod."), AMARELO)
            info(tostring(coop_refw_txt))
        end)
    end
    local minha = coop_versao
    if exe_aberto() and tonumber(st.versao) and minha and tonumber(st.versao) ~= minha then
        cartao("ver_exe", TR("Reabra o jogo", "Restart the game"), function()
            info(TR("Os scripts e a .dll são de versões diferentes. Feche o jogo e o programa RE4Coop antigo, se estiver aberto, e extraia o zip inteiro de novo.",
                "The scripts and the .dll are from different versions. Close the game and the old RE4Coop program, if it's open, and extract the whole zip again."), AMARELO)
        end)
    elseif exe_aberto() and st.motivo == "cheio" then
        cartao("ver_cheio", TR("Sala cheia", "Session full"), function() info(TR("Já tem 4 jogadores nesse jogo.", "There are already 4 players in that game."), AMARELO) end)
    elseif exe_aberto() and (st.motivo == "versao" or coop_versao_outra) then
        cartao("ver_dele", TR("Versões diferentes", "Different versions"), function()
            if coop_versao_outra then info(coop_nome_de(coop_versao_outra[1]) .. TR(" está com outra versão do mod.", " has a different version of the mod."), AMARELO)
            elseif tonumber(st.vh) then info(TR("Quem hospeda está com outra versão do mod.", "The host has a different version of the mod."), AMARELO) end
            info(TR("Todos precisam da mesma versão: ", "Everyone needs the same version: ") .. tostring(coop_versao_txt or minha))
        end)
    end
end
local function cor_k(k, a) local c = coop_cor_jogador and coop_cor_jogador(k) or A; return rgba(c[1], c[2], c[3], a or 1) end
local function ping_de(k) return exe_aberto() and pj and type(pj.j) == "table" and tonumber(pj.j[k]) or -1 end
local function cor_ping(p) return p < 0 and APAGADO or (p < 80 and VERDE or (p < 160 and AMARELO or VERMELHO)) end
local function jogando(k) local J = coop_jogador and coop_jogador(k); return J and J.r and os.clock() - J.chegou < 3 and J or nil end

-- v103: o que falta para todos jogarem juntos. Quem descobre e o RE4Coop-4P (campos d, h, m do status.json, e s de cada jogador)
local function falta_para_conectar()
    local d, h = st.d, st.h
    if d == "esperando" then
        if h == "2p" then return TR("Alguém está tentando entrar com a versão de 2 jogadores. Todos precisam desta mesma versão, a de 4.", "Someone is trying to join with the 2-player version. Everyone needs this same 4-player version.")
        elseif h == "saiu" then return TR("Todos saíram ou a conexão caiu. Esperando voltarem.", "Everyone left or the connection dropped. Waiting for them to come back.")
        elseif h == "ligando" then return TR("Tem gente na sala da Steam. Ligando os PCs...", "Someone is in the Steam room. Connecting the PCs...")
        elseif h == "steam" then return TR("A sala da Steam está aberta. Falta alguém aceitar o convite. Também dá para entrar pelo seu IP.", "The Steam room is open. Someone still has to accept the invite. Joining with your IP works too.") end
        return TR("Ninguém entrou ainda. Passe o seu IP e peça para os outros clicarem em Entrar. Só um dos 4 clica em Hospedar.", "Nobody has joined yet. Share your IP and ask the others to click Join. Only one of you clicks Host.")
    elseif d == "seu_ip" then return TR("Esse IP é o deste PC. Use o IP de quem hospeda.", "That IP is this PC's own. Use the host's IP.")
    elseif d == "sem_resposta" then
        if h == "steam" then return TR("Ligando com quem hospeda pela Steam...", "Connecting to the host through Steam...") end
        if h == "steam_saiu" then return TR("Quem hospedava saiu da sala ou fechou o jogo.", "The host left the room or closed the game.") end
        if h == "steam_falhou" then return TR("A Steam ainda não conseguiu ligar os dois PCs. O motivo está na aba Conexão.", "Steam still couldn't connect the two PCs. The Connection tab shows why.") end
        if h == "radmin" then return TR("Esse IP é do Radmin, mas o Radmin VPN está desligado neste PC. Ligue e entre na mesma rede dos outros.", "That's a Radmin IP, but Radmin VPN is off on this PC. Turn it on and join the same network as the others.")
        elseif h == "casa" then return TR("Sem resposta. Esse IP é de rede de casa e só funciona na mesma casa. Peça o que começa com 26.", "No answer. That's a home network IP and only works in the same house. Ask for the one that starts with 26.")
        elseif h == "responde" then return TR("O PC de quem hospeda está na rede, mas o jogo dele não respondeu. Ele precisa estar com o jogo aberto, nesta mesma versão do mod, e clicar em Hospedar. Se já fez isso, o Firewall do Windows dele pode estar bloqueando.", "The host's PC is on the network, but their game didn't answer. They need the game open with this same version of the mod, and to click Host. If they already did, their Windows Firewall may be blocking it.")
        elseif h == "mudo" then return TR("Nenhuma resposta desse IP. Confira o número e se vocês estão na mesma rede do Radmin.", "No answer from that IP. Check the number and that you're all on the same Radmin network.") end
        return TR("Procurando quem hospeda...", "Looking for the host...")
    end
end
-- como esta o jogo de quem ja entrou na sessao mas ainda nao aparece aqui
local function falta_de(est)
    if est == "menu" then return TR("na tela inicial ou carregando", "on the title screen or loading")
    elseif est == "fechado" then return TR("com o jogo fechado", "their game is closed")
    elseif est == "mod" then return TR("sem o mod rodando no jogo. Precisa instalar o zip de novo", "the mod isn't running in their game. They need to install the zip again")
    elseif est == "chegando" then return TR("jogando, mas os dados não chegam. O mod está tentando de outro jeito", "playing, but the data isn't arriving. The mod is trying another way")
    elseif est == "ligando" then return TR("vendo como está o jogo dele...", "checking their game...") end
end
local function aviso_conexao()
    if not exe_aberto() or not st.d or not st.modo or st.modo == "parado" then return end
    local f, l = falta_para_conectar(), {}
    for k = 1, 4 do
        local J = coop_jog[k]
        local t = k ~= coop_eu_slot and J and J.ligado and not jogando(k) and falta_de(J.est)
        if t then l[#l + 1] = "P" .. k .. " " .. coop_nome_de(k) .. ": " .. t end
    end
    local eu_fora = st.m == "menu" and st.d == "pc"
    if not f and #l == 0 and not eu_fora then return end
    cartao("con_falta", TR("O que falta para jogar juntos", "What's missing to play together"), function()
        if f then info(f, AMARELO) end
        for _, t in ipairs(l) do info(t, AMARELO) end
        if eu_fora then info(TR("Falta você entrar no jogo: carregue um save ou comece um jogo novo.", "You still need to get in the game: load a save or start a new game."), AMARELO) end
    end)
end

local function aba_inicio()
    aviso_exe()
    aviso_versao()
    aviso_conexao()
    cartao("ini_st", TR("Jogadores", "Players") .. "  " .. n_ligados() .. "/4", function()
        local x, y, w = L.x, L.y, L.w
        local r, mw = 19 * S, w / 2
        for k = 1, 4 do
            local cx, cy = x + ((k - 1) % 2) * mw, y + ((k - 1) // 2) * 54 * S
            local eu = k == coop_eu_slot
            local J, lig = jogando(k), exe_aberto() and coop_jog[k] and coop_jog[k].ligado
            local nome, sub, cor
            if eu then nome, sub, cor = coop_meu_nome ~= "" and coop_meu_nome or TR("Você", "You"), coop_troca_atual and coop_troca_atual() or "Leon", FRACO
            elseif J then
                local p = ping_de(k)
                nome, sub, cor = coop_nome_de(k), (J.pers or "Leon") .. (p >= 0 and "   " .. p .. " ms" or ""), cor_ping(p)
            elseif lig then nome, sub, cor = coop_nome_de(k), falta_de(coop_jog[k].est) or TR("conectado, fora da fase", "connected, not in the level"), AMARELO
            else nome, sub, cor = TR("Lugar livre", "Free slot"), "--", APAGADO end
            local ligado = eu or J or lig
            bola(cx + r, cy + r, r, ligado and cor_k(k, 0.9) or rgba(255, 255, 255, 0.08))
            local l = ligado and coop_cortar(nome, 1):upper() or tostring(k)
            local tw, th = medir(l, 18 * S, true)
            escrever(l, cx + r - tw / 2, cy + r - th / 2, ligado and BRANCO or APAGADO, 18 * S, true)
            caber(nome .. (eu and TR(" (você)", " (you)") or ""), cx + r * 2 + 10 * S, cy + 1 * S, ligado and BRANCO or APAGADO, 16 * S, mw - r * 2 - 20 * S, true)
            caber(sub, cx + r * 2 + 10 * S, cy + 21 * S, cor, 13 * S, mw - r * 2 - 20 * S)
        end
        L.y = y + 110 * S
    end)
    local ligado = exe_aberto() and st.modo and st.modo ~= "parado"
    if (not ligado or st.modo == "hospedar" and n_ligados() < 4) and grande("s", TR("Convidar pela Steam", "Invite through Steam"), TR("Chame até 3 amigos da sua lista, sem IP e sem Radmin.", "Pick up to 3 people from your friends list. No IP, no Radmin."), not ligado) then aba = "conexao" end
    if grande("h", TR("Hospedar", "Host"), TR("Até 3 pessoas entram com o seu IP.", "Up to 3 people join with your IP.")) then pedir({ modo = "hospedar" }) end
    if grande("e", TR("Entrar com IP", "Join with IP"), TR("Use o IP de quem está hospedando.", "Use the host's IP.")) then aba = "conexao" end
    if coop_puxar and n_ligados() > 1 then
        if grande("p", TR("Puxar todos (F5)", "Pull everyone (F5)"), TR("Traz os outros para perto de você, mesmo de outra área.", "Brings the others next to you, even from another area.")) then coop_puxar() end
    end
    if ligado then
        if grande("d", TR("Desconectar", "Disconnect"), TR("Sai da sessão. Quando quem hospeda sai, ela acaba para todos.", "Leave the session. When the host leaves, it ends for everyone.")) then pedir({ modo = "parar" }) end
    end
end

-- conexao pela Steam: quem faz tudo e o RE4Coop-4P; ele grava steam.json e le o pedido em steam_pedido.json
local sv, sv_em, convidados, busca_amigo, mais_amigos = nil, -1, {}, "", false
local function pedir_steam(a, id) json.dump_file("coop/steam_pedido.json", { a = a, id = id or "" }) end
-- fotos dos amigos: o RE4Coop-4P transforma cada foto da Steam em ate 360 retangulos (x, y, largura, altura em letras, e a cor).
-- So as linhas que aparecem na lista sao desenhadas, e so com esta aba aberta.
local fotos_txt, fotos_n, fotos_prontas = {}, -1, {}
local CORES_INICIAL = { { 96, 125, 214 }, { 72, 160, 132 }, { 196, 110, 84 }, { 150, 96, 190 }, { 190, 146, 62 }, { 92, 146, 176 } }
local function foto_de(id)
    local f = fotos_prontas[id]
    if f == nil then
        local t = fotos_txt[id]
        if type(t) ~= "string" then return nil end
        f = {}
        for i = 1, #t - 9, 10 do
            local x, y, w, h = t:byte(i, i + 3)
            local c = tonumber(t:sub(i + 4, i + 9), 16) or 0
            f[#f + 1] = { x - 48, y - 48, x + w - 96, y + h - 96, rgba(c >> 16, c >> 8 & 255, c & 255) }
        end
        fotos_prontas[id] = f
    end
    return f
end
local function rosto_amigo(a, cx, cy, r, cor)
    local f = D and foto_de(a.i)
    if f then
        -- as contas so sao refeitas quando a linha muda de lugar (rolagem)
        if f.x ~= cx or f.y ~= cy or f.r ~= r then
            local x0, y0, k, fl = cx - r + 0.5, cy - r + 0.5, r * 2 / 32, math.floor
            for i = 1, #f do
                local q = f[i]
                q.a, q.b = { fl(x0 + q[1] * k), fl(y0 + q[2] * k) }, { fl(x0 + q[3] * k), fl(y0 + q[4] * k) }
            end
            f.x, f.y, f.r = cx, cy, r
        end
        for i = 1, #f do
            local q = f[i]
            D:add_rect_filled(q.a, q.b, q[5], 0, 0)
        end
    else
        local c = CORES_INICIAL[(tonumber(a.i:sub(-4)) or 0) % #CORES_INICIAL + 1]
        bola(cx, cy, r, rgba(c[1], c[2], c[3]))
        local l = coop_cortar(a.n, 1):upper()
        local tw, th = medir(l, r * 1.05, true)
        escrever(l, cx - tw / 2, cy - th / 2, BRANCO, r * 1.05, true)
    end
    aro(cx, cy, r + 0.5 * S, cor, 2.6 * S) -- o aro esconde o serrilhado da borda e mostra a situacao, como na Steam
end

-- por que a ligacao caiu, em palavras. O numero e o da Steam (1 e 2 sao do mod)
local function motivo_txt(m)
    if m == 1 then return TR("o outro PC demorou demais para responder", "the other PC took too long to answer")
    elseif m == 2 or m == 1002 then return TR("ligou, mas nada chegou do outro lado", "it connected, but nothing arrived from the other side")
    elseif m == 1003 then return TR("quem hospeda ainda não viu você na sala", "the host hasn't seen you in the room yet")
    elseif m == 1004 then return TR("a sala está cheia", "the room is full")
    elseif m == 5003 then return TR("o outro PC parou de responder", "the other PC stopped answering")
    elseif m == 5008 then return TR("a Steam não conseguiu juntar os dois PCs", "Steam couldn't bring the two PCs together")
    elseif m == 5009 then return TR("o roteador ou o firewall bloqueou", "the router or the firewall blocked it")
    elseif m >= 3000 and m < 4000 then return TR("a Steam deste PC está sem rede", "Steam on this PC is offline")
    elseif m >= 1000 and m < 2000 then return TR("o outro lado recomeçou", "the other side started over") end
    return TR("a Steam encerrou a ligação", "Steam ended the connection")
end
-- a Steam deste PC sem rede: nenhum convite funciona ate ela voltar
local function info_rede_steam()
    if sv.off then info(TR("A Steam deste PC está sem rede ou no modo offline. O convite só funciona com ela conectada.", "Steam on this PC is offline. Invites only work while it's connected."), AMARELO)
    elseif (tonumber(sv.rd) or 100) < 0 then info(TR("A Steam deste PC ainda não chegou aos servidores dela.", "Steam on this PC hasn't reached its servers yet."), AMARELO) end
end
local function info_o_que_fazer()
    info(TR("O que tentar: os dois na mesma versão do mod. Quem hospeda fecha a sala, abre de novo e convida outra vez. Se continuar, usem o IP com o Radmin VPN.",
        "What to try: both on the same version of the mod. The host closes the room, opens it again and sends a new invite. If it stays like this, use the IP with Radmin VPN."))
end
-- pede dois cliques: este botao aparece no lugar do Entrar, e um clique repetido tirava o jogador da sala
local desligar_ate = 0
local function botao_desconectar(rotulo, de_novo)
    local confirma = os.clock() < desligar_ate
    if not botoes({ { "s_par", confirma and de_novo or rotulo, "perigo" } }) then return end
    if confirma then desligar_ate = 0; pedir({ modo = "parar" }) else desligar_ate = os.clock() + 4 end
end

local function cartao_steam()
    if not exe_aberto() then return end
    if os.clock() - sv_em > 0.4 then
        sv_em = os.clock()
        local n = json.load_file("coop/steam.json")
        if type(n) == "table" and n.e then sv = n end
        if sv and (sv.nf or 0) ~= fotos_n then
            local f = (sv.nf or 0) > 0 and json.load_file("coop/steam_fotos.json") or {}
            if type(f) == "table" then fotos_txt, fotos_n = f, sv.nf or 0 end
        end
    end
    cartao("con_steam", TR("Jogar pela Steam", "Play through Steam"), function()
        if not sv or sv.e == "espera" or sv.e == "abrindo" then info(TR("Ligando com a Steam...", "Connecting to Steam...")); return end
        if sv.e ~= "pronto" then
            if sv.m == "init" then info(TR("O jogo não conectou com a Steam. Feche o jogo e abra pela Steam, na conta que tem o RE4.",
                "The game didn't connect to Steam. Close the game and open it from Steam, on the account that owns RE4."), AMARELO)
            else info(TR("Não deu para usar a conexão da Steam neste PC. A conexão por IP, logo abaixo, funciona normalmente.",
                "The Steam connection couldn't be used on this PC. The IP connection below works as usual."), AMARELO) end
            return
        end
        local ps, h = type(sv.ps) == "table" and sv.ps or {}, st.modo == "hospedar"
        if sv.papel == "c" then
            local a = ps[1]
            if a and a.rx and n_ligados() > 1 then
                info(TR("Conectado pela Steam com ", "Connected through Steam with ") .. a.n .. ".", VERDE)
                if a.rota == "direta" then info(TR("Caminho: direto entre os dois PCs.", "Route: direct between the two PCs."))
                elseif a.rota and a.rota ~= "" then info(TR("Caminho: servidor da Steam em ", "Route: Steam server in ") .. a.rota .. ".") end
                if n_ligados() < 4 then -- v120: quem entrou tambem convida, pela propria Steam
                    info(TR("Para chamar um amigo para esta mesma sala: abra a lista de amigos da Steam, clique com o botão direito nele e convide para o jogo.",
                        "To bring a friend into this same room: open the Steam friends list, right-click your friend and invite them to the game."))
                end
            else
                if not a and sv.pq == "saiu" then
                    info(TR("Quem hospedava saiu da sala ou fechou o jogo.", "The host left the room or closed the game."), AMARELO)
                    info(TR("Quando a sala abrir de novo, você entra sozinho. Se chegar outro convite, aceite.", "When the room opens again, you'll join on your own. If you get another invite, accept it."))
                elseif st.motivo == "cheio" or st.motivo == "versao" then
                    info(st.motivo == "cheio" and TR("Os PCs se ligaram, mas a sessão já está cheia.", "The PCs connected, but the session is already full.")
                        or TR("Os PCs se ligaram, mas as versões do mod são diferentes.", "The PCs connected, but the mod versions are different."), AMARELO)
                else info(TR("Ligando com quem hospeda pela Steam...", "Connecting to the host through Steam...")) end
                info_rede_steam()
                if sv.cs ~= "" and not (a and a.rx) then -- convite novo enquanto este nao conecta
                    info(sv.cn .. TR(" chamou você para jogar.", " invited you to play."), VERDE)
                    if botoes({ { "s_ac", TR("Entrar", "Join"), "cheio" } }) then pedir_steam("entrar", sv.cs) end
                end
                if a and (a.mt or 0) ~= 0 then
                    info(TR("A última tentativa caiu: ", "The last attempt dropped: ") .. motivo_txt(a.mt) .. " (" .. a.mt .. ").", AMARELO)
                    info(TR("O mod tenta de novo sozinho, trocando o caminho a cada vez. Tentativa ", "The mod keeps retrying on its own, switching routes each time. Attempt ") .. (a.tn or 1) .. ".")
                    if sv.pq == "falhou" then info_o_que_fazer() end
                end
            end
            botao_desconectar(TR("Desconectar", "Disconnect"), TR("Clique de novo para confirmar", "Click again to confirm"))
            return
        end
        if sv.entrando then info(TR("Entrando na sala...", "Joining the room...")); return end
        if sv.cs ~= "" then
            info(sv.cn .. TR(" chamou você para jogar.", " invited you to play."), VERDE)
            local c = botoes({ { "s_ac", TR("Entrar", "Join"), "cheio" }, { "s_nao", TR("Agora não", "Not now") } })
            if c == "s_ac" then pedir_steam("entrar", sv.cs) elseif c == "s_nao" then pedir_steam("recusar") end
        end
        info_rede_steam()
        if sv.f == "bateu" then
            info((sv.fn or "") .. TR(" entrou na sala e saiu sem conectar. Quase sempre é outra versão do mod: a de 2 jogadores ou uma mais antiga.", " joined the room and left without connecting. It's almost always another version of the mod: the 2-player one or an older one."), AMARELO)
        elseif sv.f == "outra2p" then
            info(TR("Essa sala é da versão de 2 jogadores, e a sua é a de 4. Todos precisam da mesma.", "That room is from the 2-player version, and yours is the 4-player one. Everyone needs the same one."), AMARELO)
        elseif sv.f ~= "" then
            info(sv.f == "cheia" and TR("A sala já está com quatro pessoas.", "That room already has four people.")
                or sv.f == "sumiu" and TR("Essa sala não existe mais. Peça um convite novo.", "That room no longer exists. Ask for a new invite.")
                or sv.f == "outra" and TR("Essa sala é de outra versão do mod. Todos precisam da mesma versão.", "That room is from another version of the mod. Everyone needs the same version.")
                or sv.f == "criar" and TR("A Steam não abriu a sala. O mod tenta de novo sozinho.", "Steam didn't open the room. The mod keeps trying on its own.")
                or TR("Não deu para entrar na sala. Peça um convite novo.", "Couldn't join the room. Ask for a new invite."), AMARELO)
        end
        if st.modo == "entrar" and n_ligados() > 1 then
            info(TR("Você está conectado por IP. Para trocar para a Steam, clique em Desconectar e entre por um convite.", "You're connected by IP. To switch to Steam, click Disconnect and join through an invite."))
            return
        end
        if sv.papel == "h" then
            for _, a in ipairs(ps) do
                if a.rx and a.rota == "direta" then info(a.n .. TR(": conectado, direto entre os dois PCs.", ": connected, direct between the two PCs."), VERDE)
                elseif a.rx then info(a.n .. TR(": conectado pela Steam.", ": connected through Steam.") .. (a.rota and a.rota ~= "" and " " .. TR("Caminho: servidor da Steam em ", "Route: Steam server in ") .. a.rota .. "." or ""), VERDE)
                elseif (a.mt or 0) ~= 0 then info(a.n .. TR(": tentando de novo, ", ": retrying, ") .. motivo_txt(a.mt) .. " (" .. a.mt .. ").", AMARELO)
                    if (a.tn or 1) >= 4 then info_o_que_fazer() end
                else info(a.n .. TR(": ligando...", ": connecting...")) end
            end
            if #ps == 0 then
                info(sv.sala and TR("Sala aberta. Falta alguém aceitar o convite.", "Room open. Someone still has to accept the invite.")
                    or TR("Abrindo a sala...", "Opening the room..."), sv.sala and VERDE or nil)
                if sv.sala and (sv.u or ""):sub(-3) == ":ok" then
                    info(TR("Se ele já aceitou e não aparece aqui: ele precisa estar com o jogo aberto e com esta mesma versão do mod. Depois, em F10 > Conexão, ele clica em Entrar.",
                        "If they accepted and don't show up here: they need the game open with this same version of the mod. Then they click Join in F10 > Connection."))
                end
            end
        end
        if h and math.max(n_ligados(), 1 + #ps) >= 4 then
            info(TR("Já são 4 jogadores.", "You already have 4 players."))
            if sv.papel == "h" then botao_desconectar(TR("Fechar a sala", "Close the room"), TR("Clique de novo: desliga todos", "Click again: disconnects everyone")) end
            return
        end
        info(TR("O convite chega no chat da Steam. Todos precisam desta mesma versão do mod. Com a sala aberta, seus amigos da Steam também podem entrar.",
            "The invite arrives in Steam chat. Everyone needs this same version of the mod. While the room is open, your Steam friends can join it too."))
        if h then info(TR("Steam e IP funcionam juntos: cada um pode entrar de um jeito.", "Steam and IP work together: each person can join either way.")) end
        if sv.perto and sv.perto ~= "" then info(TR("Servidor da Steam mais perto de você: ", "Closest Steam server to you: ") .. sv.perto) end
        local todos = type(sv.am) == "table" and sv.am or {}
        if #todos > 8 then
            local m, v = campo("amigo", TR("Procurar amigo", "Find a friend"), busca_amigo, 24, nil, TR("nome na Steam", "Steam name"))
            if m then busca_amigo = v end
        else busca_amigo = "" end
        local lista, q = {}, busca_amigo:lower()
        for _, a in ipairs(todos) do if q == "" or a.n:lower():find(q, 1, true) then lista[#lista + 1] = a end end
        if #lista == 0 then info(#todos == 0 and TR("Nenhum amigo conectado na Steam agora.", "None of your Steam friends are online right now.") or TR("Ninguém com esse nome.", "Nobody by that name.")) end
        for i = 1, math.min(#lista, (mais_amigos or q ~= "") and 200 or 8) do
            local a = lista[i]
            local h = 50 * S
            if visivel(L.y, h) then
                local bw, r = 108 * S, 19.5 * S
                local cor = a.s == 1 and rgba(87, 166, 222) or rgba(140, 200, 66) -- as cores da propria Steam: azul conectado, verde jogando
                local b = suave("la" .. a.i, em_cima(L.x - 8 * S, L.y, L.w + 16 * S, h - 4 * S) and 1 or 0)
                ret(L.x - 8 * S, L.y, L.w + 16 * S, h - 4 * S, rgba(255, 255, 255, 0.022 + 0.05 * b), 9 * S)
                rosto_amigo(a, L.x + r + 2 * S, L.y + (h - 4 * S) / 2, r, cor)
                local tx = L.x + r * 2 + 16 * S
                caber(a.n, tx, L.y + 5 * S, BRANCO, 16 * S, L.w - (tx - L.x) - bw - 12 * S, true)
                escrever(a.s == 3 and TR("com a sala aberta", "room open") or a.s == 2 and TR("no RE4", "in RE4") or TR("na Steam", "on Steam"), tx, L.y + 26 * S, a.s >= 2 and cor or FRACO, 13 * S)
                local by = L.y + 8 * S
                if a.s == 3 and a.l ~= "" then
                    if botao_em("am" .. a.i, TR("Entrar", "Join"), L.x + L.w - bw, by, bw, 30 * S, "cheio", 14) then pedir_steam("entrar", a.l) end
                else
                    local ja = convidados[a.i] and os.clock() - convidados[a.i] < 15
                    local nao = ja and sv.u == a.i .. ":nao"
                    if botao_em("am" .. a.i, nao and TR("Não foi", "Not sent") or ja and TR("Convidado", "Invited") or TR("Convidar", "Invite"), L.x + L.w - bw, by, bw, 30 * S, not ja and "cheio" or nil, 14) and not ja then
                        convidados[a.i] = os.clock()
                        pedir_steam("convidar", a.i)
                    end
                end
            end
            L.y = L.y + h
        end
        local bt = {}
        if q == "" and #lista > 8 then bt[1] = { "s_mais", mais_amigos and TR("Mostrar menos", "Show fewer") or TR("Mostrar todos", "Show all") .. " (" .. #lista .. ")" } end
        if #bt > 0 and botoes(bt) == "s_mais" then mais_amigos = not mais_amigos end
        if sv.papel == "h" then botao_desconectar(TR("Fechar a sala", "Close the room"), TR("Clique de novo: desliga todos", "Click again: disconnects everyone")) end
    end)
end

local function aba_conexao()
    aviso_exe()
    aviso_versao()
    aviso_conexao()
    cartao_steam()
    cartao("con_ips", TR("Seus IPs", "Your IPs"), function()
        info(TR("Quem hospeda passa um deles para os outros 3. Com Radmin VPN, use o que começa com 26.", "The host gives one of them to the other 3. With Radmin VPN, use the one that starts with 26."))
        local n = 0
        for ip in tostring(st and st.meus_ips or ""):gmatch("[0-9]+%.[0-9]+%.[0-9]+%.[0-9]+") do
            n = n + 1
            local radmin = ip:match("^26%.") ~= nil
            escrever(ip, L.x, L.y + 6 * S, BRANCO, 16.5 * S, true)
            caber(radmin and TR("Radmin, use esse", "Radmin, use this one") or TR("rede de casa", "home network"), L.x + 150 * S, L.y + 8 * S, radmin and VERDE or FRACO, 13.5 * S, L.w - 260 * S)
            local ok = copiado_ip == ip and os.clock() < copiado_ate
            if botao_em("cp" .. n, ok and TR("Copiado", "Copied") or TR("Copiar", "Copy"), L.x + L.w - 92 * S, L.y, 92 * S, 30 * S, ok and "cheio" or nil, 14) then
                json.dump_file("coop/copiar.json", { ip = ip })
                copiado_ip, copiado_ate = ip, os.clock() + 2
            end
            L.y = L.y + 38 * S
        end
        if n == 0 then info(TR("Nenhum IP ainda. Confira a sua internet e o Radmin.", "No IP yet. Check your internet and Radmin."), AMARELO) end
    end)
    cartao("con_ent", TR("Entrar no jogo de alguém", "Join someone's game"), function()
        local m, v = campo("ip", TR("IP de quem hospeda (Ctrl+V cola)", "Host's IP (Ctrl+V to paste)"), ip_digitado, 15, "ip", "26.0.0.0")
        if m then ip_digitado = v end
        -- v81: colar pelo botao (so le a area de transferencia quando voce clica ou aperta Ctrl+V)
        local usar_ultimo = op.ultimo_ip and op.ultimo_ip ~= ip_digitado
        local bt = { { "b_colar", TR("Colar IP", "Paste IP") } }
        if usar_ultimo then bt[2] = { "b_ultimo", TR("Último: ", "Last: ") .. op.ultimo_ip } end
        local cb = botoes(bt, 2, 30)
        if cb == "b_colar" then
            local ok, t = pcall(imgui.get_clipboard)
            local ip = ok and type(t) == "string" and so_ip(t)
            foco = nil
            if ip then ip_digitado, colar_msg = ip, nil else colar_msg = os.clock() + 4 end
        elseif cb == "b_ultimo" then ip_digitado, foco = op.ultimo_ip, nil end
        if colar_msg and os.clock() < colar_msg then info(TR("O que você copiou não é um IP. Copie de novo, só os números.", "What you copied isn't an IP. Copy it again, numbers only."), AMARELO) end
        local c = botoes({ { "b_ent", TR("Entrar", "Join"), "cheio" }, { "b_hos", TR("Hospedar", "Host") }, { "b_par", TR("Desconectar", "Disconnect"), "perigo" } })
        if c == "b_ent" then entrar() elseif c == "b_hos" then pedir({ modo = "hospedar" }) elseif c == "b_par" then pedir({ modo = "parar" }) end
    end)
end

local function aba_voce()
    cartao("voc_nome", TR("Seu nome", "Your name"), function()
        local m, v = chave("steam", TR("Usar o nome da Steam", "Use my Steam name"),
            nome_steam and (TR("Na Steam: ", "On Steam: ") .. nome_steam) or TR("A Steam ainda não respondeu.", "Steam hasn't answered yet."), op.steam)
        if m then op.steam = v; aplicar_nome(); salvar_menu() end
        if not op.steam or not nome_steam then
            local m2, v2 = campo("meunome", TR("Nome que os outros veem", "Name the others see"), nome_manual, 16, nil, TR("escreva seu nome", "type your name"))
            if m2 then nome_manual = v2; aplicar_nome(); salvar_menu() end
        end
    end)
    if coop_troca_menu then coop_troca_menu(U) end
    if coop_vozes_menu then coop_vozes_menu(U) end
end

local function aba_parceiro()
    local n = 0
    for k = 1, 4 do
        local J = jogando(k)
        if J and k ~= coop_eu_slot then
            n = n + 1
            local sub = (J.pers or "Leon") .. (J.dist and string.format("   %.0f m", J.dist) or "") .. (ping_de(k) >= 0 and "   " .. ping_de(k) .. " ms" or "")
            cartao("par_j" .. k, "P" .. k .. "   " .. coop_nome_de(k), function()
                bola(L.x + 7 * S, L.y + 9 * S, 7 * S, cor_k(k))
                escrever(sub, L.x + 24 * S, L.y, FRACO, 14.5 * S)
                L.y = L.y + 28 * S
                if coop_puxar then
                    local c = botoes({ { "pux" .. k, TR("Puxar para perto", "Pull over"), "cheio" }, { "ir" .. k, TR("Ir até lá", "Go there") } })
                    if c == "pux" .. k then coop_puxar(k) elseif c == "ir" .. k then coop_ir_ate(k) end
                end
                if J.nome then
                    local m, v = campo("apelido" .. k, TR("Apelido só para você (vazio = o nome que a pessoa usa)", "Nickname only you see (empty = the name they use)"), coop_apelidos[J.nome] or "", 16, nil, J.nome)
                    if m then coop_apelidos[J.nome] = v ~= "" and v or nil; salvar_menu() end
                end
            end)
        end
    end
    if n == 0 then cartao("par_nada", TR("Jogadores", "Players"), function() info(TR("Ninguém na fase com você agora.", "Nobody is in the level with you right now.")) end) end
    if coop_largar_menu then coop_largar_menu(U) end -- v115
    if coop_chat_menu then coop_chat_menu(U) end -- v119
    cartao("par_placa", TR("Nome em cima da cabeça", "Name above their head"), function()
        local o = coop_placa_op
        local m, v = chave("pl1", TR("Mostrar o nome", "Show the name"), nil, o.mostrar); if m then o.mostrar = v; salvar_menu() end
        if o.mostrar then
            m, v = chave("pl2", TR("Mostrar o personagem ao lado", "Show the character next to it"), nil, o.pers); if m then o.pers = v; salvar_menu() end
            m, v = barra("pl3", TR("Tamanho", "Size"), o.tam, 60, 180, 5, "%"); if m then o.tam = v; salvar_menu() end
            m, v = barra("pl4", TR("Aparece até", "Visible up to"), o.dist, 10, 150, 5, " m"); if m then o.dist = v; salvar_menu() end
        end
    end)
    cartao("par_bon", TR("Boneco e sons", "Body and sounds"), function()
        local m, v = chave("prever", TR("Prever o movimento deles", "Predict their movement"), TR("Menos atraso entre os jogos.", "Less delay between the games."), coop_previsao ~= false)
        if m then coop_previsao = v; salvar_menu() end
        m, v = chave("roupa", TR("Mostrar com a sua roupa", "Show them in your outfit"), TR("Ligue só se alguém ficar invisível.", "Turn it on only if someone turns invisible."), coop_roupa_minha)
        if m then coop_roupa_minha = v; salvar_menu() end
        m, v = chave("sonsp", TR("Ouvir os sons deles", "Hear their sounds"), TR("Tiros, passos e voz dos outros.", "The others' shots, steps and voice."), coop_sons_parceiro)
        if m then coop_sons_parceiro = v; salvar_menu() end
        m, v = chave("colisao", TR("Colisão entre jogadores", "Collision between players"), TR("Um não atravessa o outro.", "You can't walk through each other."), coop_colisao)
        if m then coop_colisao = v; salvar_menu() end
    end)
    if coop_puxar then
        cartao("par_pux", TR("Longe ou travado", "Far away or stuck"), function()
            if botoes({ { "puxar", TR("Puxar todos (F5)", "Pull everyone (F5)"), "cheio" } }, 2) then coop_puxar() end
            info(TR("Se o lugar ainda não carregou no jogo de quem vai, o mod segura o Leon parado até o chão aparecer. Se não carregar, ele volta para onde estava.",
                "If the place hasn't loaded in the game of whoever is moving, the mod holds Leon still until the floor is there. If it doesn't load, he goes back to where he was."))
        end)
    end
end

-- v71: motivo de uma chave que nao entrou (o coop_itens.lua devolve em portugues)
local MOTIVOS_EN = {
    ["ja tinha, tirei do mapa"] = "already had it, removed it from the map",
    ["ja tinha"] = "already had it",
    ["mapa nao carregado"] = "map not loaded",
    ["nao achei essa chave no seu mapa"] = "this key isn't on your map",
    ["o jogo nao montou o item"] = "the game didn't create the item",
    ["sem inventario de chaves"] = "no key inventory",
    ["o jogo recusou"] = "the game refused it",
}
local function motivo(m)
    m = tostring(m)
    if MOTIVOS_EN[m] then return TR(m, MOTIVOS_EN[m]) end
    if m:find("^erro ") then return TR("erro", "error") .. " " .. m:sub(6) end
    return m
end

local function aba_jogo()
    if coop_online_menu then coop_online_menu(U) end -- v112
    if coop_cutscene_menu then coop_cutscene_menu(U) end
    if coop_limbo_menu then coop_limbo_menu(U) end
    if coop_fogo_amigo_menu then coop_fogo_amigo_menu(U) end
    if coop_reviver_menu then coop_reviver_menu(U) end
    if coop_ashley_menu then coop_ashley_menu(U) end -- v115
    if coop_partilha_menu then coop_partilha_menu(U) end
    if coop_mundo_menu then coop_mundo_menu(U) end
    cartao("jog_chaves", TR("Chaves dos outros", "The others' keys"), function()
        local m, v
        if coop_itens_ligado then
            m, v = chave("chaves", TR("Receber as chaves que os outros pegarem", "Receive the keys the others pick up"), nil, coop_itens_ligado())
            if m then coop_itens_ligado(v) end
        end
        if coop_itens_auto_ligar then
            m, v = chave("chaves_auto", TR("Receber sozinho", "Receive automatically"), TR("Quando o Leon fica parado por 1 segundo.", "When Leon stands still for 1 second."), coop_itens_auto == true)
            if m then coop_itens_auto_ligar(v) end
        end
        if coop_itens_fila then
            local nf = coop_itens_fila()
            if nf > 0 then
                info(nf .. TR(" chave(s) esperando. Clique com o Leon parado, longe de portas.", " key(s) waiting. Click while Leon stands still, away from doors."), AMARELO)
                if botoes({ { "receber", TR("Receber agora", "Receive now"), "cheio" } }) then
                    itens_msg = TR("Recebidas: ", "Received: ") .. tostring(coop_itens_receber())
                    if coop_itens_ultimo then itens_msg = itens_msg .. " (" .. motivo(coop_itens_ultimo) .. ")" end
                end
            end
            if itens_msg then info(itens_msg, VERDE) end
        end
    end)
    if coop_portas_ligado then
        cartao("jog_portas", TR("Portas", "Doors"), function()
            local m, v
            if coop_portas_passar then
                m, v = chave("portas_passar", TR("Abrir para todos quando um passa", "Open for everyone when one goes through"),
                    TR("Depois a porta fecha sozinha, pelo tempo do jogo.", "Then the door closes by itself, on the game's own timer."), coop_portas_passar())
                if m then coop_portas_passar(v) end
            end
            m, v = chave("portas", TR("Abrir as portas que os outros destrancarem", "Open the doors the others unlock"),
                coop_portas_qtd() .. TR(" porta(s) na lista. Zera sozinha em jogo novo.", " door(s) on the list. Clears by itself on a new game."), coop_portas_ligado())
            if m then coop_portas_ligado(v) end
            if botoes({ { "limpar", TR("Limpar a lista", "Clear the list") } }, 2) then coop_portas_limpar() end
        end)
    end
    if coop_reset_agora then
        cartao("jog_reset", TR("Algo ficou estranho?", "Something looks off?"), function()
            info(TR("Faz o papel do Reset scripts, só no co-op: inimigos, boneco, sons e animais. Não mexe no seu save nem nas opções.", "Works as Reset scripts, only for the co-op: enemies, body, sounds and animals. Your save and options stay as they are."))
            if botoes({ { "reset", TR("Reiniciar o co-op (Reset scripts)", "Restart the co-op (Reset scripts)") } }, 1) then coop_reset_agora() end
        end)
    end
end

local function aba_inimigos()
    cartao("ini_chefe", TR("Chefes", "Bosses"), function()
        local m, v = chave("chefe", TR("Modo chefe", "Boss mode"), TR("Só divide a vida dos inimigos com 5000 ou mais. Ligue em lutas como Dr. Salvador e Garrador, e desligue depois.",
            "Only shares health for enemies with 5000 HP or more. Use it for fights like Dr. Salvador and Garrador, then turn it off."), coop_modo_chefe == true)
        if m then coop_modo_chefe = v end
        if coop_modo_chefe_dele and not coop_modo_chefe then info(coop_nome_de(coop_modo_chefe_dele) .. TR(" ligou o modo chefe. Está valendo para todos.", " turned on boss mode. It applies to everyone.")) end
    end)
    if coop_inimigos_menu then coop_inimigos_menu(U) end
    if coop_aleatorio_menu then coop_aleatorio_menu(U) end
    if coop_dificuldade_menu then coop_dificuldade_menu(U) end -- v117
    if coop_armas_menu then coop_armas_menu(U) end
    if coop_itens_aleatorios_menu then coop_itens_aleatorios_menu(U) end
    if coop_partilha_menu_itens then coop_partilha_menu_itens(U) end
    if coop_missoes_menu then coop_missoes_menu(U) end
    if coop_reviver_menu_tempo then coop_reviver_menu_tempo(U) end
end

local function aba_tela()
    cartao("tel_menu", TR("Menu", "Menu"), function()
        escrever(TR("Cor", "Color"), L.x, L.y + 4 * S, TEXTO, 15.5 * S)
        for i, c in ipairs(CORES_MENU) do
            local cx, cy, r = L.x + L.w - (#CORES_MENU - i) * 36 * S - 14 * S, L.y + 14 * S, 11 * S
            local sobre = em_cima(cx - r - 4 * S, cy - r - 4 * S, r * 2 + 8 * S, r * 2 + 8 * S)
            bola(cx, cy, r, rgba(c[2], c[3], c[4]))
            if op.cor == c[1] then aro(cx, cy, r + 3.5 * S, BRANCO, 2 * S) elseif sobre then aro(cx, cy, r + 3.5 * S, FRACO, 1.5 * S) end
            if sobre and P.clicou then op.cor = c[1]; salvar_menu() end
        end
        L.y = L.y + 38 * S
        local m, v = barra("mtam", TR("Tamanho", "Size"), coop_menu_tam_prov or op.tam, 70, 150, 5, "%")
        if m then coop_menu_tam_prov = v end -- so aplica ao soltar, senao o menu foge do mouse
        if coop_menu_tam_prov and ativo ~= "mtam" then op.tam, coop_menu_tam_prov = coop_menu_tam_prov, nil; salvar_menu() end
        m, v = barra("mopac", TR("Fundo", "Background"), op.opac, 50, 100, 2, "%"); if m then op.opac = v; salvar_menu() end
        m, v = barra("mmouse", TR("Velocidade do mouse no menu", "Mouse speed in the menu"), op.mouse, 30, 300, 10, "%"); if m then op.mouse = v; salvar_menu() end
    end)
    cartao("tel_idi", TR("Idioma", "Language"), function()
        local l = {}
        for i, x in ipairs(COOP_IDIOMAS or { { "pt", "Português" }, { "en", "English" } }) do l[i] = { x[1], x[2], x[1] == coop_idioma and "marcado" or nil } end
        local c = botoes(l, 4, 32)
        if c and c ~= coop_idioma then coop_idioma = c; medidas, quebras = {}, {}; salvar_menu() end
        if coop_idioma == "zh" and coop_tem_chines and not coop_tem_chines() then -- v119: REFramework de antes de marco de 2025
            info("This REFramework is too old to show Chinese letters. Update REFramework.", AMARELO)
        end
    end)
    if coop_mapa_menu then coop_mapa_menu(U) end -- v115: mapa e minimapa (coop_mapa.lua)
    cartao("tel_hud", TR("Na tela do jogo", "On the game screen"), function()
        local m, v = chave("hudl", TR("Mostrar distância e ping", "Show distance and ping"), TR("A linha no canto de cima.", "The line in the top corner."), coop_hud_linha)
        if m then coop_hud_linha = v; salvar_menu() end
        m, v = chave("vidap", TR("Vida dos amigos", "Friends' health"), TR("Linha de batimento embaixo do nome e no painel da maleta.", "A heartbeat line under their name and in the case panel."), coop_placa_op.vida ~= false)
        if m then coop_placa_op.vida = v; salvar_menu() end
    end)
end

local function aba_ajuda()
    local function passos(l)
        for i, s in ipairs(l) do
            bola(L.x + 10 * S, L.y + 9 * S, 10 * S, ac(0.85))
            local tw, th = medir(tostring(i), 13 * S, true)
            escrever(tostring(i), L.x + 10 * S - tw / 2, L.y + 9 * S - th / 2, BRANCO, 13 * S, true)
            for _, t in ipairs(quebrar(s, L.w - 32 * S, 15 * S)) do escrever(t, L.x + 32 * S, L.y, TEXTO, 15 * S); L.y = L.y + 19 * S end
            L.y = L.y + 8 * S
        end
    end
    cartao("aj1", TR("Como jogar", "How to play"), function()
        passos({
            TR("Todos instalam esta mesma versão do mod.", "Everyone installs this same version of the mod."),
            TR("Fiquem no mesmo capítulo e na mesma parte da fase.", "Be at the same chapter and the same part of the level."),
            TR("Um clica em Hospedar e passa o IP (aba Conexão).", "One player clicks Host and shares their IP (Connection tab)."),
            TR("Os outros (até 3) colam o IP em Conexão e clicam em Entrar.", "The others (up to 3) paste the IP in Connection and click Join."),
            TR("Bolinha verde no topo quer dizer conectado.", "A green dot at the top means connected."),
        })
    end)
    cartao("aj2", TR("Teclas", "Keys"), function()
        local ch = coop_chat_tecla and coop_chat_tecla() -- v119
        for _, k in ipairs({
            { "F10", TR("Abre e fecha este menu", "Opens and closes this menu") },
            { "F5", TR("Puxa todos para perto de você", "Pulls everyone next to you") },
            { "F6", TR("Na cutscene: começar sem esperar os outros", "In a cutscene: start without waiting for the others") },
            { "F3", TR("Voo para sair do limbo (só quem hospeda)", "Fly mode to leave the void (host only)") },
            ch and { ch, TR("Abre o chat de texto", "Opens the text chat") } or nil, -- por ultimo: sem o chat, a lista acaba antes
        }) do
            local tw, th = medir(k[1], 14 * S, true)
            if tw > 40 * S then tw = 40 * S end
            ret(L.x, L.y, 44 * S, 24 * S, rgba(255, 255, 255, 0.09), 6 * S)
            caber(k[1], L.x + (44 * S - tw) / 2, L.y + (24 * S - th) / 2, BRANCO, 14 * S, 40 * S, true)
            escrever(k[2], L.x + 58 * S, L.y + 3 * S, TEXTO, 15 * S)
            L.y = L.y + 32 * S
        end
        info(TR("Todos precisam da mesma versão do mod.", "Everyone needs the same version of the mod."))
    end)
end

-- icones simples, desenhados (cx, cy = centro, r = meio tamanho)
local ICONES = {
    inicio = function(x, y, r, c) tri(x, y - r, x - r, y, x + r, y, c); ret(x - r * 0.68, y, r * 1.36, r * 0.9, c, 1.5 * S) end,
    conexao = function(x, y, r, c) bola(x - r * 0.7, y + r * 0.5, r * 0.36, c); bola(x + r * 0.7, y + r * 0.5, r * 0.36, c); bola(x, y - r * 0.6, r * 0.36, c)
        linha(x - r * 0.7, y + r * 0.5, x, y - r * 0.6, c, 1.6 * S); linha(x + r * 0.7, y + r * 0.5, x, y - r * 0.6, c, 1.6 * S) end,
    voce = function(x, y, r, c) bola(x, y - r * 0.45, r * 0.46, c); ret(x - r * 0.8, y + r * 0.18, r * 1.6, r * 0.8, c, r * 0.4) end,
    parceiro = function(x, y, r, c) bola(x - r * 0.45, y - r * 0.4, r * 0.38, c); ret(x - r, y + r * 0.15, r * 1.1, r * 0.75, c, r * 0.35)
        bola(x + r * 0.55, y - r * 0.4, r * 0.38, c); ret(x + r * 0.2, y + r * 0.15, r * 0.85, r * 0.75, c, r * 0.35) end,
    jogo = function(x, y, r, c) ret(x - r, y - r * 0.55, r * 2, r * 1.15, c, r * 0.5); bola(x + r * 0.45, y, r * 0.17, rgba(24, 24, 32)); ret(x - r * 0.68, y - r * 0.08, r * 0.5, r * 0.16, rgba(24, 24, 32)); ret(x - r * 0.51, y - r * 0.25, r * 0.16, r * 0.5, rgba(24, 24, 32)) end,
    inimigos = function(x, y, r, c) aro(x, y, r * 0.75, c, 1.7 * S); linha(x - r, y, x - r * 0.35, y, c, 1.7 * S); linha(x + r * 0.35, y, x + r, y, c, 1.7 * S); linha(x, y - r, x, y - r * 0.35, c, 1.7 * S); linha(x, y + r * 0.35, x, y + r, c, 1.7 * S) end,
    tela = function(x, y, r, c) borda(x - r, y - r * 0.75, r * 2, r * 1.3, c, 2 * S, 1.7 * S); ret(x - r * 0.5, y + r * 0.8, r, r * 0.18, c) end,
    ajuda = function(x, y, r, c) aro(x, y, r * 0.95, c, 1.7 * S); local w, h = medir("?", r * 1.6, true); escrever("?", x - w / 2, y - h / 2, c, r * 1.6, true) end,
}
local ABAS = {
    { "inicio", "Início", "Home", aba_inicio, "Conecte e jogue em até 4", "Connect and play with up to 4" },
    { "conexao", "Conexão", "Connection", aba_conexao, "Convide pela Steam ou use o IP", "Invite through Steam or use the IP" },
    { "voce", "Você", "You", aba_voce, "Seu nome, personagem e voz", "Your name, character and voice" },
    { "parceiro", "Jogadores", "Players", aba_parceiro, "Puxar, apelidos e como eles aparecem", "Pull, nicknames and how they show up" },
    { "jogo", "Jogo", "Game", aba_jogo, "Cutscenes, limbo, chaves e portas", "Cutscenes, the void, keys and doors" },
    { "inimigos", "Inimigos", "Enemies", aba_inimigos, "Chefes e sincronização", "Bosses and sync" },
    { "tela", "Tela", "Display", aba_tela, "Visual do menu e do jogo", "Menu and game visuals" },
    { "ajuda", "Ajuda", "Help", aba_ajuda, "Como jogar e teclas", "How to play and keys" },
}
-- nomes antigos das abas (outros scripts podem abrir uma aba)
function coop_menu_abrir(a) aberto = true; if a then aba = a end end

---------------------------------------------------------------- janela
local jan = { x = nil, y = nil, w = 0, h = 0, pega = nil }
local entrada = 0
-- v112: a janelinha: escurece o menu, mostra o titulo e o que quem abriu mandou desenhar. Fecha no X, fora dela, no Esc ou no botao dela
local function desenhar_popup()
    local p = pop
    local fora_x, fora_y, fora_w, fora_h = jan.x, jan.y, jan.w, jan.h
    ret(fora_x, fora_y, fora_w, fora_h, rgba(0, 0, 0, 0.62), 14 * S)
    local w = 520 * S
    local alt = alturas["popup"] or 200 * S
    local h = math.min(alt, fora_h - 40 * S)
    local x, y = fora_x + (fora_w - w) / 2, fora_y + (fora_h - h) / 2
    ret(x, y, w, h, rgba(24, 24, 34, 1), 12 * S)
    borda(x, y, w, h, ac(0.7), 12 * S, 1.4 * S)
    livre = true
    escrever(p.t, x + 22 * S, y + 15 * S, BRANCO, 19 * S, true)
    local fx, fy = x + w - 27 * S, y + 26 * S
    local sobre_x = em_cima(fx - 14 * S, fy - 14 * S, 28 * S, 28 * S)
    ret(fx - 13 * S, fy - 13 * S, 26 * S, 26 * S, rgba(238, 94, 94, 0.75 * suave("fecharpop", sobre_x and 1 or 0)), 7 * S)
    linha(fx - 5 * S, fy - 5 * S, fx + 5 * S, fy + 5 * S, TEXTO, 2 * S)
    linha(fx + 5 * S, fy - 5 * S, fx - 5 * S, fy + 5 * S, TEXTO, 2 * S)
    if P.clicou and not p.novo and (sobre_x or not em_cima(x, y, w, h)) then pop = nil end
    livre = false
    V.x, V.y, V.w, V.h = x + 1, y + 50 * S, w - 2, h - 56 * S
    local maxr = math.max(0, alt - h)
    if P.roda ~= 0 then p.rol = p.rol - (P.roda > 0 and 1 or -1) * 70 * S end
    p.rol = math.max(0, math.min(maxr, p.rol))
    if D then D:push_clip_rect({ V.x, V.y }, { V.x + V.w, V.y + V.h }, true) end
    L.x, L.w, L.y = x + 22 * S, w - 44 * S, V.y + 4 * S - p.rol
    local ini = L.y
    local clicou = P.clicou
    if p.novo then P.clicou = false end -- o clique que abriu a janelinha nao vale dentro dela
    pcall(p.fn)
    P.clicou = clicou
    alturas["popup"] = L.y - ini + 66 * S
    if D then D:pop_clip_rect() end
    p.novo = false
end

local function janela(LW, LH)
    atras = pop ~= nil
    S = LH / 1080 * op.tam / 100
    local maxS = math.min((LW - 20) / 900, (LH - 20) / 640)
    if S > maxS then S = maxS end
    local w, h = 900 * S, 640 * S
    if not jan.x or jan.w ~= w then jan.x, jan.y, jan.w, jan.h = (LW - w) / 2, (LH - h) / 2, w, h end
    livre = true
    -- arrastar pelo cabecalho
    if P.clicou and em_cima(jan.x + 200 * S, jan.y, w - 260 * S, 66 * S) then jan.pega = { P.x - jan.x, P.y - jan.y } end
    if jan.pega then
        jan.x, jan.y = math.max(0, math.min(LW - w, P.x - jan.pega[1])), math.max(0, math.min(LH - h, P.y - jan.pega[2]))
        if not P.down then jan.pega = nil end
    end
    local x, y = jan.x, jan.y
    local op_fundo = op.opac / 100
    for i = 1, 5 do ret(x - i * 3 * S, y - i * 2 * S, w + i * 6 * S, h + i * 6 * S, rgba(0, 0, 0, 0.07), (14 + i * 3) * S) end
    ret(x, y, w, h, rgba(17, 17, 24, op_fundo), 14 * S)
    -- lateral
    local lw = 200 * S
    ret(x, y, lw, h, rgba(10, 10, 15, 0.55 * op_fundo), 14 * S)
    ret(x + lw - 14 * S, y, 14 * S, h, rgba(17, 17, 24, 0.0))
    degrade(x + lw, y, w - lw - 14 * S, 66 * S, ac(0.16), ac(0.0))
    linha(x + lw, y + 66 * S, x + w, y + 66 * S, rgba(255, 255, 255, 0.07), 1)
    linha(x + lw, y, x + lw, y + h, rgba(255, 255, 255, 0.06), 1)
    borda(x, y, w, h, ac(0.42), 14 * S, 1.4 * S)

    escrever("RE4", x + 22 * S, y + 17 * S, BRANCO, 27 * S, true)
    local tw = medir("RE4", 27 * S, true)
    escrever("CO-OP", x + 27 * S + tw, y + 17 * S, ac(1, 1.12), 27 * S, true)
    escrever(tostring(coop_versao_txt or "?"), x + 23 * S, y + 47 * S, APAGADO, 13 * S)

    -- abas
    local ay = y + 82 * S
    for _, a in ipairs(ABAS) do
        local sel = aba == a[1]
        local bx, bw, bh = x + 12 * S, lw - 24 * S, 42 * S
        local sobre = em_cima(bx, ay, bw, bh)
        local b, k = suave("ab" .. a[1], sobre and 1 or 0), suave("as" .. a[1], sel and 1 or 0)
        if b > 0 then ret(bx, ay, bw, bh, rgba(255, 255, 255, 0.05 * b), 9 * S) end
        if k > 0 then ret(bx, ay, bw, bh, ac(0.24 * k), 9 * S); ret(bx, ay + bh * (0.5 - 0.28 * k), 3.5 * S, bh * 0.56 * k, ac(k), 2 * S) end
        local c = sel and BRANCO or (sobre and TEXTO or FRACO)
        ICONES[a[1]](bx + 25 * S, ay + bh / 2, 8.5 * S, sel and ac(1, 1.15) or c)
        caber(TR(a[2], a[3]), bx + 46 * S, ay + 10.5 * S, c, 16 * S, bw - 52 * S, sel)
        if sobre and P.clicou then aba, foco = a[1], nil end
        ay = ay + bh + 4 * S
    end
    -- rodape da lateral: quem esta jogando
    local ry = y + h - 62 * S
    linha(x + 18 * S, ry - 6 * S, x + lw - 18 * S, ry - 6 * S, rgba(255, 255, 255, 0.07), 1)
    local eu = coop_meu_nome ~= "" and coop_meu_nome or TR("Sem nome", "No name")
    bola(x + 36 * S, ry + 25 * S, 15 * S, ac(0.9))
    local l1 = coop_cortar(eu, 1):upper()
    local iw, ih = medir(l1, 15 * S, true)
    escrever(l1, x + 36 * S - iw / 2, ry + 25 * S - ih / 2, BRANCO, 15 * S, true)
    escrever(eu, x + 60 * S, ry + 7 * S, TEXTO, 15 * S, true)
    escrever(op.steam and nome_steam and "Steam" or TR("nome escolhido", "chosen name"), x + 60 * S, ry + 26 * S, APAGADO, 12.5 * S)

    -- cabecalho
    local atual = ABAS[1]
    for _, a in ipairs(ABAS) do if a[1] == aba then atual = a end end
    escrever(TR(atual[2], atual[3]), x + lw + 24 * S, y + 11 * S, BRANCO, 23 * S, true)
    local s, cor = status_txt()
    local sw = medir(s, 14 * S)
    local px, pw = x + w - 62 * S - sw - 34 * S, sw + 34 * S
    caber(TR(atual[5], atual[6]), x + lw + 24 * S, y + 39 * S, FRACO, 13.5 * S, px - x - lw - 36 * S)
    ret(px, y + 19 * S, pw, 28 * S, rgba(0, 0, 0, 0.35), 14 * S)
    borda(px, y + 19 * S, pw, 28 * S, rgba(255, 255, 255, 0.08), 14 * S, 1)
    bola(px + 14 * S, y + 33 * S, 4.5 * S, cor)
    escrever(s, px + 25 * S, y + 23.5 * S, TEXTO, 14 * S)
    local fx, fy = x + w - 33 * S, y + 33 * S
    local bf = suave("fechar", em_cima(fx - 14 * S, fy - 14 * S, 28 * S, 28 * S) and 1 or 0)
    ret(fx - 14 * S, fy - 14 * S, 28 * S, 28 * S, rgba(238, 94, 94, 0.75 * bf), 8 * S)
    linha(fx - 5 * S, fy - 5 * S, fx + 5 * S, fy + 5 * S, bf > 0.4 and BRANCO or FRACO, 2 * S)
    linha(fx + 5 * S, fy - 5 * S, fx - 5 * S, fy + 5 * S, bf > 0.4 and BRANCO or FRACO, 2 * S)
    if P.clicou and em_cima(fx - 14 * S, fy - 14 * S, 28 * S, 28 * S) then aberto = false end

    -- conteudo com rolagem
    V.x, V.y, V.w, V.h = x + lw + 1, y + 67 * S, w - lw - 2, h - 67 * S - 8 * S
    livre = false
    local rol = rolagem[aba] or 0
    local alt = alturas["aba_" .. aba] or 0
    local maxr = math.max(0, alt - V.h)
    local ra = rol_alvo[aba] or 0
    if P.roda ~= 0 and not atras and em_cima(V.x, V.y, V.w, V.h) then ra = ra - (P.roda > 0 and 1 or -1) * 90 * S end
    if not foco then
        if reframework:is_key_down(0x28) then ra = ra + 900 * S * dt elseif reframework:is_key_down(0x26) then ra = ra - 900 * S * dt end
    end
    local bx, bh = x + w - 11 * S, maxr > 0 and math.max(40 * S, V.h * V.h / alt) or 0
    if maxr > 0 then
        local topo = V.y + 6 * S
        local curso = V.h - 12 * S - bh
        livre = true
        if P.clicou and em_cima(bx - 8 * S, topo, 18 * S, V.h) then ativo = "rolagem" end
        livre = false
        if ativo == "rolagem" then ra = (P.y - topo - bh / 2) / curso * maxr; if not P.down then ativo = nil end end
        ra = math.max(0, math.min(maxr, ra))
        ret(bx, topo + curso * (rol / maxr), 5 * S, bh, rgba(255, 255, 255, ativo == "rolagem" and 0.35 or 0.16), 2.5 * S)
    else ra = 0 end
    rol_alvo[aba] = ra
    rol = rol + (ra - rol) * math.min(1, dt * 18)
    rolagem[aba] = math.max(0, math.min(maxr, rol))
    if D then D:push_clip_rect({ V.x, V.y }, { V.x + V.w, V.y + V.h }, true) end
    L.x, L.w, L.y = V.x + 22 * S, V.w - 48 * S, V.y + 16 * S - math.floor(rolagem[aba])
    local ini = L.y
    pcall(atual[4])
    alturas["aba_" .. aba] = L.y - ini + 20 * S
    if D then D:pop_clip_rect() end
    if pop and not atras then return end -- acabou de abrir: aparece no proximo quadro
    atras = false
    if pop then desenhar_popup() end
end

local function ponteiro()
    local x, y, k = P.x, P.y, math.max(1, S * 1.05)
    local function seta(o, cor)
        tri(x + o, y + o, x + o, y + 19 * k + o, x + 13.5 * k + o, y + 13.5 * k + o, cor)
    end
    tri(x - 1.5 * k, y - 3 * k, x - 1.5 * k, y + 22 * k, x + 16.5 * k, y + 15 * k, rgba(0, 0, 0, 0.85))
    seta(0, BRANCO)
end

---------------------------------------------------------------- quadro
local antes, esc_antes, t_ant = false, false, os.clock()
re.on_frame(function()
    quadro = quadro + 1
    local agora = reframework:is_key_down(0x79) -- F10
    if agora and not antes then
        aberto = not aberto
        P.x, P.y, cur_antes, foco, ativo = nil, nil, nil, nil, nil
        entrada = os.clock()
    end
    antes = agora
    if (quadro + 22) % 30 == 0 then -- v53: desencontrado das outras tarefas periodicas
        st = json.load_file("coop/status.json")
        pj = json.load_file("coop/ping.json")
        if st and st.n ~= st_n then st_n, st_em = st.n, os.clock() end
        if not nome_steam then ler_nome_steam(); aplicar_nome() end
    end
    local t = os.clock()
    dt, t_ant = math.min(0.1, t - t_ant), t
    if coop_menu_aberto and not aberto then soltar_ate = t + 0.15 end
    if not aberto and t < soltar_ate and (reframework:is_key_down(1) or reframework:is_key_down(0x1B)) then soltar_ate = t + 0.15 end
    coop_menu_aberto = aberto
    if not aberto then pop = nil; return end
    for _, c in ipairs(CORES_MENU) do if c[1] == op.cor then A = { c[2], c[3], c[4] } end end
    D = nil
    pcall(function() D = imgui.get_foreground_draw_list() end)
    local tela = imgui.get_display_size()
    ler_mouse(tela.x, tela.y)
    ler_teclado()
    local esc = reframework:is_key_down(0x1B)
    if esc and not esc_antes and t - entrada > 0.2 and not (coop_chat_capturando and coop_chat_capturando()) then if foco then foco = nil elseif pop then pop = nil else aberto = false end end
    esc_antes = esc
    local ok, e = pcall(janela, tela.x, tela.y)
    if not ok then pcall(function() log.info("[coop_menu] erro: " .. tostring(e)) end) end
    if not reframework:is_drawing_ui() then pcall(ponteiro) end
end)
