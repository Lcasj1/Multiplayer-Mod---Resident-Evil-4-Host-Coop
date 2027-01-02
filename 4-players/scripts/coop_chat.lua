-- coop_chat.lua (v119): chat de texto do RE4 Coop entre todos os jogadores da sessao, com 2 ou com 4, pela Steam ou por IP.
-- Abre com Y (da para trocar em F10 > Jogadores; F1 a F12 nao valem). Enter envia, Esc fecha, Ctrl+V cola.
-- Enquanto a caixa esta aberta o jogo nao recebe teclado nem mouse (coop_menu.lua olha coop_chat_ate). A trava vale 0,25 s e e renovada a cada
-- quadro: se este script parar, ela acaba sozinha.
-- A mensagem vai no pacote normal do jogo (campo ct), so enquanto ha mensagem nova: { { numero, texto }, ... }, repetida por 6 s em 1 de cada 3
-- pacotes. Sem mensagem, o pacote nao muda em nada. Nada do que se escreve e guardado em arquivo.
-- Dois jeitos de escrever:
--   1) o normal: as teclas sao lidas aqui, com a tabela de teclado do idioma escolhido no F10 (acentos com tecla morta).
--   2) Tab: a caixa de texto do REFramework recebe as letras do proprio Windows: qualquer teclado, e o digitador de chines (IME).
-- O texto que chega e so texto: sem comando, sem formato, cortado em 120 letras e sem caracteres de controle.

local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local MAX, REPETE, GUARDA, DURA = 120, 6, 30, 10 -- letras; segundos no pacote; mensagens guardadas na memoria; segundos na tela
local op = { ligado = true, tecla = 0x59 }

---------------------------------------------------------------- a tecla que abre
local NOMES = { [0x08] = "Backspace", [0x0D] = "Enter", [0x13] = "Pause", [0x21] = "Page Up", [0x22] = "Page Down", [0x23] = "End", [0x24] = "Home",
    [0x2E] = "Delete", [0x6A] = "Num *", [0x6B] = "Num +", [0x6D] = "Num -", [0x6E] = "Num .", [0x6F] = "Num /", [0xBC] = ",", [0xBE] = "." }
-- teclas que o RE4 ja usa de fabrica (letras, numeros, setas, Espaco, Tab, Shift, Ctrl e Alt), Esc e o Insert do REFramework
local DO_JOGO = {}
for c in ("WASDEQFRGVMPIZXC12345678"):gmatch(".") do DO_JOGO[c:byte()] = true end
for _, v in ipairs({ 0x09, 0x10, 0x11, 0x12, 0x14, 0x1B, 0x20, 0x25, 0x26, 0x27, 0x28, 0x2D, 0x5B, 0x5C, 0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5, 0xE5 }) do DO_JOGO[v] = true end
local function serve(v)
    if type(v) ~= "number" or v ~= math.floor(v) or v < 0x08 or v > 0xDF then return false end -- mouse fora
    return not (v >= 0x70 and v <= 0x87) and not DO_JOGO[v] -- F1 a F24 fora
end
local function nome_tecla(v)
    if NOMES[v] then return NOMES[v] end
    if v >= 0x30 and v <= 0x39 or v >= 0x41 and v <= 0x5A then return string.char(v) end
    if v >= 0x60 and v <= 0x69 then return "Num " .. (v - 0x60) end
    return string.format("0x%02X", v)
end
function coop_chat_tecla() return op.ligado and nome_tecla(op.tecla) or nil end
pcall(function()
    local c = json.load_file("coop/chat.json")
    if type(c) ~= "table" then return end
    if c.ligado ~= nil then op.ligado = c.ligado == true end
    if serve(c.tecla) then op.tecla = math.floor(c.tecla) end
end)
local function salvar() pcall(json.dump_file, "coop/chat.json", op) end

