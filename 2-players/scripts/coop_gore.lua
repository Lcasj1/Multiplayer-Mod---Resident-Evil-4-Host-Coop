-- v121 / 4P v18: o estrago dos inimigos igual para todos. O mesmo arquivo nas versoes de 2 e de 4.
-- Cada jogo sorteava sozinho se a cabeca estoura e se o braco ou a perna sai, entao cada um via um corpo diferente. E o tiro do amigo so
-- tirava vida: nao aparecia sangue nem ferida nenhuma. Agora vale o que aconteceu no jogo de quem acertou:
-- 1) Pedacos (aldeao, zelote, soldado): quem viu o pedaco sair conta, e os outros pedem a MESMA funcao do jogo no corpo deles. Pedaco que saiu
--    nao volta, entao a soma do que cada um contou e igual para todos, em qualquer ordem. Junto: a mascara de osso do lider, nivel por nivel.
-- 2) Regenerador: a parte que um estourou estoura nos outros; crescer de novo continua com o jogo de cada um.
-- 3) Sangue e feridas: quem acerta manda o ponto e a direcao; os outros pedem ao inimigo o efeito de dano do proprio jogo.
-- O golpe copiado (coop_inimigos.lua) e a copia da granada do amigo nao sorteiam mais pedaco aqui: o pedaco vem de quem acertou de verdade.
-- No pacote: gob = pedacos, gos = sangue. So mexe em corpo pronto (coop_corpo.lua) e vivo na memoria. O jogo com violencia reduzida continua
-- reduzido: quem decide o que aparece e a funcao do jogo.
local CFG = { pedacos = true, sangue = true }
function coop_gore_opcoes() return CFG end
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 150 then table.remove(linhas, 31) end
    if coop_log_gravar then coop_log_gravar("coop/gore_log.json", linhas) end
end
local erros, parado = {}, {}
local function tentar(onde, f, ...)
    if parado[onde] then return end
    local ok, a, b, c = pcall(f, ...)
    if ok then return a, b, c end
    erros[onde] = (erros[onde] or 0) + 1
    if erros[onde] <= 4 then L("erro em " .. onde .. ": " .. tostring(a):sub(1, 200)) end
    if erros[onde] >= 40 then parado[onde] = true; L("parei " .. onde .. ": erros demais nesta sessao") end
end
local function unico(n) return sdk.get_managed_singleton("chainsaw." .. n) end

-- ===== os pedacos: { parte, lado }, na ordem em que sao pedidos (os de cima levam os de baixo junto) =====
local PARTES = { { 1, 0 }, { 2, 0 }, { 0, 0 }, { 3, 1 }, { 3, 2 }, { 4, 1 }, { 4, 2 }, { 5, 1 }, { 5, 2 }, { 6, 1 }, { 6, 2 },
    { 7, 1 }, { 7, 2 }, { 8, 1 }, { 8, 2 }, { 9, 1 }, { 9, 2 } } -- peito, barriga, cabeca, ombro, braco, antebraco, mao, coxa, canela, pe
local bit_de = {}
for n, p in ipairs(PARTES) do bit_de[p[1] * 4 + p[2]] = 1 << (n - 1) end
local LEVA = { [3] = { 4 }, [4] = { 5 }, [5] = { 6 }, [7] = { 8 }, [8] = { 9 } }
local junto = {} -- bit -> ele e tudo o que sai com ele
local function somar(p, l)
    local m = bit_de[p * 4 + l]
    for _, q in ipairs(LEVA[p] or {}) do m = m | somar(q, l) end
    return m
