-- RE4 Coop: itens aleatorios (v106, opcao de quem hospeda, desligada de fabrica).
-- 1) Itens soltos e guardados no mapa: municao, polvora e recursos, ervas, sprays, granadas, facas pequenas, ovos e dinheiro mudam
--    de tipo e de quantidade. As ervas amarelas (vida maxima) mudam de lugar.
--    v109: cerca de metade das ervas de antes (verde, vermelha e amarela), menos spray, e bem menos cura caindo de caixas e inimigos.
-- 2) Tesouros e pedras preciosas trocam de lugar entre si, dentro da mesma regiao: nenhum se perde.
-- 3) O que cai de caixas e de inimigos: parte vira outra coisa, e as vezes cai algo onde nao ia cair nada (pelo coop_partilha.lua).
-- NAO mudam: chaves e itens da historia, itens dos pedidos do mercador, armas (tem opcao propria), pecas, maletas, mapas, faca, colete,
-- tudo o que o jogo so mostra com alguma condicao, e os 4 pontos onde o jogo ja poe uma arma (v107; os outros 26 das armas da v106 agora entram aqui).
--
-- O host sorteia UM numero (semente), que vai no pacote (campo ia = { versao, ligado, semente }): os dois tem o mesmo item no mesmo
-- lugar. Troca do mesmo jeito que as armas: o numero do item no registro do ponto (DropItemContext._SaveCur) e no objeto da cena
-- antes de ele nascer (DropItem.awake). Pegar, guardar e salvar sao do proprio jogo.
-- Lido nos arquivos do jogo em 24/12/2026: os pontos desta lista nao tem condicao nenhuma da historia.
local VERSAO = 3 -- (v107: mais 26 pontos; v109: menos cura) muda quando a conta ou a lista mudar: os dois precisam ter a mesma
local ARQ, COPIA = "coop/itens_aleatorios.json", "coop/itens_aleatorios_copia.json"
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end