---------------------------------------------------------------- texto limpo: so letras validas, em no maximo max
local function limpo(s, max)
    if type(s) ~= "string" then return "" end
    local t, n, i, marcas, espaco = {}, 0, 1, 0, true
    while i <= #s and n < max do
        local ok, c = pcall(utf8.codepoint, s, i)
        if not ok or not c then i = i + 1 -- byte solto: um texto invalido estragaria o pacote inteiro
        else
            local l = utf8.char(c)
            i = i + #l
            local marca = c >= 0x300 and c <= 0x36F
            if c == 9 or c == 10 or c == 13 or c == 0xA0 or c == 0x3000 or c == 0x2028 or c == 0x2029 then c, l = 32, " " end
            if c < 32 or c >= 127 and c < 160 or c >= 0x200B and c <= 0x200F or c >= 0x202A and c <= 0x202E or c >= 0x2060 and c <= 0x206F
                or c == 0xFEFF or c >= 0xFFF0 and c <= 0xFFFF or c >= 0xE0000 or marca and marcas >= 1 or c == 32 and espaco then
                -- controle, invisivel, troca de direcao, pilha de acentos, espaco repetido
            else
                t[#t + 1] = l; n = n + 1
                espaco = c == 32
            end
            marcas = marca and marcas + 1 or 0
        end
    end
    return table.concat(t), n
end
local function letras(s) return utf8.len(s) or #s end
local function sem_a_ultima(s)
    local i = utf8.offset(s, -1)
    return i and s:sub(1, i - 1) or ""
end

---------------------------------------------------------------- teclados: { tecla, normal, com Shift, com AltGr }; "´" etc. com * = tecla morta
local function numeros(shift) -- os numeros com Shift, do 1 ao 0
    local t, i = {}, 0
    for _, c in utf8.codes(shift) do i = i + 1; t[0x30 + i % 10] = { tostring(i % 10), utf8.char(c) } end
    return t
end
local function com(t, extra) for k, v in pairs(extra) do t[k] = v end; return t end
local PONTO = { [0xBC] = { ",", ";" }, [0xBE] = { ".", ":" }, [0xBD] = { "-", "_" }, [0xE2] = { "<", ">" } }
local TECLADO = {
    en = com(numeros("!@#$%^&*()"), { [0xBA] = { ";", ":" }, [0xBB] = { "=", "+" }, [0xBC] = { ",", "<" }, [0xBD] = { "-", "_" }, [0xBE] = { ".", ">" }, [0xBF] = { "/", "?" },
        [0xC0] = { "`", "~" }, [0xDB] = { "[", "{" }, [0xDC] = { "\\", "|" }, [0xDD] = { "]", "}" }, [0xDE] = { "'", '"' }, [0xE2] = { "\\", "|" } }),
    pt = com(numeros("!@#$%*&*()"), { [0x36] = { "6", "*¨" }, [0xBA] = { "ç", "Ç" }, [0xBB] = { "=", "+" }, [0xBC] = { ",", "<" }, [0xBD] = { "-", "_" }, [0xBE] = { ".", ">" }, [0xBF] = { ";", ":" },
        [0xC0] = { "'", '"' }, [0xC1] = { "/", "?" }, [0xDB] = { "*´", "*`" }, [0xDC] = { "]", "}" }, [0xDD] = { "[", "{" }, [0xDE] = { "*~", "*^" }, [0xE2] = { "\\", "|" },
        [0x51] = { nil, nil, "/" }, [0x57] = { nil, nil, "?" } }),
    es = com(com(numeros('!"·$%&/()='), PONTO), { [0xBA] = { "*`", "*^", "[" }, [0xBB] = { "+", "*", "]" }, [0xBF] = { "ç", "Ç", "}" }, [0xC0] = { "ñ", "Ñ" }, [0xDB] = { "'", "?" },
        [0xDC] = { "º", "ª", "\\" }, [0xDD] = { "¡", "¿" }, [0xDE] = { "*´", "*¨", "{" }, [0x32] = { "2", '"', "@" }, [0x33] = { "3", "·", "#" }, [0x45] = { nil, nil, "€" } }),
    fr = { [0x31] = { "&", "1" }, [0x32] = { "é", "2" }, [0x33] = { '"', "3", "#" }, [0x34] = { "'", "4" }, [0x35] = { "(", "5" }, [0x36] = { "-", "6" }, [0x37] = { "è", "7" }, [0x38] = { "_", "8" },
        [0x39] = { "ç", "9" }, [0x30] = { "à", "0", "@" }, [0xBA] = { "$", "£" }, [0xBB] = { "=", "+" }, [0xBC] = { ",", "?" }, [0xBE] = { ";", "." }, [0xBF] = { ":", "/" }, [0xC0] = { "ù", "%" },
        [0xDB] = { ")", "°" }, [0xDC] = { "*", "µ" }, [0xDD] = { "*^", "*¨" }, [0xDE] = { "²" }, [0xDF] = { "!", "§" }, [0xE2] = { "<", ">" }, [0x45] = { nil, nil, "€" } },
    de = com(com(numeros('!"§$%&/()='), PONTO), { [0xBA] = { "ü", "Ü" }, [0xBB] = { "+", "*", "~" }, [0xBF] = { "#", "'" }, [0xC0] = { "ö", "Ö" }, [0xDB] = { "ß", "?", "\\" }, [0xDC] = { "*^", "°" },
        [0xDD] = { "*´", "*`" }, [0xDE] = { "ä", "Ä" }, [0x51] = { nil, nil, "@" }, [0x45] = { nil, nil, "€" } }),
    it = com(com(numeros('!"£$%&/()='), PONTO), { [0xBA] = { "è", "é", "[" }, [0xBB] = { "+", "*", "]" }, [0xBF] = { "ù", "§" }, [0xC0] = { "ò", "ç", "@" }, [0xDB] = { "'", "?" }, [0xDC] = { "\\", "|" },
        [0xDD] = { "ì", "^" }, [0xDE] = { "à", "°", "#" }, [0x45] = { nil, nil, "€" } }),
    ru = com(numeros('!"№;%:?*()'), { [0xBA] = { "ж", "Ж" }, [0xBB] = { "=", "+" }, [0xBC] = { "б", "Б" }, [0xBD] = { "-", "_" }, [0xBE] = { "ю", "Ю" }, [0xBF] = { ".", "," }, [0xC0] = { "ё", "Ё" },
        [0xDB] = { "х", "Х" }, [0xDC] = { "\\", "/" }, [0xDD] = { "ъ", "Ъ" }, [0xDE] = { "э", "Э" }, [0xE2] = { "\\", "/" } }),
}
do -- as letras do teclado russo, na ordem de A a Z
    local min, mai = "фисвуапршолдьтщзйкыегмцчня", "ФИСВУАПРШОЛДЬТЩЗЙКЫЕГМЦЧНЯ"
    for i = 1, 26 do TECLADO.ru[0x40 + i] = { min:sub(i * 2 - 1, i * 2), mai:sub(i * 2 - 1, i * 2) } end
end
local MORTAS = { ["´"] = "aáeéiíoóuúyýcćnńAÁEÉIÍOÓUÚYÝCĆNŃ", ["`"] = "aàeèiìoòuùAÀEÈIÌOÒUÙ", ["^"] = "aâeêiîoôuûAÂEÊIÎOÔUÛ", ["~"] = "aãoõnñAÃOÕNÑ", ["¨"] = "aäeëiïoöuüyÿAÄEËIÏOÖUÜ" }
local JUNTA = {}
for m, s in pairs(MORTAS) do
    local t, antes = {}, nil
    for _, c in utf8.codes(s) do c = utf8.char(c); if antes then t[antes] = c; antes = nil else antes = c end end
    JUNTA[m] = t
end
local TECLAS = { 0x20 } -- todas as que escrevem algo
for v = 0x30, 0x39 do TECLAS[#TECLAS + 1] = v end
for v = 0x41, 0x5A do TECLAS[#TECLAS + 1] = v end
for v = 0x60, 0x6F do TECLAS[#TECLAS + 1] = v end
for _, v in ipairs({ 0xBA, 0xBB, 0xBC, 0xBD, 0xBE, 0xBF, 0xC0, 0xC1, 0xC2, 0xDB, 0xDC, 0xDD, 0xDE, 0xDF, 0xE2 }) do TECLAS[#TECLAS + 1] = v end
local NUM = { [0x6A] = "*", [0x6B] = "+", [0x6D] = "-", [0x6E] = ".", [0x6F] = "/", [0xC2] = "." }

---------------------------------------------------------------- estado
local aberto, rascunho, morta = false, "", nil   -- a caixa; o que ja foi escrito; acento esperando a letra
local pronto, enviar_em, trava_ate = false, nil, 0
local nativo, prefixo, mudas, n_nat = false, "", 0, 0 -- a caixa do REFramework com o cursor (Tab)
local capt_ate = 0
local capturando = false                          -- F10: esperando a tecla nova
local antes, rep = {}, 0
local msgs, fila, numero = {}, {}, 0              -- na tela; indo no pacote; numero da ultima minha
local vistas, recebidas, vistos = {}, {}, {}
local dica, aviso, aviso_ate = 2, nil, 0
local quadro, st, st_em = 0, nil, -10
local minhas = {}                                 -- hora das ultimas que mandei
local agora = os.clock()
local QUATRO = function() return coop_outros ~= nil end

local function baixo(v) return reframework:is_key_down(v) == true end
local function apertou(v) local b = baixo(v); local r = b and not antes[v]; antes[v] = b; return r end
local function avisar(t, seg) aviso, aviso_ate = t, agora + (seg or 4) end

local CORES = { { 160, 118, 255 }, { 80, 200, 255 }, { 255, 190, 70 }, { 110, 225, 120 } }
local function cor_de(k) return coop_cor_jogador and coop_cor_jogador(k) or CORES[k] or CORES[1] end
local function nome_de(k)
    local n = nil
    if k == 0 then n = coop_meu_nome and #coop_meu_nome > 0 and coop_meu_nome or TR("Você", "You")
    elseif QUATRO() then n = coop_nome_de and coop_nome_de(k)
    else
        n = coop_nome_dele and #coop_nome_dele > 0 and coop_nome_dele or nil
        local r = coop_remoto or coop_chat_nm2
        if not n and r then n = r.nm end
        if type(n) ~= "string" or #n == 0 then n = TR("Parceiro", "Partner") end
    end
    return (limpo(tostring(n or "?"), 16))
end
local function guardar(k, texto)
    -- quem fala: 0 = eu. A cor e o nome ficam os da hora
    msgs[#msgs + 1] = { nome = nome_de(k), cor = cor_de(k == 0 and (QUATRO() and coop_eu_slot or 1) or k), t = texto, em = agora }
    while #msgs > GUARDA do table.remove(msgs, 1) end
end

---------------------------------------------------------------- mandar
local vez = 0
-- o que vai no pacote; tudo = na tela inicial, onde os pacotes sao 2 por segundo, vai em todos
function coop_chat_pacote(tudo)
    while fila[1] and os.clock() - fila[1].em > REPETE do table.remove(fila, 1) end
    if #fila == 0 then return nil end
    vez = vez + 1
    if not tudo and vez % 3 ~= 1 then return nil end
    local l = {}
    for i, f in ipairs(fila) do l[i] = { f.n, f.t } end
    return l
end
coop_extras = coop_extras or {}
coop_extras.ct = function() return coop_chat_pacote() end
-- devolve true se a caixa pode esvaziar
local function enviar(texto)
    texto = limpo(texto, MAX)
    texto = texto:gsub(" +$", "")
    if texto == "" then return true end
    while minhas[1] and agora - minhas[1] > 10 do table.remove(minhas, 1) end
    if #minhas >= 5 or minhas[#minhas] and agora - minhas[#minhas] < 0.7 then
        avisar(TR("Espere um instante para mandar outra.", "Wait a moment before sending another."))
        return false
    end
    local u = msgs.minha
    if u and u.t == texto and agora - u.em < 5 then avisar(TR("Você acabou de mandar isso.", "You just sent that.")); return true end
    numero = math.max(numero + 1, os.time())
    fila[#fila + 1] = { n = numero, t = texto, em = os.clock() }
    while #fila > 5 do table.remove(fila, 1) end
    minhas[#minhas + 1] = agora
    msgs.minha = { t = texto, em = agora }
    guardar(0, texto)
    dica = 0
    return true
end

---------------------------------------------------------------- receber
local function tratar(k, l)
    if not op.ligado or type(l) ~= "table" or #l == 0 or #l > 8 then return end
    local ult = l[#l]
    local maior = type(ult) == "table" and tonumber(ult[1]) or 0
    if vistas[k] and maior < vistas[k] - 5 then vistas[k] = nil end -- o relogio do PC dele voltou, ou e outra pessoa
    for _, m in ipairs(l) do
        local n = type(m) == "table" and tonumber(m[1])
        if n and n > (vistas[k] or 0) then
            vistas[k] = n
            local h = recebidas[k] or {}
            recebidas[k] = h
            while h[1] and agora - h[1] > 10 do table.remove(h, 1) end
            local t = limpo(m[2], MAX)
            if #h < 8 and t ~= "" then h[#h + 1] = agora; guardar(k, t) end
        end
    end
end
-- recado da tela inicial ou de um carregamento (posicao.lua): ali o jogador ainda nao conta como parceiro
function coop_chat_so(k, r)
    if type(r) ~= "table" or r.ct == nil then return end
    if not QUATRO() then coop_chat_nm2 = { nm = r.nm } end
    pcall(tratar, k, r.ct)
end
coop_ao_trocar_jogador = coop_ao_trocar_jogador or {}
table.insert(coop_ao_trocar_jogador, function(k) recebidas[k] = nil end)
local seq2 = nil
local function receber()
    if coop_novos then coop_novos(vistos, function(k, r) if r.ct ~= nil then tratar(k, r.ct) end end)
    elseif coop_ler_remoto then
        local r = coop_ler_remoto()
        if r and coop_remoto_seq ~= seq2 then seq2 = coop_remoto_seq; if r.ct ~= nil then tratar(2, r.ct) end end
    end
end

---------------------------------------------------------------- escrever
local function sessao()
    if agora - st_em > 1 or agora < st_em then
        st_em = agora
        local ok, s = pcall(json.load_file, "coop/status.json")
        st = ok and type(s) == "table" and s or nil
    end
    return st ~= nil and (st.modo == "hospedar" or st.modo == "entrar")
end
local function ha_alguem()
    if QUATRO() then
        for k = 1, coop_max_jog or 4 do local J = coop_jog and coop_jog[k]; if k ~= coop_eu_slot and J and (J.ligado or J.r) then return true end end
        return false
    end
    return coop_ler_remoto ~= nil and coop_ler_remoto() ~= nil or st ~= nil and st.d == "ok"
end
local function abrir()
    aberto, pronto, enviar_em, morta, nativo, prefixo, mudas, n_nat = true, false, nil, nil, false, "", 0, n_nat + 1
    antes = { [0x0D] = true, [0x1B] = true, [0x08] = true, [0x56] = true, [0x09] = true }
end
local function fechar()
    if nativo then rascunho = limpo(prefixo .. rascunho, MAX); nativo, prefixo = false, "" end
    aberto, morta, enviar_em = false, nil, nil
end
local function escrever_letra(c)
    if letras(rascunho) < MAX then rascunho = rascunho .. c end
end
local caps = false
local function letra(v, shift, altgr, tab)
    if NUM[v] then return NUM[v] end
    if v >= 0x60 and v <= 0x69 then return string.char(v - 0x30) end
    if v == 0x20 then return " " end
    local e = tab[v]
    local eh_letra = v >= 0x41 and v <= 0x5A
    if altgr then return e and e[3] or nil end
    if eh_letra and caps then shift = not shift end
    if e and (e[1] or e[2]) then return shift and (e[2] or "") or e[1] end
    if eh_letra then return string.char(shift and v or v + 32) end
end
local function digitar()
    local ctrl, shift, alt = baixo(0x11), baixo(0x10), baixo(0x12)
    local altgr = ctrl and alt
    local tab = TECLADO[coop_idioma] or TECLADO.en
    if ctrl and not alt then
        if apertou(0x56) then
            local ok, c = pcall(imgui.get_clipboard)
            if ok and type(c) == "string" then rascunho = limpo(rascunho .. c, MAX); morta = nil end
        end
        for _, v in ipairs(TECLAS) do antes[v] = baixo(v) end
    else
        for _, v in ipairs(TECLAS) do
            if apertou(v) then
                local c = letra(v, shift, altgr, tab)
                if c and #c > 1 and c:sub(1, 1) == "*" then -- acento: espera a letra
                    if morta then escrever_letra(morta) end
                    morta = c:sub(2)
                elseif c and c ~= "" then
                    if morta then
                        local j = JUNTA[morta] and JUNTA[morta][c]
                        if j then c = j elseif c == " " then c = morta else escrever_letra(morta) end
                        morta = nil
                    end
                    escrever_letra(c)
                end
            end
        end
    end
    if apertou(0x08) then
        rep = agora + 0.4
        if morta then morta = nil else rascunho = sem_a_ultima(rascunho) end
    elseif baixo(0x08) and agora > rep then rep = agora + 0.04; rascunho = sem_a_ultima(rascunho) end
end

---------------------------------------------------------------- desenho
local F = nil
pcall(function() F = imgui.load_font("coop_placa_sb.ttf", 16) end)
local function rgba(r, g, b, a) a = math.floor(math.max(0, math.min(1, a)) * 255 + 0.5); return (a << 24) | (math.floor(b) << 16) | (math.floor(g) << 8) | math.floor(r) end
local D, E = nil, 1
local function com_letra(s, tam, f)
    local fo = coop_fonte and coop_fonte(F, s) or F
    if fo then imgui.push_font(fo, tam) end
    local ok, a = pcall(f)
    if fo then imgui.pop_font() end
    return ok and a or nil
end
local function medir(s, tam) return s == "" and 0 or com_letra(s, tam, function() return imgui.calc_text_size(s).x end) or #s * tam * 0.5 end
local function escrever(s, x, y, tam, c, alfa)
    if s == "" then return end
    com_letra(s, tam, function()
        x, y = math.floor(x + 0.5), math.floor(y + 0.5)
        local sombra = rgba(0, 0, 0, 0.8 * alfa)
        if D then
            D:add_text({ x + 1, y + 1 }, sombra, s); D:add_text({ x, y }, rgba(c[1], c[2], c[3], alfa), s)
        else draw.text(s, x + 1, y + 1, sombra); draw.text(s, x, y, rgba(c[1], c[2], c[3], alfa)) end
    end)
end
local function ret(x, y, w, h, c, r) if D then D:add_rect_filled({ x, y }, { x + w, y + h }, c, r or 0, 0) else draw.filled_rect(x, y, w, h, c) end end
local BRANCO, CINZA, VERMELHO = { 238, 238, 244 }, { 176, 176, 192 }, { 255, 110, 100 }
local function clarear(c) return { c[1] + (255 - c[1]) * 0.3, c[2] + (255 - c[2]) * 0.3, c[3] + (255 - c[3]) * 0.3 } end

-- as linhas de uma mensagem nesta largura (refeitas so se a largura mudar)
local function linhas_de(m, larg, tam)
    if m.larg ~= larg then
        m.larg = larg
        m.w = medir(m.nome .. ": ", tam)
        m.l = coop_quebrar and coop_quebrar(m.t, larg, function(s) return medir(s, tam) end, m.w) or { m.t }
    end
    return m.l
end
local CX = "##coop_chat"
local function desenhar(W, H)
    D = nil
    pcall(function() D = imgui.get_background_draw_list() end)
    E = math.max(0.75, math.min(2.5, math.min(W / 1920, H / 1080)))
    local tam, alt = 17 * E, 23 * E
    local larg = math.floor(math.min(W * 0.36, 560 * E))
    local x, base = math.floor(22 * E), math.floor(H * 0.66)
    -- o minimapa do mod no mesmo canto: sobe, ou passa para o lado
    local m = coop_mapa_caixa
    if type(m) == "table" and agora - (m.em or -10) < 0.3 and m.x < x + larg then
        if m.y > H * 0.6 then base = math.min(base, math.floor(m.y - 10 * E))
        elseif m.y + m.t > base - 9 * alt then x = math.floor(m.x + m.t + 12 * E) end
    end
    local cx_h = 32 * E
    local y = base - cx_h - 6 * E
    -- quais aparecem: com a caixa aberta, as ultimas; fechada, so as novas
    local tudo, cabem, primeira = {}, aberto and 8 or 6, #msgs + 1
    for i = #msgs, 1, -1 do
        local g = msgs[i]
        if not aberto and agora - g.em > DURA then break end
        local l = linhas_de(g, larg, tam)
        if cabem < #l and i < #msgs then break end
        cabem, primeira = cabem - #l, i
    end
    for i = primeira, #msgs do tudo[#tudo + 1] = msgs[i] end
    local total = 0
    for _, g in ipairs(tudo) do total = total + #g.l end
    local tem_aviso = aviso and agora < aviso_ate
    if aberto then ret(x - 10 * E, y - total * alt - 8 * E, larg + 20 * E, base - (y - total * alt - 8 * E) + (22 + 6) * E, rgba(12, 12, 18, 0.72), 8 * E) end
    y = y - total * alt
    for _, g in ipairs(tudo) do
        local a = aberto and 1 or math.max(0, math.min(1, DURA - (agora - g.em)))
        for i, s in ipairs(g.l) do
            if i == 1 then
                escrever(g.nome .. ":", x, y, tam, clarear(g.cor), a)
                escrever(s, x + g.w, y, tam, BRANCO, a)
            else escrever(s, x, y, tam, BRANCO, a) end
            y = y + alt
        end
    end
    if not aberto then
        if tem_aviso then escrever(aviso, x, y + 4 * E, 15 * E, CINZA, math.min(1, aviso_ate - agora))
        elseif dica > 0 and #tudo > 0 and op.ligado then
            escrever("[" .. nome_tecla(op.tecla) .. "]" .. TR(" para responder", " to reply"), x, y + 2 * E, 14 * E, CINZA, math.min(1, DURA - (agora - msgs[#msgs].em)))
        end
        return
    end
    -- a caixa
    local cy = base - cx_h
    ret(x - 2 * E, cy, larg + 4 * E, cx_h, rgba(0, 0, 0, 0.5), 5 * E)
    if D then D:add_rect({ x - 2 * E, cy }, { x + larg + 2 * E, cy + cx_h }, nativo and rgba(96, 214, 128, 0.85) or rgba(160, 118, 255, 0.85), 5 * E, 0, 1.4 * E) end
    local tx, ty, util = x + 8 * E, cy + 6 * E, larg - 62 * E
    local antes_dele = nativo and prefixo or (rascunho .. (morta or ""))
    -- texto maior que a caixa: aparece o fim
    local ver = antes_dele
    local limite = nativo and util * 0.45 or util
    local pulo = letras(ver) - 90
    if pulo > 0 then ver = ver:sub(utf8.offset(ver, pulo + 1) or 1) end
    while ver ~= "" and medir(ver, tam) > limite do ver = ver:sub(utf8.offset(ver, 2) or #ver + 1) end
    local w = medir(ver, tam)
    escrever(ver, tx, ty, tam, BRANCO, 1)
    if not nativo and agora % 1 < 0.55 then ret(tx + w + 2 * E, cy + 7 * E, 1.6 * E, cx_h - 14 * E, rgba(255, 255, 255, 1)) end
    local n = letras(nativo and prefixo .. rascunho or rascunho)
    if n > MAX - 40 then
        local c = tostring(MAX - n)
        escrever(c, x + larg - 6 * E - medir(c, 14 * E), cy + 8 * E, 14 * E, n > MAX and VERMELHO or CINZA, 1)
    end
    local pe = tem_aviso and aviso or not ha_alguem() and TR("Ninguém conectado ainda.", "Nobody is connected yet.")
        or TR("Enter envia   Esc fecha", "Enter sends   Esc closes") .. (nativo and "" or "   " .. TR("Tab: acentos e teclado do Windows", "Tab: accents and Windows keyboard"))
    local pw = medir(pe, 13.5 * E)
    escrever(pe, x, base + 4 * E, 13.5 * E * math.min(1, larg / math.max(1, pw)), tem_aviso and { 240, 196, 92 } or CINZA, 1)
    return tx + w, cy, tam, util - w, cx_h
end

-- a caixa de texto do REFramework, sem fundo, por cima da nossa. So ganha o cursor com o Tab (o Lua nao consegue dar o cursor a ela)
local function caixa_nativa(x, y, tam, larg, alt)
    if not imgui.input_text or not imgui.begin_window then return end
    local ativo, texto = false, nil
    imgui.set_next_window_pos({ x - 12, y - 5 }, 1, { 0, 0 }) -- as folgas do ImGui: as letras caem no lugar das nossas
    imgui.set_next_window_size({ math.max(60, larg) + 16, alt + 16 }, 1)
    imgui.push_style_color(7, 0); imgui.push_style_color(8, 0); imgui.push_style_color(9, 0) -- fundo da caixa: nenhum
    local f = coop_fonte and coop_fonte(F, "中") or F
    if f then imgui.push_font(f, tam) end
    imgui.begin_window(CX, nil, 447) -- sem titulo, sem mudar de tamanho ou lugar, sem rolagem, sem fundo, sem guardar posicao
    local ok, e = pcall(function()
        imgui.set_next_item_width(math.max(60, larg))
        local _, t = imgui.input_text("##t" .. n_nat, nativo and rascunho or "", 0)
        texto, ativo = t, imgui.is_item_active() == true
    end)
    imgui.end_window()
    if f then imgui.pop_font() end
    imgui.pop_style_color(3)
    if not ok then return end
    if ativo and not nativo then nativo, prefixo, rascunho, morta, mudas = true, rascunho .. (morta or ""), "", nil, 0 -- acabou de ganhar o cursor
    elseif nativo and not ativo then rascunho = limpo(prefixo .. rascunho, MAX); nativo, prefixo, n_nat = false, "", n_nat + 1 end -- perdeu: volta ao jeito normal
    if nativo and type(texto) == "string" then
        if texto ~= rascunho then mudas = 0; rascunho = texto end
        -- as letras do Windows nao chegam (o jogo pode segurar): depois de 4 teclas sem nada, volta ao jeito normal
        for v = 0x41, 0x5A do if apertou(v) and not baixo(0x11) then mudas = mudas + 1 end end
        if mudas >= 4 and rascunho == "" then rascunho, nativo, prefixo, n_nat, mudas = prefixo, false, "", n_nat + 1, 0; for _, v in ipairs(TECLAS) do antes[v] = baixo(v) end end
    end
end

---------------------------------------------------------------- quadro
local chat_antes = true
local function passo()
    if apertou(0x14) then caps = not caps end
    receber()
    local t = baixo(op.tecla)
    if capturando then
        if not coop_menu_aberto or baixo(0x1B) then capturando, capt_ate = false, agora + 0.3
        elseif not capturando.solto then -- espera soltar tudo
            local algo = false
            for v = 0x08, 0xFE do if baixo(v) then algo = true end end
            capturando.solto = not algo
        else
            for v = 0x08, 0xFE do
                if baixo(v) then
                    if serve(v) then op.tecla, capturando = v, false; salvar() else capturando.ruim = agora + 4; capturando.solto = false end
                    break
                end
            end
        end
    end
    if not aberto and t and not chat_antes and op.ligado and not coop_menu_aberto and not capturando and agora > trava_ate
        and not (reframework.is_drawing_ui and reframework:is_drawing_ui()) and not baixo(0x11) and not baixo(0x12) and sessao() then
        abrir()
    end
    chat_antes = t
    if aberto and (coop_menu_aberto or not op.ligado) then fechar(); trava_ate = agora + 0.15 end
    if aberto then
        coop_chat_ate = agora + 0.25
        if not pronto then pronto = not t; for _, v in ipairs(TECLAS) do antes[v] = baixo(v) end -- a letra que abriu nao entra no texto
        elseif enviar_em then
            if quadro >= enviar_em then -- dois quadros depois do Enter, para a ultima letra digitada entrar
                local tudo = nativo and prefixo .. rascunho or rascunho
                nativo, prefixo = false, ""
                rascunho = enviar(tudo) and "" or limpo(tudo, MAX)
                fechar(); trava_ate = agora + 0.15
            end
        elseif apertou(0x1B) then nativo, prefixo, rascunho = false, "", ""; fechar(); trava_ate = agora + 0.15
        elseif apertou(0x0D) then
            if morta then escrever_letra(morta); morta = nil end
            enviar_em = quadro + 2
        elseif not nativo then digitar() end
    elseif agora < trava_ate then
        -- fechou: o jogo so volta a ouvir quando soltar as teclas, senao o Esc abria a pausa
        if baixo(0x1B) or baixo(0x0D) then trava_ate = agora + 0.15 end
        coop_chat_ate = trava_ate
    end
    if aberto or #msgs > 0 and agora - msgs[#msgs].em < DURA or aviso and agora < aviso_ate then
        local d = imgui.get_display_size()
        local x, y, tam, larg, alt = desenhar(d.x, d.y)
        if x and aberto then caixa_nativa(x, y, tam, larg, alt) end
    end
end
local erros = 0
re.on_frame(function()
    agora = os.clock()
    quadro = quadro + 1
    if erros >= 5 then return end
    local ok, e = pcall(passo)
    if not ok then
        erros = erros + 1
        aberto, nativo, enviar_em, capturando = false, false, nil, false
        pcall(function() log.info("[coop_chat] erro: " .. tostring(e)) end)
    end
end)

---------------------------------------------------------------- F10 > Jogadores
function coop_chat_menu(U)
    U.cartao("chat", TR("Chat de texto", "Text chat"), function()
        local m, v = U.chave("chat_on", TR("Conversar por texto", "Text chat with the others"), TR("Todos na sessão leem e escrevem sem sair do jogo.", "Everyone in the session reads and writes without leaving the game."), op.ligado)
        if m then op.ligado = v; salvar() end
        if not op.ligado then capturando = false; return end
        if capturando then
            U.info(capturando.ruim and agora < capturando.ruim and TR("O jogo ou o mod já usa essa tecla. Escolha outra.", "The game or the mod already uses that key. Pick another one.")
                or TR("Aperte a tecla nova. Esc cancela.", "Press the new key. Esc cancels."), U.AMARELO)
        elseif U.botoes({ { "chat_tecla", TR("Tecla do chat: ", "Chat key: ") .. nome_tecla(op.tecla) .. "   (" .. TR("trocar", "change") .. ")" } }) then capturando = { solto = false } end
        U.info(TR("Enter envia e Esc fecha. Tab usa o teclado do Windows, com todos os acentos. Ctrl+V cola.", "Enter sends and Esc closes. Tab uses the Windows keyboard, with every accent. Ctrl+V pastes."))
    end)
end
function coop_chat_capturando() return capturando ~= false or os.clock() < capt_ate end -- o Esc cancela a troca da tecla, e nao fecha o F10

local IDI = {
["Text chat"] = { "Chat de texto", "Chat textuel", "Textchat", "Chat di testo", "Текстовый чат" },
["Text chat with the others"] = { "Conversar por texto", "Discuter par écrit", "Mit den anderen schreiben", "Scrivi agli altri", "Переписка с остальными" },
["Everyone in the session reads and writes without leaving the game."] = { "Todos en la sesión leen y escriben sin salir del juego.", "Tout le monde dans la session lit et écrit sans quitter le jeu.", "Alle in der Sitzung lesen und schreiben, ohne das Spiel zu verlassen.", "Tutti nella sessione leggono e scrivono senza uscire dal gioco.", "Все в сессии читают и пишут, не выходя из игры." },
["Chat key: "] = { "Tecla del chat: ", "Touche du chat : ", "Chat-Taste: ", "Tasto della chat: ", "Клавиша чата: " },
["change"] = { "cambiar", "changer", "ändern", "cambia", "сменить" },
["Press the new key. Esc cancels."] = { "Pulsa la tecla nueva. Esc cancela.", "Appuyez sur la nouvelle touche. Échap annule.", "Drücke die neue Taste. Esc bricht ab.", "Premi il nuovo tasto. Esc annulla.", "Нажмите новую клавишу. Esc отменяет." },
["The game or the mod already uses that key. Pick another one."] = { "El juego o el mod ya usa esa tecla. Elige otra.", "Le jeu ou le mod utilise déjà cette touche. Choisissez-en une autre.", "Das Spiel oder die Mod nutzt diese Taste schon. Wähle eine andere.", "Il gioco o la mod usa già quel tasto. Scegline un altro.", "Эта клавиша уже занята игрой или модом. Выберите другую." },
["Enter sends and Esc closes. Tab uses the Windows keyboard, with every accent. Ctrl+V pastes."] = { "Enter envía y Esc cierra. Tab usa el teclado de Windows, con todos los acentos. Ctrl+V pega.", "Entrée envoie et Échap ferme. Tab utilise le clavier Windows, avec tous les accents. Ctrl+V colle.", "Enter sendet, Esc schließt. Tab nutzt die Windows-Tastatur mit allen Zeichen. Strg+V fügt ein.", "Invio manda ed Esc chiude. Tab usa la tastiera di Windows, con tutti gli accenti. Ctrl+V incolla.", "Enter отправляет, Esc закрывает. Tab включает раскладку Windows. Ctrl+V вставляет." },
["Enter sends   Esc closes"] = { "Enter envía   Esc cierra", "Entrée envoie   Échap ferme", "Enter sendet   Esc schließt", "Invio manda   Esc chiude", "Enter отправить   Esc закрыть" },
["Tab: accents and Windows keyboard"] = { "Tab: acentos y teclado de Windows", "Tab : accents et clavier Windows", "Tab: Windows-Tastatur", "Tab: accenti e tastiera di Windows", "Tab: раскладка Windows" },
["Nobody is connected yet."] = { "Aún no hay nadie conectado.", "Personne n'est encore connecté.", "Noch niemand verbunden.", "Ancora nessuno connesso.", "Пока никто не подключён." },
["Wait a moment before sending another."] = { "Espera un momento para enviar otro.", "Attendez un instant avant d'en envoyer un autre.", "Warte kurz bis zur nächsten Nachricht.", "Aspetta un attimo prima di mandarne un altro.", "Подождите немного перед следующим сообщением." },
["You just sent that."] = { "Acabas de enviar eso.", "Vous venez d'envoyer cela.", "Das hast du gerade gesendet.", "L'hai appena mandato.", "Вы только что это отправили." },
[" to reply"] = { " para responder", " pour répondre", " zum Antworten", " per rispondere", " чтобы ответить" },
["Opens the text chat"] = { "Abre el chat de texto", "Ouvre le chat textuel", "Öffnet den Textchat", "Apre la chat di testo", "Открывает текстовый чат" },
}
re.on_frame(function()
    if not IDI or type(coop_idiomas_txt) ~= "table" then return end
    for k, v in pairs(IDI) do if not coop_idiomas_txt[k] then coop_idiomas_txt[k] = v end end
    IDI = nil
end)