end
for _, p in ipairs(PARTES) do junto[bit_de[p[1] * 4 + p[2]]] = somar(p[1], p[2]) end
junto[bit_de[4]] = junto[bit_de[4]] | junto[bit_de[0]] | junto[bit_de[13]] | junto[bit_de[14]]
junto[bit_de[8]] = junto[bit_de[8]] | junto[bit_de[29]] | junto[bit_de[30]]
local BRACOS = 0
for p = 4, 6 do BRACOS = BRACOS | bit_de[p * 4 + 1] | bit_de[p * 4 + 2] end
local M_TEM = "checkPartsBreak(chainsaw.character.BodyParts, chainsaw.character.BodyPartsSide)"
local M_PEDE = "requestPartsBreak(chainsaw.HitController.DamageInfo, chainsaw.character.BodyParts, chainsaw.character.BodyPartsSide, System.Boolean, System.Boolean)"
local M_PARTE = "onPartsBreak(chainsaw.HitController.DamageInfo, chainsaw.character.BodyParts, chainsaw.character.BodyPartsSide)"
local M_DANO = "callbackDamageHit(chainsaw.HitController.DamageInfo)"
local M_SANGUE = "request(chainsaw.HitController.DamageInfo)"

local quadro = 0
local G = {}        -- codigo -> { a = ficha (endereco), m = pedacos, n = nivel da mascara, rg = partes do regenerador, g = morte numero, morto, t = quando mudou, novo = contar depressa ate, d = tiro }
local Q = {}        -- o que os outros contaram e ainda falta aqui
local sujo, tem_sujo = {}, false
local sangue, n_sangue = {}, math.floor(os.clock() * 1000)
local ult_sangue, sangrou = {}, {} -- por jogador: ultimo numero visto; por corpo: quando o sangue de um amigo entrou
local RV = {}       -- regenerador: jogador -> codigo -> partes que ele contou
local meu_pedido = false

local function familia(c)
    local n = c:get_type_definition():get_name()
    return n:find("^Ch1c0") and "gente" or n:find("^Ch1d4z0") and "regenerador" or nil
end
local fam = {} -- tipo -> familia ou false
local function familia_de(c)
    local td = c:get_type_definition()
    local n = td:get_name()
    if fam[n] == nil then fam[n] = familia(c) or false end
    return fam[n]
end
local function corpo_de(c) -- o corpo, se da para mexer nele
    local b = c:get_field("_BodyUpdater")
    if not b or coop_comp_vivo and not coop_comp_vivo(b) then return nil end
    local go = c:call("get_BodyGameObject")
    if not go or coop_corpo_estado and coop_corpo_estado(go, true) ~= "pronto" then return nil end
    return b, go
end
local function pedacos(b) -- nil = a tabela do jogo ainda nao foi montada
    local d = b:call("get_BreakPartsStates")
    if not d or (d:call("get_Count") or 0) == 0 then return nil end
    local m = 0
    for n, p in ipairs(PARTES) do if b:call(M_TEM, p[1], p[2]) == true then m = m | 1 << (n - 1) end end
    return m
end
local tem_mascara = {} -- tipo do corpo -> tem o controle da mascara de osso?
local function mascara(b)
    local td = b:get_type_definition()
    local n = td:get_full_name()
    if tem_mascara[n] == nil then tem_mascara[n] = td:get_method("setLeaderHeadParts") ~= nil end
    return tem_mascara[n] and b:get_field("_LeaderHeadPartsControl") or nil
end
local function nivel(b) local x = mascara(b); return x and x:call("get_LeaderHeadPartsBreakLv") or 0 end
local function partes_regen(h)
    local m = 0
    for t = 1, 6 do if h:call("checkBrokenParts", t) == true then m = m | 1 << t end end
    return m
end
local function mortes(id) return coop_inimigos_mortes and coop_inimigos_mortes(id) or 0 end
local function cortar(v, d) return math.floor(v * d + 0.5) end

-- ===== o golpe que e copia: nao sorteia pedaco aqui =====
local copias = {}   -- endereco do tiro -> { t = ate quando, o = o tiro, para o endereco nao ser reusado }
local em_copia = nil -- quadro em que o golpe copiado esta dentro da funcao do jogo
function coop_gore_copia(info) -- o coop_inimigos avisa: info = o tiro copiado que vai entrar agora; true = morte do amigo sem tiro; nil = acabou
    if info == nil then em_copia = nil; return end
    em_copia = quadro
    if info ~= true then copias[info:get_address()] = { t = os.clock() + 3, o = info } end