-- numero do ponto (ContextID), item e quantidade que o jogo poe ali
local GASTAR = {
    { -- vila: 116
        "400300C1:112803200:3 400300CC:114400000:1 400300CF:112800000:10 400300D1:114400000:1 400300D2:114401600:1 400300D3:114403200:1 400300D4:277075456:1 400300D7:277075456:1 400300DB:112800000:10",
        "400300E7:277075456:1 400300EB:112800000:10 40030101:276438656:1 40030102:112804800:5 40030103:114403200:1 40030105:277078656:1 40030106:112804800:5 4003010A:277075456:1 4003010B:124000000:1000",
        "4003010D:114401600:1 40030110:112800000:10 40030118:114416000:1 4003011E:112800000:7 40030122:277080256:1 40030123:112800000:10 40030124:277078656:1 40030125:277075456:1 40030126:112800000:10",
        "4003012A:277075456:1 4003012D:114403200:1 40030130:112800000:10 40030133:277075456:1 40030134:112800000:20 4003013B:114400000:1 4003013C:114401600:1 4003013F:114416000:1 40030141:112803200:3",
        "40030143:117606400:1 4003014A:277078656:1 4003014D:117600000:3 4003015F:112800000:10 40030160:117601600:1 40030162:114403200:1 4003016C:277075456:1 40030182:277081856:1 4003018E:277080256:1",
        "4003018F:277080256:1 40030190:277081856:1 40030194:114400000:1 40030198:114400000:1 40030199:114401600:1 4003019A:112800000:24 4003019B:114401600:1 4003019C:114400000:1 4003019D:112800000:12",
        "400301A4:114403200:1 400301A5:112808000:5 400301A6:117603200:5 400301A7:112800000:15 400301A9:112806400:30 400301AA:114400000:1 400301B2:112800000:25 400301B3:117600000:5 400301B4:276438656:1",
        "400301B5:117606400:1 400301B6:124000000:200 400301B7:117600000:2 400301B8:112800000:8 400301B9:124000000:150 400301BA:114400000:1 400301BD:276438656:1 400301BE:112804800:4 400301C3:114401600:1",
        "400301C5:117601600:1 400301C7:112800000:4 400301C8:117606400:1 400301CA:114400000:1 400301CB:276438656:1 400301CE:277080256:1 400301CF:112804800:2 400301D5:112803200:3 400301D6:117606400:1",
        "400301D7:117600000:3 400301D9:112804800:3 400301E7:112800000:5 400301E8:117600000:3 400301E9:112803200:3 40044121:277075456:1 4004413F:277078656:1 40064006:277078656:1 400880BD:117606400:1",
        "400880BE:117601600:1 400880C0:112804800:5 400880C1:112803200:3 400880C2:112800000:30 400880C3:114400000:1 400880C4:277078656:1 400880C6:114401600:1 400880C7:112800000:16 400880C9:114416000:1",
        "400880CA:112800000:10 400880CB:112806400:30 400880CC:114400000:1 400880CD:112803200:3 400880CE:112804800:4 400880CF:114403200:1 400880DC:112803200:3 400880DD:112800000:10 400880DE:277078656:1",
        "400880DF:117600000:5 400B400A:276438656:1 4014C004:277075456:1 4014C005:112800000:20 4014C006:276438656:1 4014C007:117601600:1 4014C008:114400000:1 4014C009:117600000:10",
    },
    { -- castelo: 82
        "4002C10B:117606400:1 4002C10D:117600000:5 4002C117:112804800:5 4002C125:112800000:10 4002C130:277078656:1 4002C134:112806400:30 4002C135:117600000:5 4002C13D:112800000:10 4002C143:114400000:1",
        "4002C144:114401600:1 4002C145:277075456:1 4002C14A:117600000:5 4002C150:114403200:1 4002C151:112800000:8 4002C152:114401600:1 4002C153:114400000:1 4002C155:117600000:5 4002C156:112800000:8",
        "4002C157:112800000:10 4002C15A:117601600:1 4002C15C:114403200:1 4002C15F:112800000:10 4002C161:112803200:3 4002C168:114401600:1 4002C169:114401600:1 4002C16A:114400000:1 4002C171:117600000:5",
        "4002C172:117601600:1 4002C173:117600000:5 4002C187:114416000:1 4002C18B:276440256:1 4002C199:112808000:2 4002C19A:112808000:4 4002C19C:117603200:4 4002C1A1:114416000:1 4002C1A3:117600000:10",
        "4002C1A4:112804800:5 4002C1A7:117601600:1 4002C1AA:277081856:1 4002C1AF:114401600:1 4002C1B2:114400000:1 4002C1B4:117606400:1 4002C1B5:117600000:5 4002C1B6:277078656:1 4002C1B8:114400000:1",
        "4002C1BD:114400000:1 4002C1C5:114403200:1 4002C1C6:114403200:1 4002C1C7:114400000:1 4002C1C8:117601600:1 4002C1E0:277081856:1 4002C1E1:112803200:3 40044125:277075456:1 40044130:114400000:1",
        "4004413C:114400000:1 400880AD:277075456:1 400880AE:112800000:15 400880AF:114401600:1 400880B5:112800000:30 400880B6:112806400:30 400880BB:117600000:5 400880D6:114403200:1 4008C078:114400000:1",
        "400E4002:114401600:1 400E4004:112800000:15 400E4006:114400000:1 400E4008:277078656:1 400E400C:277078656:1 400E400D:112803200:3 400E4017:114403200:1 400E401B:114416000:1 400F403F:114400000:1",
        "400F4040:114401600:1 40110015:114400000:1 4011001B:276440256:1 40134004:114400000:1 40134005:112803200:3 40134006:114416000:1 4013400F:117600000:5 40134011:112800000:10 40134013:112800000:10",
        "40134014:276440256:1",
    },
    { -- ilha: 76
        "4004411E:277078656:1 40044128:112804800:5 40044129:117600000:4 4004412A:117601600:1 40044137:117600000:5 40044138:117600000:5 40044139:114416000:1 40044141:112806400:30 4004414F:117600000:3",
        "40044159:117600000:3 4008803E:117600000:4 4008803F:117600000:3 40088040:114401600:1 40088041:114400000:1 40088042:112803200:3 40088047:112804800:5 40088048:112804800:5 4008804C:117600000:5",
        "4008804E:124000000:500 40088053:277075456:1 40088054:114403200:1 4008805D:112800000:10 40088062:114401600:1 40088065:114403200:1 4008806C:112800000:9 4008806D:277075456:1 4008806F:112800000:10",
        "40088070:114400000:1 40088071:112804800:5 40088085:114400000:1 40088090:114403200:1 40088091:114416000:1 40088097:112804800:5 4008809B:112803200:3 4008809E:112800000:15 4008809F:114401600:1",
        "400880A2:277075456:1 4008C026:277078656:1 4008C027:277075456:1 4008C02B:112806400:30 4008C02F:112804800:5 4008C034:117600000:4 4008C035:112806400:30 4008C03C:277077056:1 4008C04E:112806400:30",
        "4008C056:112803200:3 4008C057:117600000:4 4008C058:112804800:10 4008C05A:114403200:1 4008C05C:112804800:4 4008C05E:117600000:2 4008C077:114416000:1 400DC007:112800000:10 400DC008:114400000:1",
        "400DC009:117600000:5 400DC00C:112804800:8 400DC00D:114403200:1 400DC011:114400000:1 400F4007:112800000:10 400F4020:112800000:15 400F4023:114416000:1 400F4024:117600000:5 400F4029:112804800:4",
        "400F402C:117606400:1 400F4032:114400000:1 400F4035:117600000:5 400F4036:114400000:1 400F4037:114401600:1 400F403C:114401600:1 40110005:114400000:1 40110009:114400000:1 4011000B:114401600:1",
        "4011000E:114403200:1 4011001D:276440256:1 4012C003:117600000:5 4012C007:112800000:10",
    },
}
local TESOURO = {
    { -- vila: 41
        "400300ED:120830400 4003010E:120835200 4003010F:120833600 40030114:120830400 40030116:120833600 4003012F:120864000 40030145:120830400 40030146:120814400 40030152:120844800",
        "40030163:120814400 40030164:120816000 40030166:120809600 40030167:120846400 40030171:120830400 40030177:120830400 40030178:120864000 4003017A:120835200 40030180:120840000",
        "40030186:120838400 400301A1:120830400 400301BC:120864000 400301BF:120833600 400301C0:120812800 400301CD:120864000 400301D0:120864000 400301D1:120801600 400301D2:120803200",
        "400301D3:120801600 400301D4:120803200 400301DB:120833600 400301DC:120800000 400301DD:120838400 400301DE:120832000 400301DF:120817600 400301E2:120800000 400301E3:120830400",
        "40044136:120835200 4004413E:120800000 40044151:120857600 400880D1:120812800 400880DA:120832000",
    },
    { -- castelo: 39
        "4002C0FA:120846400 4002C0FD:120825600 4002C100:120819200 4002C111:120809600 4002C112:120832000 4002C113:120830400 4002C11F:120827200 4002C121:120838400 4002C127:120830400",
        "4002C12A:120851200 4002C12F:120857600 4002C14E:120830400 4002C175:120835200 4002C176:120822400 4002C177:120840000 4002C178:120838400 4002C179:120822400 4002C18D:120848000",
        "4002C18F:120851200 4002C190:120832000 4002C192:120833600 4002C196:120825600 4002C1BB:120824000 4002C1C3:120800000 4002C1C4:120835200 4002C1CA:120833600 4002C1CC:120800000",
        "4002C1CD:120838400 4002C1D2:120835200 4002C1D5:120800000 4002C1D6:120832000 4002C1D9:120835200 4002C1DB:120840000 40044144:120800000 40044145:120820800 40044152:120841600",
        "400880DB:120833600 4008C066:120824000 40134010:120835200",
    },
    { -- ilha: 24
        "40044131:120820800 40044132:120832000 4004413D:120843200 40044140:120864000 40044146:120832000 40044147:120800000 4004414A:120830400 4004414B:120800000 4004414D:120857600",
        "4004414E:120800000 40044153:120857600 4008804B:120864000 40088056:120864000 400880A0:120828800 4008C039:120849600 4008C043:120864000 4008C044:120838400 4008C045:120841600",
        "4008C05F:120819200 4008C060:120849600 4008C063:120864000 4008C06B:120816000 4008C071:120843200 40108002:120857600",
    },
}
local AMARELA = 114403200
-- item, peso em cada regiao (vila, castelo, ilha), quantidades. Nunca mais do que o jogo deixa empilhar
local TABELA = {
    { 112800000, { 15, 15, 18 }, { 12, 15, 18, 20, 25 } }, -- pistola
    { 112803200, { 9, 10, 14 }, { 4, 5, 6, 8 } },            -- escopeta
    { 112804800, { 9, 10, 15 }, { 4, 5, 6, 8 } },           -- rifle
    { 112806400, { 8, 8, 12 }, { 30, 40, 50 } },            -- metralhadora
    { 112801600, { 3, 5, 6 }, { 2, 3, 4 } },               -- magnum
    { 112808000, { 3, 3, 3 }, { 4, 5, 6 } },               -- virotes
    { 114400000, { 6, 10, 8 }, { 1 } }, { 114401600, { 4, 5, 5 }, { 1 } }, { 114416000, { 3, 5, 5 }, { 1 } }, -- erva verde, vermelha, spray
    { 117600000, { 8, 8, 8 }, { 5, 6, 8, 10 } },           -- polvora
    { 117601600, { 5, 5, 4 }, { 1 } }, { 117606400, { 5, 5, 4 }, { 1 } }, -- recursos
    { 277075456, { 6, 6, 6 }, { 1 } }, { 277078656, { 4, 4, 4 }, { 1 } }, { 277077056, { 2, 3, 4 }, { 1 } }, -- granada, atordoante, pesada
    { 276438656, { 3, 2, 1 }, { 1 } }, { 276440256, { 1, 2, 3 }, { 1 } }, -- facas pequenas
    { 277080256, { 1, 1, 1 }, { 1 } }, { 277081856, { 1, 1, 1 }, { 1 } }, -- ovos
    { 124000000, { 5, 5, 5 }, { 500, 800, 1000, 1500, 2000 } }, -- dinheiro
}
-- os pesos de cura da v106 a v108: so para reconhecer (e trocar) o que uma campanha ja comecada ainda tem no chao
local CURA_ANTES = { [114400000] = { 13, 29, 19 }, [114401600] = { 8, 14, 12 }, [114416000] = { 4, 8, 8 } }
-- cura que cai de caixas e inimigos (a que cai tem outro numero: o do mapa + 160)
local CURA = { [114400000] = true, [114401600] = true, [114416000] = true, [114400160] = true, [114401760] = true, [114416160] = true }
-- o que pode sair no lugar do que ia cair de uma caixa ou de um inimigo. Municao nao entra: a que o jogo sorteia e sempre de uma arma
-- que voces tem, e uma sorteada aqui podia nao servir para ninguem. Facas tambem nao: o coop_partilha deixa uma para cada um
local CAEM = {
    { 114400000, 4, { 1 } }, { 114401600, 2, { 1 } }, { 114416000, 1, { 1 } }, { 117600000, 16, { 3, 4, 5, 6 } }, { 117601600, 7, { 1 } }, { 117606400, 9, { 1 } },
    { 277075456, 9, { 1 } }, { 277078656, 9, { 1 } }, { 277077056, 3, { 1 } }, { 277081856, 2, { 1 } },
    { 124000000, 12, { 200, 350, 500, 750, 1000 } },
}
local MUNICAO = { [112800000] = 50, [112801600] = 10, [112803200] = 15, [112804800] = 15, [112806400] = 120, [112808000] = 10 } -- e o maximo por pilha
local GASTAVEL = { [AMARELA] = true, [117603200] = true, [114400160] = true, [114401760] = true } -- (as duas ultimas: ervas que caem)
for _, t in ipairs(TABELA) do GASTAVEL[t[1]] = true end
local PONTOS, PONTO, REGIAO, REG_T = {}, {}, { {}, {}, {} }, { {}, {}, {} } -- PONTOS[i] = { codigo, item, quantidade, tesouro? }
for tes, lista in ipairs({ GASTAR, TESOURO }) do
    for r, linhas_r in ipairs(lista) do
        for _, l in ipairs(linhas_r) do
            for c, id, n in l:gmatch("(%x+):(%d+):?(%d*)") do
                local i = #PONTOS + 1
                PONTOS[i] = { tonumber(c, 16), tonumber(id), tonumber(n) or 1, tes == 2 }
                PONTO[PONTOS[i][1]] = i
                local g = tes == 2 and REG_T[r] or REGIAO[r]
                g[#g + 1] = i
            end
        end
    end
end

-- ===== a conta (nada do jogo aqui dentro: da o mesmo resultado nos dois PCs) =====
local function numero(s)
    local h = 2166136261
    for i = 1, #s do h = ((h ~ s:byte(i)) * 16777619) & 0xFFFFFFFF end
    h = ((h ~ (h >> 15)) * 2246822519) & 0xFFFFFFFF
    h = ((h ~ (h >> 13)) * 3266489917) & 0xFFFFFFFF
    return h ~ (h >> 16)
end
local function dado(n, ...) return numero(table.concat({ ... }, "|")) % n + 1 end
local function por_peso(lista, peso, d) -- peso(t) = numero; d(n) = dado de 1 a n
    local soma = 0
    for _, t in ipairs(lista) do soma = soma + peso(t) end
    local x = d(soma)
    for _, t in ipairs(lista) do x = x - peso(t); if x <= 0 then return t end end
end
local feitos, feitos2 = {}, {}
-- lista: ponto -> { item, quantidade }. antes = true: a conta da v107 e da v108 (versao 2), com mais cura
local function sorteio(semente, antes)
    semente = math.floor(semente)
    local guardados = antes and feitos2 or feitos
    if guardados[semente] then return guardados[semente] end
    local r = {}
    local function peso(t, g) return antes and CURA_ANTES[t[1]] and CURA_ANTES[t[1]][g] or t[2][g] end
    for g, pts in ipairs(REGIAO) do
        -- a sacola: cada tipo entra na proporcao do peso (o total de municao e de cura quase nao depende da sorte), e embaralha
        local livres, amarelas = {}, 0
        for _, i in ipairs(pts) do
            if not (coop_armas_ponto and coop_armas_ponto(PONTOS[i][1])) then
                livres[#livres + 1] = i
                if PONTOS[i][2] == AMARELA then amarelas = amarelas + 1 end
            end
        end
        if not antes then amarelas = (amarelas + 1) // 2 end -- v109: metade das amarelas
        local saco, n, soma = {}, #livres - amarelas, 0
        for _, t in ipairs(TABELA) do soma = soma + peso(t, g) end
        for _ = 1, amarelas do saco[#saco + 1] = { AMARELA, { 1 } } end
        for _, t in ipairs(TABELA) do for _ = 1, n * peso(t, g) // soma do saco[#saco + 1] = { t[1], t[3] } end end
        while #saco < #livres do
            local t = por_peso(TABELA, function(t) return peso(t, g) end, function(k) return dado(k, semente, "resto", g, #saco) end)
            saco[#saco + 1] = { t[1], t[3] }
        end
        for i = #saco, 2, -1 do
            local k = dado(i, semente, "saco", g, i)
            saco[i], saco[k] = saco[k], saco[i]
        end
        -- ninguem fica com o item que o jogo ja punha ali: troca com outro ponto que aceite
        for i = 1, #livres do
            if saco[i][1] == PONTOS[livres[i]][2] then
                local de = dado(#livres, semente, "outro", g, i)
                for v = 0, #livres - 1 do
                    local k = (de + v - 1) % #livres + 1
                    if k ~= i and saco[k][1] ~= PONTOS[livres[i]][2] and saco[i][1] ~= PONTOS[livres[k]][2] then saco[i], saco[k] = saco[k], saco[i]; break end
                end
            end
        end
        for i, p in ipairs(livres) do r[p] = { saco[i][1], saco[i][2][dado(#saco[i][2], semente, "qtd", p)] } end
    end
    -- v107: os 26 pontos que eram das armas, num sorteio a parte: os outros continuam com o item que a campanha ja tinha
    for g, pts in ipairs(REGIAO) do
        for _, i in ipairs(pts) do
            local c = PONTOS[i][1]
            if coop_armas_ponto and coop_armas_ponto(c) and not coop_armas_natural(c) then
                local t = por_peso(TABELA, function(t) return t[1] == PONTOS[i][2] and 0 or peso(t, g) end, function(k) return dado(k, semente, "ex-arma", c) end)
                r[i] = { t[1], t[3][dado(#t[3], semente, "ex-arma-qtd", c)] }
            end
        end
    end
    for g, pts in ipairs(REG_T) do
        local l = {}
        for i, p in ipairs(pts) do l[i] = PONTOS[p][2] end
        for i = #l, 2, -1 do
            local k = dado(i, semente, "tesouro", g, i)
            l[i], l[k] = l[k], l[i]
        end
        for i, p in ipairs(pts) do r[p] = { l[i], 1 } end
    end
    guardados[semente] = r
    return r
end
-- o que cai: id e quantidade novos, ou nil para deixar o do jogo
local function cair(semente, fonte, ordem, id, qtd)
    local function d(n, q) return dado(n, semente, "cai", fonte, ordem, q) end
    local function outro()
        -- v109: uma cura nunca vira outra cura
        local t = por_peso(CAEM, function(t) return (t[1] == id or t[1] + 160 == id or (CURA[id] and CURA[t[1]])) and 0 or t[2] end, function(k) return d(k, "qual") end)
        return t[1], t[3][d(#t[3], "qtd")]
    end
    if not id then if d(100, "nada") <= 15 then return outro() end; return nil end
    if id == AMARELA or not GASTAVEL[id] then return nil end
    if MUNICAO[id] then
        if d(100, "troca") <= 30 then return outro() end
        return id, math.max(qtd, math.min(MUNICAO[id], math.ceil(qtd * 1.25))) -- mais inimigos fortes, mais municao
    end
    if d(100, "troca") <= (CURA[id] and 70 or 55) then return outro() end
    return nil
end

-- ===== o que esta ligado, e a semente de cada campanha =====
local dados = { ligado = false, saves = {} } -- saves: guid -> { s = semente, on = valendo, a = sementes de antes }
pcall(function()
    local d = json.load_file(ARQ) or json.load_file(COPIA)
    if type(d) ~= "table" then return end
    dados.ligado = d.ligado == true
    for g, s in pairs(type(d.saves) == "table" and d.saves or {}) do
        if type(s) == "table" and type(s.s) == "number" and s.s > 0 then
            local a = {}
            for _, x in ipairs(type(s.a) == "table" and s.a or {}) do if type(x) == "number" and #a < 4 then a[#a + 1] = math.floor(x) end end
            dados.saves[g] = { s = math.floor(s.s), on = s.on == true, a = a }
        end
    end
end)
local function salvar() pcall(json.dump_file, ARQ, dados); pcall(json.dump_file, COPIA, dados) end
local linhas = {}
pcall(function() local v = json.load_file("coop/itens_aleatorios_log.json"); if type(v) == "table" and #v > 3 then json.dump_file("coop/itens_aleatorios_log_antes.json", v) end end)
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 300 then table.remove(linhas, 41) end
    if coop_log_gravar then coop_log_gravar("coop/itens_aleatorios_log.json", linhas) end
end
local quadro, erros, pausado = 0, 0, false
local campanha, ativo = nil, nil       -- guid aberto; semente valendo nele, ou nil (itens do jogo)
local trocados, caidos, dito = 0, 0, 0
local aviso, aviso_ate = nil, 0
local function erro(onde, e)
    erros = erros + 1
    if erros <= 8 then L("erro em " .. onde .. ": " .. tostring(e):sub(1, 200)) end
    if erros >= 8 and not pausado then pausado = true; L("parei: erros demais nesta sessao. O que ja foi trocado fica como esta.") end
end
local modo, modo_em = "parado", -10
local function sessao()
    if os.clock() - modo_em > 2 then
        modo_em = os.clock()
        pcall(function() modo = (json.load_file("coop/status.json") or {}).modo or "parado" end)
    end
    return modo
end
-- { v = versao, on = 1, 0 ou -1 (sem campanha aberta), s = semente } do parceiro; false = versao sem isto; nil = sem sinal
local function dele()
    local r = coop_ler_remoto and coop_ler_remoto()
    -- o primeiro pacote depois de abrir o mod e o que ficou no disco da ultima sessao: so vale a partir do segundo
    if not r or not coop_remoto_chegou or (coop_remoto_seq or 2) < 2 or os.clock() - coop_remoto_chegou > 3 then return nil end
    if type(r.ia) ~= "table" then return false end
    return { v = tonumber(r.ia[1]), on = tonumber(r.ia[2]) or -1, s = math.floor(tonumber(r.ia[3]) or 0) }
end
coop_extras = coop_extras or {}
coop_extras.ia = function() return { VERSAO, not campanha and -1 or ativo and not pausado and 1 or 0, ativo or 0 } end

-- ===== os pontos no jogo =====
local function gerente(n) return sdk.get_managed_singleton("chainsaw." .. n) end
local function contexto(dm, codigo)
    local col = dm and dm:get_field("_DropItemContext")
    if not col or col:call("ContainsKey", codigo) ~= true then return nil end
    return col:call("get_Item", codigo)
end
local function escrever(cur, id, n)
    cur:set_field("ItemID", id)
    cur:set_field("Count", n)
    if cur:get_field("ItemID") ~= id then error("o jogo nao aceitou a troca") end
    trocados = trocados + 1
end
-- poe no registro o que o ponto deve ter. Devolve o numero do item que esta valendo, ou nil se o ponto nao e nosso ou ja foi pego.
-- Um ponto ja trocado nunca e enchido de novo: o que sobrou de um item pego pela metade (por qualquer um dos dois) fica como esta
local function acertar(dm, i)
    local p = PONTOS[i]
    if coop_armas_natural and coop_armas_natural(p[1]) then return nil end
    if coop_armas_devolver and coop_armas_ponto(p[1]) then coop_armas_devolver(p[1]) end -- v107: arma que sobrou da v106
    local c = contexto(dm, p[1])
    local ini, cur = c and c:get_field("_SaveInit"), c and c:get_field("_SaveCur")
    if not ini or not cur then return nil end
    -- so mexe se o ponto e mesmo o que esta na lista (outra campanha pode usar o mesmo numero para outra coisa)
    if ini:get_field("ItemID") ~= p[2] or ini:get_field("Count") ~= p[3] then return nil end
    local tem, qtd = cur:get_field("ItemID"), cur:get_field("Count")
    if qtd <= 0 or cur:call("get_IsDeleted") == true then return nil end
    local quer = ativo and sorteio(ativo)[i]
    if tem == p[2] and not (quer and quer[1] == tem) then
        if quer and qtd == p[3] then escrever(cur, quer[1], quer[2]); return quer[1] end
        return tem
    end
    if quer and tem == quer[1] and (qtd == quer[2] or #dados.saves[campanha].a == 0) then return tem end
    -- desligado, jogando agora com outro host, ou campanha comecada antes da v109 (mais cura): troca o que um sorteio desta
    -- campanha tinha posto, se ninguem pegou nada dele
    local s = dados.saves[campanha]
    for _, x in ipairs({ s.s, table.unpack(s.a) }) do
        for vez = 1, 2 do
            local v = sorteio(x, vez == 2)[i]
            if (x ~= ativo or vez == 2) and v and v[1] == tem and v[2] == qtd then
                local id, n = quer and quer[1] or p[2], quer and quer[2] or p[3]
                escrever(cur, id, n)
                return id
            end
        end
    end
    return quer and tem == quer[1] and tem or nil -- sobra de um item pego pela metade, ou outro mod mexeu aqui
end
local conferir_campanha
local function nascendo(d)
    local cid = d:get_field("_ID")
    local i = cid and PONTO[math.floor(cid:call("get_Code")) & 0xFFFFFFFF]
    if not i then return end
    conferir_campanha() -- ao abrir um save, os itens podem nascer antes da conferencia de todo quadro
    if not campanha or not dados.saves[campanha] then return end
    local id = acertar(gerente("DropItemManager"), i)
    local it = id and d:get_field("_ItemData")
    if it and it:get_field("ItemID") ~= id then it:set_field("ItemID", id) end
end
local ganchos = false
local function por_ganchos()
    if ganchos then return end
    ganchos = true
    local ok, e = pcall(function()
        local nasce = nil
        sdk.hook(sdk.find_type_definition("chainsaw.DropItem"):get_method("awake"), function(args)
            nasce = nil
            if pausado then return end
            local ok2, e2 = pcall(function() nasce = sdk.to_managed_object(args[2]); nascendo(nasce) end)
            if not ok2 then erro("nascer", e2) end
        end, function(r)
            -- v119: o jogo pode refazer os dados do item durante o awake: confere de novo, para o que aparece ser o que se pega
            local d = nasce
            nasce = nil
            if d and not pausado then
                local ok2, e2 = pcall(nascendo, d)
                if not ok2 then erro("nascer (fim)", e2) end
            end
            return r
        end)
    end)
    L("gancho: " .. (ok and "ok" or tostring(e)))
    if not ok then pausado = true end
end
-- fora da cena: acerta o registro (o parceiro pode estar la, e o item precisa ser o mesmo para sumir nos dois).
-- Na cena: se o save entrou depois de o objeto nascer, o registro segue o modelo que esta no chao
local proximo = 1
local function varrer(quantos)
    if pausado or not campanha or not dados.saves[campanha] then return end
    local dm = gerente("DropItemManager")
    if not dm or dm:get_field("_HasInitialized") ~= true then return end
    local cena = dm:get_field("_DropItem")
    for _ = 1, math.min(quantos or #PONTOS, #PONTOS) do
        local i = proximo
        proximo = i % #PONTOS + 1
        if proximo == 1 and trocados ~= dito then dito = trocados; L(trocados .. " pontos trocados nesta sessao") end
        if not cena or cena:call("ContainsKey", PONTOS[i][1]) ~= true then acertar(dm, i)
        elseif ativo then
            local quer = sorteio(ativo)[i]
            local d = quer and cena:call("get_Item", PONTOS[i][1])
            local it = d and d:get_field("_ItemData")
            if it and quer[1] ~= PONTOS[i][2] and it:get_field("ItemID") == quer[1] then acertar(dm, i) end
        end
    end
end

-- ===== o que cai de caixas e inimigos: o coop_partilha.lua chama isto antes de o item nascer e de ir para o parceiro =====
function coop_itens_trocar(fonte, ordem, id, qtd)
    if not ativo or pausado then return nil end
    id = id and math.floor(id)
    local a, b = cair(ativo, tostring(fonte), math.floor(ordem), id, qtd and math.floor(qtd))
    if a and (a ~= id or b ~= qtd) then caidos = caidos + 1; L(string.format("caiu de %s (%d): %s vira %d x%d", tostring(fonte), ordem, id and id .. " x" .. tostring(qtd) or "nada", a, b)) end
    return a, b
end

-- v107: o coop_partilha.lua pergunta: com isto ligado, o que cai e o mesmo para os dois mesmo sem dividir os itens
function coop_itens_aleatorios_valendo() return ativo ~= nil and not pausado end

-- ===== qual semente vale na campanha aberta =====
local function semente_nova() return numero("itens:" .. tostring(os.time()) .. ":" .. tostring(os.clock()) .. ":" .. tostring(campanha)) % 1000000000 + 1 end
local function valer(s, on, motivo)
    local g = dados.saves[campanha]
    if g and g.s == s and g.on == on then return end
    local a = g and g.a or {}
    if g and g.s ~= s then a = { g.s, table.unpack(a, 1, 3) } end
    dados.saves[campanha] = { s = s, on = on, a = a }
    salvar()
    ativo = on and s or nil
    if on then por_ganchos() end
    L((on and "ligado, semente " .. s or "desligado") .. " (" .. motivo .. ")")
    proximo = 1
    local ok, e = pcall(varrer)
    if not ok then erro("varrer", e) end
    aviso = on and TR("Itens aleatórios ligados. Os itens perto de você mudam quando você sair da área e voltar.", "Random items are on. Items near you change once you leave the area and come back.")
        or TR("Itens aleatórios desligados. Os que vocês já pegaram continuam com vocês.", "Random items are off. You keep the ones you already picked up.")
    aviso_ate = os.clock() + 9
end
local ult_dele, ult_em = nil, -100
conferir_campanha = function()
    local ok, g = pcall(function() return gerente("CampaignManager"):call("get_CampaignUniqueGuid"):call("ToString()") end)
    if not ok or type(g) ~= "string" or g:find("^0+%-") then g = nil end
    if g ~= campanha then
        campanha, trocados, caidos, dito, proximo = g, 0, 0, 0, 1
        local s = g and dados.saves[g]
        ativo = s and s.on and s.s or nil
        if g and (s or dados.ligado) then L("campanha " .. g:sub(1, 8) .. (ativo and ", semente " .. ativo or ", itens do jogo")) end
        if ativo then por_ganchos() end
    end
    if not campanha then return end
    local s = dados.saves[campanha]
    if sessao() == "entrar" then
        local d = dele()
        -- a tela de carregar o jogo novo segura os pacotes por uns segundos: vale o ultimo sinal do host, por ate 1 minuto
        if d == nil and os.clock() - ult_em < 60 then d = ult_dele end
        if not d and not s and coop_semente_nasceu and coop_semente_nasceu(campanha) then d = { v = VERSAO, on = -1, s = 0, c = VERSAO } end -- v111: so a combinada, da tela inicial de quem hospeda
        if not d or d.v ~= VERSAO then return end
        -- v111: jogo que nasceu agora leva a seed combinada; o que ja tem uma so muda para a de quem hospeda quando os dois jogos se acertam
        if d.on == 1 and d.s > 0 and s and s.on and s.s == d.s then if coop_semente_iguais then coop_semente_iguais(campanha) end
        elseif not s and coop_semente_nasceu and coop_semente_nasceu(campanha) then
            local n = coop_semente_do_novo("ia", d.on == 1 and d.s or 0)
            if n then valer(n, true, "do host") end
        elseif d.on == 1 and d.s > 0 then
            if not coop_semente_trocar_agora or not (s and s.on) or coop_semente_trocar_agora("ia", campanha, s.s, d.s) then valer(d.s, true, "do host") end
        elseif d.on == 0 and s and s.on and not (coop_semente_do_novo and coop_semente_do_novo("ia", 0) == s.s) then valer(s.s, false, "o host desligou") end
    elseif dados.ligado and not s then
        valer(coop_semente_proxima and coop_semente_proxima("ia") or semente_nova(), true, "sorteada aqui")
        if coop_semente_gasta then coop_semente_gasta("ia") end
    end
end
re.on_frame(function()
    quadro = quadro + 1
    if quadro % 30 == 17 then
        local ok, e = pcall(conferir_campanha)
        if not ok then erro("campanha", e) end
    elseif quadro % 15 == 7 then
        local ok, e = pcall(varrer, 40)
        if not ok then erro("varrer", e) elseif erros > 0 and quadro % 60 == 7 then erros = erros - 1 end -- so para se o erro nao passar
    end
    if quadro % 30 == 5 and sessao() == "entrar" then
        local d = dele()
        if d then ult_dele, ult_em = d, os.clock() end
        if d and d.v == VERSAO and d.on == 1 or coop_semente_tem and coop_semente_tem("ia") then por_ganchos() end
    end
    if aviso and os.clock() < aviso_ate then draw.text(aviso, 20, 440, 0xFF66DD66) end
end)
if dados.ligado or next(dados.saves) then por_ganchos() end

coop_semente_fontes = coop_semente_fontes or {}
coop_semente_fontes.ia = { ligado = function() return dados.ligado and not pausado end, nova = semente_nova }

-- ===== menu (F10 > Inimigos) =====
function coop_itens_aleatorios_menu(U)
    U.cartao("ini_itens", TR("Itens aleatórios", "Random items"), function()
        local d, s = dele(), campanha and dados.saves[campanha]
        if sessao() == "entrar" then
            U.info(ativo and TR("Quem hospeda ligou.", "The host turned this on.") or TR("Só quem hospeda liga esta opção.", "Only the host can turn this on."))
        else
            local v0 = dados.ligado
            if s then v0 = s.on end
            local m, v = U.chave("itens_al", TR("Embaralhar os itens", "Shuffle the items"),
                TR("Munição, ervas, granadas, recursos, dinheiro e tesouros do mapa, e parte do que cai de caixas e inimigos.", "Ammo, herbs, grenades, resources, money and treasures on the map, and some of what crates and enemies drop."), v0)
            if m then
                dados.ligado = v; salvar()
                if v then por_ganchos() end
                if campanha and (v or s) then valer(s and s.s or semente_nova(), v, "pelo menu") end
            end
        end
        if pausado then U.info(TR("Parou nesta sessão por causa de um erro. Reinicie o jogo.", "Stopped for this session because of an error. Restart the game."), U.VERMELHO); return end
        if not ativo then return end
        U.info(TR("Os dois têm os mesmos itens nos mesmos lugares. Chaves e itens da história nunca mudam.", "You both have the same items in the same places. Keys and story items never change."))
        if d == false or (d and d.v ~= VERSAO) then
            U.info(TR("Seu parceiro está numa versão antiga do mod e não recebe os itens aleatórios.", "Your partner has an older version of the mod and doesn't get the random items."), U.VERMELHO)
        elseif d and d.on == 1 and d.s == ativo then
            U.info(TR("Seu parceiro está com os mesmos itens.", "Your partner has the same items."), U.VERDE)
        end
    end)
end

-- textos nos outros idiomas (o coop_idiomas.lua carrega depois deste)
local IDI = {
    ["Random items"] = { "Objetos aleatorios", "Objets aléatoires", "Zufällige Gegenstände", "Oggetti casuali", "Случайные предметы" },
    ["Shuffle the items"] = { "Mezclar los objetos", "Mélanger les objets", "Gegenstände mischen", "Mescola gli oggetti", "Перемешать предметы" },
    ["Ammo, herbs, grenades, resources, money and treasures on the map, and some of what crates and enemies drop."] = { "Munición, hierbas, granadas, recursos, dinero y tesoros del mapa, y parte de lo que sueltan las cajas y los enemigos.", "Munitions, herbes, grenades, ressources, argent et trésors de la carte, et une partie de ce que lâchent les caisses et les ennemis.", "Munition, Kräuter, Granaten, Material, Geld und Schätze auf der Karte und ein Teil dessen, was Kisten und Gegner fallen lassen.", "Munizioni, erbe, granate, risorse, denaro e tesori della mappa, e parte di ciò che lasciano casse e nemici.", "Патроны, травы, гранаты, ресурсы, деньги и сокровища на карте, а также часть того, что выпадает из ящиков и врагов." },
    ["You both have the same items in the same places. Keys and story items never change."] = { "Los dos tienen los mismos objetos en los mismos lugares. Las llaves y los objetos de la historia nunca cambian.", "Vous avez tous les deux les mêmes objets aux mêmes endroits. Les clés et les objets de l'histoire ne changent jamais.", "Ihr habt beide dieselben Gegenstände an denselben Orten. Schlüssel und Story-Gegenstände ändern sich nie.", "Avete entrambi gli stessi oggetti negli stessi posti. Le chiavi e gli oggetti della storia non cambiano mai.", "У вас обоих одинаковые предметы в одних и тех же местах. Ключи и сюжетные предметы не меняются." },
    ["Your partner has the same items."] = { "Tu compañero tiene los mismos objetos.", "Ton partenaire a les mêmes objets.", "Dein Partner hat dieselben Gegenstände.", "Il tuo compagno ha gli stessi oggetti.", "У напарника те же предметы." },
    ["Your partner has an older version of the mod and doesn't get the random items."] = { "Tu compañero tiene una versión antigua del mod y no recibe los objetos aleatorios.", "Ton partenaire a une ancienne version du mod et ne reçoit pas les objets aléatoires.", "Dein Partner hat eine ältere Mod-Version und bekommt die zufälligen Gegenstände nicht.", "Il tuo compagno ha una versione vecchia della mod e non riceve gli oggetti casuali.", "У напарника старая версия мода, и он не получает случайные предметы." },
    ["Random items are on. Items near you change once you leave the area and come back."] = { "Objetos aleatorios activados. Los cercanos cambian cuando salgas de la zona y vuelvas.", "Objets aléatoires activés. Les plus proches changent quand tu quittes la zone et reviens.", "Zufällige Gegenstände sind an. Die in deiner Nähe ändern sich, wenn du das Gebiet verlässt und zurückkommst.", "Oggetti casuali attivi. Quelli vicini cambiano quando esci dalla zona e torni.", "Случайные предметы включены. Ближайшие изменятся, когда вы уйдёте из зоны и вернётесь." },
    ["Random items are off. You keep the ones you already picked up."] = { "Objetos aleatorios desactivados. Conservas los que ya recogiste.", "Objets aléatoires désactivés. Tu gardes ceux que tu as déjà pris.", "Zufällige Gegenstände sind aus. Bereits gefundene behältst du.", "Oggetti casuali disattivati. Tieni quelli già raccolti.", "Случайные предметы выключены. Уже подобранные остаются у вас." },
}
local idi_feito = false
re.on_frame(function()
    if idi_feito or type(coop_idiomas_txt) ~= "table" then return end
    idi_feito = true
    for k, v in pairs(IDI) do if not coop_idiomas_txt[k] then coop_idiomas_txt[k] = v end end
end)
if coop_itens_teste then
    coop_itens_teste.sorteio, coop_itens_teste.cair, coop_itens_teste.PONTOS, coop_itens_teste.REGIAO, coop_itens_teste.REG_T, coop_itens_teste.TABELA = sorteio, cair, PONTOS, REGIAO, REG_T, TABELA
    coop_itens_teste.estado = function() return { ativo = ativo, campanha = campanha, dados = dados, pausado = pausado, linhas = linhas, ganchos = ganchos, trocados = trocados } end
end