end
local livre = false  -- dentro de um estouro de cabeca que e da troca de fase
local function ender(p) local o = p and sdk.to_managed_object(p); return o and o:get_address(), o end
local function e_copia(p)
    if not CFG.pedacos or livre or coop_fases and coop_fases.forcando then return false end -- trocando de fase junto com o amigo: a cabeca sai pela parasita
    if em_copia and quadro - em_copia <= 1 then return true end
    local x = next(copias) and copias[ender(p) or 0]
    return x ~= nil and x and os.clock() < x.t
end
local function marcar(u, p_info) -- alguma coisa saiu neste inimigo: olho no proximo quadro
    local c = u:call("get_Context")
    if not c then return end
    local s = { aplicado = meu_pedido }
    local _, info = ender(p_info)
    if info and not meu_pedido then
        pcall(function()
            local p, d, e = info:call("get_Position"), info:call("get_DamageDir"), c:call("get_Position")
            s.d = { cortar(d.x, 100), cortar(d.y, 100), cortar(d.z, 100), cortar(p.x - e.x, 100), cortar(p.y - e.y, 100), cortar(p.z - e.z, 100), info:call("get_WeaponID") or -1 }
        end)
    end
    local a = c:get_address()
    local ja = sujo[a]
    if ja then s.d = s.d or ja.d; s.aplicado = s.aplicado and ja.aplicado end
    sujo[a], tem_sujo = s, true
end
local PULA = nil
local function gancho(tipo, nome, antes, depois)
    local ok, e = pcall(function()
        PULA = PULA or sdk.PreHookResult and sdk.PreHookResult.SKIP_ORIGINAL
        sdk.hook(sdk.find_type_definition("chainsaw." .. tipo):get_method(nome), antes, depois or function(r) return r end)
    end)
    if not ok then L("gancho " .. tipo .. "." .. nome .. ": " .. tostring(e):sub(1, 160)) end
end
local mudos = 0
local function calar() mudos = mudos + 1; if mudos <= 3 then L("golpe copiado nao sorteou pedaco aqui") end; return PULA end
local function inteiro(p) return sdk.to_int64(p) & 0xFF end
-- este inimigo pode ter parasita ou ja esta na outra fase? Ai a cabeca e da troca de fase, e ninguem se mete
local function com_parasita(h)
    local c, F = h:call("get_Context"), coop_fases
    if not c or not F or not F.pode or not coop_estado then return false end
    local a, S, por_id = c:get_address(), coop_estado()
    for id, x in pairs(por_id) do
        if x:get_address() == a then local s = S[id]; return s ~= nil and ((s.f or 0) ~= 0 or s.trocando ~= nil or F.pode(s, x)) end
    end
    return false
end
local function pede_pedaco(args) -- (this, tiro, ...) sem ser no comeco do corpo
    if e_copia(args[3]) then return calar() end
    tentar("marcar", marcar, sdk.to_managed_object(args[2]), args[3])
end
gancho("Ch1c0HeadUpdaterCommon", "requestBreakHead(chainsaw.HitController.DamageInfo)", function(args)
    if e_copia(args[3]) and tentar("parasita", com_parasita, sdk.to_managed_object(args[2])) == false then return calar() end
    livre = true
end, function(r) livre = false; return r end)
gancho("Ch1c0HeadUpdaterCommon", M_PARTE, pede_pedaco)
gancho("Ch1c0BodyUpdaterCommon", M_PEDE, function(args)
    if inteiro(args[6]) ~= 0 then return end -- o jogo refazendo um corpo que ja estava assim
    return pede_pedaco(args)
end)
gancho("Ch1c0z1BodyUpdater", "leaderHeadPartsBreak(chainsaw.HitController.DamageInfo)", function(args) tentar("marcar", marcar, sdk.to_managed_object(args[2]), nil) end)
gancho("Ch1d4z0HeadUpdater", M_PARTE, function(args) if not meu_pedido and e_copia(args[3]) then return calar() end end)
gancho("Ch1d4z0BodyUpdater", "changePartsBreakStatus", function(args) tentar("marcar", marcar, sdk.to_managed_object(args[2]), nil) end)
-- a copia da granada do amigo estoura aqui tambem: o pedaco e com o jogo dele
gancho("HitController", M_DANO, function(args)
    if em_copia or not CFG.pedacos or not coop_explosao_dele then return end
    local a, info = ender(args[3])
    if info and tentar("explosao", coop_explosao_dele, info) then em_copia = quadro; copias[a] = { t = os.clock() + 0.05, o = info, ex = true } end
end, function(r)
    if next(copias) then for _, x in pairs(copias) do if x.ex then em_copia = nil; x.ex = nil end end end
    return r
end)

-- ===== contar para os outros =====
local function guardar(id, c, s, m, n, rg, x, agora) -- x = a marca do gancho, ou nil na primeira olhada
    local a, e = c:get_address(), G[id]
    if e and e.a ~= a then e = nil end
    local mudou = not e or m & ~e.m ~= 0 or n > e.n or rg ~= e.rg
    if not e then
        if m == 0 and n == 0 and rg == 0 then return end
        e = { a = a, m = 0, n = 0, rg = 0 }; G[id] = e
    end
    if not mudou then return end
    e.m, e.n, e.rg, e.t = e.m | m, math.max(e.n, n), rg, agora
    e.g, e.morto, e.visto = mortes(id), s and s.morto_em ~= nil, agora
    if x and not x.aplicado then e.novo = agora + 1.5; if x.d then e.d, e.d_ate = x.d, agora + 0.7 end end
end
local function olhar(id, c, s, x, agora)
    local f = familia_de(c)
    if not f then return end
    local b = c:get_field("_BodyUpdater")
    if not b or coop_comp_vivo and not coop_comp_vivo(b) then return end
    if f == "regenerador" then
        local h = c:call("get_HeadUpdater")
        if h then guardar(id, c, s, 0, 0, partes_regen(h), x, agora) end
        return
    end
    local m = pedacos(b)
    if m then guardar(id, c, s, m, nivel(b), 0, x, agora) end
end
local n_pac, roda = 0, nil
coop_extras = coop_extras or {}
coop_extras.gob = function() -- { codigo, pedacos | nivel << 20, morte numero, 1 morto / 2 regenerador, e o tiro so logo depois }
    n_pac = n_pac + 1
    if not CFG.pedacos or next(G) == nil then return nil end
    local agora, l = os.clock(), {}
    local function por(id, e)
        local x = { id, e.rg ~= 0 and e.rg or e.m | e.n << 20, e.g or 0, (e.morto and 1 or 0) + ((e.rg ~= 0 or e.regen) and 2 or 0) }
        if e.d and agora < e.d_ate then for n = 1, 7 do x[4 + n] = e.d[n] end end
        l[#l + 1] = x
    end
    for id, e in pairs(G) do if e.novo then if agora < e.novo then if #l < 10 then por(id, e) end else e.novo, e.d = nil, nil end end end
    if n_pac % 8 == 0 then -- e um por vez, sem pressa, para quem chegou agora ou perdeu
        if roda == nil or G[roda] == nil then roda = nil end
        roda = next(G, roda) or next(G)
        if G[roda] and not G[roda].novo then por(roda, G[roda]) end
    end
    return #l > 0 and l or nil
end
coop_extras.gos = function() -- { numero, codigo, ponto (cm, a partir do inimigo), direcao, arma, tipo do golpe, forca }
    if #sangue == 0 then return nil end
    local agora, l = os.clock(), {}
    for n = #sangue, 1, -1 do
        if agora - sangue[n].t > 0.3 then table.remove(sangue, n) elseif #l < 8 then table.insert(l, 1, sangue[n].e) end
    end
    return #l > 0 and l or nil
end

-- ===== sangue e feridas =====
local TIPOS = { [1] = true, [2] = true, [3] = true, [4] = true, [8] = true, [24] = true, [28] = true } -- tiro, corte, estocada, pancada, virote, rajada, taco
local meu_em, meu_a = -10, nil
local function meu_corpo() -- endereco do corpo do meu personagem
    local agora = os.clock()
    if agora - meu_em > 0.5 or agora < meu_em then
        meu_em = agora
        local eu = unico("CharacterManager"):call("getPlayerContextRef")
        local go = eu and eu:call("get_BodyGameObject")
        meu_a = go and go:get_address() or nil
    end
    return meu_a
end
local mapa, mapa_em = {}, -10 -- corpo -> codigo
local function codigo_do_corpo(a, agora)
    if mapa[a] == nil and agora - mapa_em > 0.1 or agora - mapa_em > 1 or agora < mapa_em then
        mapa, mapa_em = {}, agora
        local _, por_id = coop_estado()
        for id, c in pairs(por_id) do local go = c:call("get_BodyGameObject"); if go then mapa[go:get_address()] = id end end
    end
    return mapa[a]
end
local por_inimigo = {}
local function acertei(ef, info)
    local agora = os.clock()
    local go = ef:call("get_GameObject")
    local a = go and go:get_address()
    if not a then return end
    if em_copia then return sangrou[a] and agora - sangrou[a] < 1 and PULA or nil end -- o sangue deste golpe ja veio do jogo do amigo
    local dono = info:call("get_AttackOwnerObject")
    if not dono or dono:get_address() ~= meu_corpo() then return end
    local ad = info:call("get_AttackData")
    local tipo = ad and ad:call("get_AttackType")
    if not TIPOS[tipo or 0] then return end -- explosao e fogo ja acontecem em todos os jogos
    if coop_outros and #coop_outros(3) == 0 then return end
    local id = codigo_do_corpo(a, agora)
    if not id then return end
    local u = por_inimigo[id]
    if not u or agora - u.t > 0.1 then u = { t = agora, n = 0 }; por_inimigo[id] = u end
    u.n = u.n + 1
    if u.n > 2 then return end -- escopeta: dois chumbos por vez ja mostram a ferida
    local p, d, e = info:call("get_Position"), info:call("get_DamageDir"), go:call("get_Transform"):call("get_Position")
    n_sangue = math.max(n_sangue + 1, math.floor(agora * 1000))
    sangue[#sangue + 1] = { t = agora, e = { n_sangue, id, cortar(p.x - e.x, 100), cortar(p.y - e.y, 100), cortar(p.z - e.z, 100), cortar(d.x, 100), cortar(d.y, 100), cortar(d.z, 100),
        info:call("get_WeaponID") or -1, tipo, ad:call("get_AttackPower") or 1 } }
    if #sangue > 24 then table.remove(sangue, 1) end
end
gancho("EPVExpertDamageEffect", M_SANGUE, function(args)
    if meu_pedido or not CFG.sangue or not coop_estado then return end
    return tentar("sangue", acertei, sdk.to_managed_object(args[2]), sdk.to_managed_object(args[3]))
end)
local dados, T_SANGUE = {}, nil -- um por tipo e forca do golpe
local function dados_do_golpe(tipo, forca)
    local k = tipo * 8 + forca
    if not dados[k] then
        local o = sdk.create_instance("chainsaw.collision.AttackHitUserData.AttackData"):add_ref()
        o:set_field("_AttackType", tipo); o:set_field("_AttackPower", forca)
        if o:call("get_AttackType") ~= tipo then error("tipo do golpe nao entrou") end
        dados[k] = o
    end
    return dados[k]
end
-- Um tiro novo, sem nada do tiro do amigo que aponte para objeto de la. Quem "atacou" e o proprio corpo atingido: o jogo le o atacante sem
-- conferir um quadro depois, e este existe enquanto o efeito existir. O lugar de onde veio e o do boneco do amigo, se ele esta na tela (o
-- jogo confere esse, e usa para o lado em que o sangue espirra). Nao passa pelo controle de dano: nao tira vida nem assusta ninguem
local function boneco(k)
    local ok, go = pcall(function() if coop_bonecos then return coop_bonecos[k] and coop_bonecos[k].go() end; return coop_boneco_go and coop_boneco_go() end)
    return ok and go and (not coop_go_vivo or coop_go_vivo(go)) and go or nil
end
local function tiro_de_mentira(go, x, y, z, dx, dy, dz, arma)
    local i = sdk.create_instance("chainsaw.HitController.DamageInfo")
    i:call("set_Position", Vector3f.new(x, y, z))
    i:call("set_DamageDir", Vector3f.new(dx, dy, dz))
    i:call("set_Normal", Vector3f.new(-dx, -dy, -dz))
    i:call("set_WeaponID", arma)
    i:call("set_AttackGameObject", go); i:call("set_AttackOwnerObject", go); i:call("set_DamageGameObject", go)
    return i
end
local LONGE = 35
local function sangrar(k, e, agora)
    local _, por_id = coop_estado()
    local c = por_id[e[2]]
    if not c then return end
    local b, go = corpo_de(c)
    if not b then return end
    local p = go:call("get_Transform"):call("get_Position")
    local eu = unico("CharacterManager"):call("getPlayerContextRef")
    local m = eu and eu:call("get_Position")
    if not m or (m.x - p.x) ^ 2 + (m.y - p.y) ^ 2 + (m.z - p.z) ^ 2 > LONGE * LONGE then return end
    T_SANGUE = T_SANGUE or sdk.typeof("chainsaw.EPVExpertDamageEffect")
    local ef = go:call("getComponent(System.Type)", T_SANGUE)
    if not ef then return end
    local dx, dy, dz = e[6] / 100, e[7] / 100, e[8] / 100
    if dx * dx + dy * dy + dz * dz < 0.05 then return end
    local i = tiro_de_mentira(go, p.x + e[3] / 100, p.y + e[4] / 100, p.z + e[5] / 100, dx, dy, dz, e[9])
    i:call("set_AttackData", dados_do_golpe(e[10], e[11]))
    local dele = boneco(k)
    if dele then i:call("set_AttackGameObject", dele) end
    sangrou[go:get_address()] = agora
    meu_pedido = true
    local ok, er = pcall(function() ef:call(M_SANGUE, i) end)
    meu_pedido = false
    if not ok then error(er) end
end

-- ===== o que chega =====
local function numeros(e, de, ate) for n = de, ate do if type(e[n]) ~= "number" then return false end end return true end
local fila = {}
local function receber(k, r)
    local agora = os.clock()
    if CFG.pedacos and type(r.gob) == "table" then
        for _, e in ipairs(r.gob) do
            if type(e) == "table" and type(e[1]) == "string" and numeros(e, 2, 4) then
                local id, m, g, fl = e[1], math.floor(e[2]), math.floor(e[3]), math.floor(e[4])
                if fl & 2 ~= 0 then
                    local de = RV[k] or {}; RV[k] = de
                    local antes = de[id] or { m = 0 }
                    local subiu = m & ~antes.m
                    de[id] = { m = m, t = agora }
                    if subiu ~= 0 then
                        local q = Q[id] or { rg = {} }; Q[id] = q
                        q.rg, q.t = q.rg or {}, agora
                        for t = 1, 6 do if subiu & 1 << t ~= 0 then q.rg[t] = agora + 2 end end
                    end
                else
                    local q = Q[id]
                    if q and (q.g or g) < g then q = nil end -- outro inimigo com o mesmo codigo
                    if not q or (q.g or g) == g then
                        q = q or { n = 0 }
                        q.n, q.m, q.lv, q.g = q.n or 0, (q.m or 0) | m & 0xFFFFF, math.max(q.lv or 0, m >> 20 & 3), g
                        q.morto, q.t = q.morto or fl & 1 ~= 0, agora
                        if e[11] and numeros(e, 5, 11) then q.d, q.d_em = e, agora end
                        Q[id] = q
                    end
                end
            end
        end
    end
    if CFG.sangue and type(r.gos) == "table" and #r.gos > 0 then
        local maior = 0
        for _, e in ipairs(r.gos) do if type(e) == "table" and type(e[1]) == "number" then maior = math.max(maior, e[1]) end end
        local u = ult_sangue[k]
        if u and maior < u - 100000 then u = 0 end -- o relogio dele voltou
        for _, e in ipairs(r.gos) do
            if type(e) == "table" and type(e[2]) == "string" and numeros(e, 1, 1) and numeros(e, 3, 11) and e[1] > (u or 0) and #fila < 16 then
                for n = 9, 11 do e[n] = math.floor(e[n]) end
                fila[#fila + 1] = { k, e }
            end
        end
        ult_sangue[k] = maior
    end
end
local vistos, seq2 = {}, nil
local function ler_pacotes()
    if coop_novos then coop_novos(vistos, receber)
    elseif coop_ler_remoto then
        local r = coop_ler_remoto()
        if r and (coop_remoto_seq or 0) >= 2 and coop_remoto_seq ~= seq2 then seq2 = coop_remoto_seq; receber(2, r) end
    end
end

local function parado_agora() -- cena, pausa: nada de mexer em corpo
    local g, p = unico("GuiManager"), sdk.get_managed_singleton("share.PauseManager")
    return g ~= nil and g:call("get_IsPlayingEvent") == true or p ~= nil and p:call("isPaused()") == true
end
local function no_meu_pedido(f)
    meu_pedido = true
    local ok, e = pcall(f)
    meu_pedido = false
    if not ok then error(e) end
end
local desisti = {} -- ficha -> pedacos que o jogo daqui nao tira (violencia reduzida, por exemplo)
local function aplicar_regen(id, q, c, s, agora)
    if s.morto_em or s.trocando then return end
    local b = corpo_de(c)
    local h = b and c:call("get_HeadUpdater")
    if not h then return end
    for t, ate in pairs(q.rg) do
        if agora > ate or h:call("checkBrokenParts", t) == true then q.rg[t] = nil
        else
            local i = h:call("findBreakInfo", t)
            if i then no_meu_pedido(function() h:call(M_PARTE, nil, i:call("get_Parts"), i:call("get_Side")) end) else q.rg[t] = nil end
        end
    end
    q.em = agora + 0.3
end
local function aplicar(id, q, c, s, agora) -- true: nada mais a fazer
    if q.rg then
        aplicar_regen(id, q, c, s, agora)
        if next(q.rg) == nil then q.rg = nil end
    end
    if not q.m then return q.rg == nil end
    if familia_de(c) ~= "gente" then return q.rg == nil end
    local morto, g = s.morto_em ~= nil, mortes(id)
    -- de outra vez que este codigo viveu: nao e este corpo
    if q.morto and morto and g > q.g or not q.morto and g > q.g + (morto and 1 or 0) then return true end
    if s.trocando then return false end
    local b, go = corpo_de(c)
    if not b then return false end
    local tem = pedacos(b)
    if not tem then return false end
    local falta = q.m & ~tem & ~(desisti[c:get_address()] or 0)
    if q.lv and q.lv > 0 then
        local x = mascara(b)
        if x and x:call("get_LeaderHeadPartsBreakLv") < q.lv then
            no_meu_pedido(function() x:call("set_LeaderHeadPartsBreakLv", q.lv); b:call("setLeaderHeadParts") end)
            L(id .. ": mascara no nivel " .. q.lv)
        end
        q.lv = nil
    end
    if falta == 0 then return true end
    if not morto then
        if falta & BRACOS == 0 or q.morto then return false end -- cabeca, pernas e tronco matam: espera a morte, que vem no mesmo pacote
        falta = falta & BRACOS
    end
    if q.n >= 3 then
        desisti[c:get_address()] = (desisti[c:get_address()] or 0) | falta
        L(string.format("%s: o jogo daqui nao tirou o pedaco %X", id, falta))
        return true
    end
    q.n, q.em = q.n + 1, agora + 0.4
    local novo = q.d and agora - q.d_em < 3 or morto and agora - (s.morto_t or 0) < 3 -- agora ha pouco: com o estouro e o pedaco voando; senao, ja aparece assim
    local info
    if q.d and novo then
        local d, p = q.d, go:call("get_Transform"):call("get_Position")
        info = tiro_de_mentira(go, p.x + d[8] / 100, p.y + d[9] / 100, p.z + d[10] / 100, d[5] / 100, d[6] / 100, d[7] / 100, math.floor(d[11]))
    end
    local h = not morto and c:call("get_HeadUpdater")
    local feito = 0
    no_meu_pedido(function()
        for n, p in ipairs(PARTES) do
            local um = 1 << (n - 1)
            if falta & um ~= 0 and feito & um == 0 then
                feito = feito | junto[um]
                if h then h:call(M_PARTE, nil, p[1], p[2]) -- vivo: pelo caminho inteiro do jogo, que tambem solta a arma da mao
                else b:call(M_PEDE, info, p[1], p[2], not novo, false) end
            end
        end
    end)
    if #linhas < 120 then L(string.format("%s: pedacos %X iguais aos do amigo (%s%s)", id, falta, morto and "morto" or "vivo", novo and "" or ", ja estava")) end
    return false -- confere de novo daqui a pouco
end
local novos = {} -- fichas ja olhadas uma vez
local varrer_em = 0
re.on_frame(function()
    quadro = quadro + 1
    livre = false
    if em_copia and quadro - em_copia > 1 then em_copia = nil end
    if not coop_estado then return end
    local agora = os.clock()
    tentar("ler", ler_pacotes)
    if next(copias) then for a, x in pairs(copias) do if agora > x.t or x.t - agora > 5 then copias[a] = nil end end end
    local varrer = agora - varrer_em > 0.5 or agora < varrer_em
    if not tem_sujo and not varrer and #fila == 0 and next(Q) == nil then return end
    local S, por_id = coop_estado()
    if tem_sujo then
        for id, c in pairs(por_id) do local x = sujo[c:get_address()]; if x then tentar("olhar", olhar, id, c, S[id], x, agora) end end
        sujo, tem_sujo = {}, false
    end
    if varrer then
        varrer_em = agora
        local vale = {}
        for id, c in pairs(por_id) do -- corpo que ja chegou assim (save, area que voltou): olha uma vez so, com ele pronto
            local a, s = c:get_address(), S[id]
            vale[a] = novos[a]
            if not vale[a] and s and s.desde and agora - s.desde >= 1.5 then
                vale[a] = true
                if familia_de(c) == "gente" then tentar("primeira", function()
                    local b = corpo_de(c)
                    if not b then vale[a] = nil elseif b:call("isPartsBreakAny") == true then olhar(id, c, s, nil, agora) end
                end) end
            end
        end
        novos = vale
        for id, e in pairs(G) do
            local c, s = por_id[id], S[id]
            if c and c:get_address() == e.a then
                e.visto = agora
                if s and s.morto_em and not e.morto then e.morto, e.g = true, mortes(id) end
                if e.rg ~= 0 or e.regen then e.regen = true; if s and s.morto_em then G[id] = nil end end
            elseif agora - (e.visto or agora) > 30 or c and mortes(id) >= (e.g or 0) and e.regen then G[id] = nil end -- o corpo ja foi: conta mais um pouco para quem esta atrasado
        end
        for a in pairs(desisti) do if not vale[a] then desisti[a] = nil end end
        for a, t in pairs(sangrou) do if agora - t > 2 then sangrou[a] = nil end end
        for id, u in pairs(por_inimigo) do if agora - u.t > 2 then por_inimigo[id] = nil end end
    end
    if #fila == 0 and next(Q) == nil then return end
    if tentar("parado", parado_agora) ~= false then fila = {}; return end
    for n = 1, math.min(#fila, 4) do local f = table.remove(fila, 1); tentar("sangue do amigo", sangrar, f[1], f[2], agora) end
    for id, q in pairs(Q) do
        if agora - q.t > 10 then Q[id] = nil
        elseif agora >= (q.em or 0) then
            local c, s = por_id[id], S[id]
            if c and s and s.desde and agora - s.desde >= 1.5 then
                q.em = agora + 0.05
                local fim = tentar("aplicar", aplicar, id, q, c, s, agora)
                if fim == true then Q[id] = nil elseif fim == nil then q.em = agora + 0.5 end
            end
        end
    end
end)
local function zerar()
    G, Q, sujo, tem_sujo, sangue, fila, RV, desisti, novos, mapa, sangrou, por_inimigo = {}, {}, {}, false, {}, {}, {}, {}, {}, {}, {}, {}
    copias, em_copia, livre, mapa_em, roda = {}, nil, false, -10, nil
end
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = zerar
coop_ao_trocar_jogador = coop_ao_trocar_jogador or {}
coop_ao_trocar_jogador[#coop_ao_trocar_jogador + 1] = function(k) ult_sangue[k], RV[k], vistos[k] = nil, nil, nil end
function coop_gore_estado() return G, Q, mudos end
