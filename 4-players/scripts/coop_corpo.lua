-- v117: o corpo do inimigo esta pronto para o script mexer nele? E o morto que nao termina de cair.
-- Usado pelo coop_inimigos.lua, coop_animais.lua e coop_aleatorio.lua. Igual na versao de 2 e na de 4.
--
-- 1) coop_corpo_estado. O crash de 28/12 as 00:08: o amigo matou o aldeao que fica dentro do armario da vila. No outro jogo o armario ainda
--    estava fechado, e fechado o jogo desliga o corpo: ele nunca tinha comecado. O golpe copiado chegou num corpo sem os efeitos de dano
--    montados (EPVExpertDamageEffect, a lista e montada no primeiro quadro em que o corpo anda) e o jogo leu o vazio.
--    A mesma coisa vale para qualquer corpo desligado: preso a uma cena, guardado, longe ou saindo da memoria.
--      "sem"       nao ha corpo na cena        "cru"    nunca comecou: nao mexer em nada
--      "desligado" ja comecou, esta parado     "pronto" pode
-- 2) coop_vigia_morto. Com a vida em zero, o jogo marca a morte como feita na hora, antes de o corpo cair. Se a acao dele nao aceitava a
--    queda, ele ficava se mexendo no chao. E o que "finge de morto" antes de levantar nao leva dano nenhum enquanto finge: so a morte no
--    jogo do outro resolvia.
local linhas, avisei = {}, {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 150 then table.remove(linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/corpo_log.json", linhas) end
end
local function uma(k, m) if not avisei[k] then avisei[k] = true; L(m) end end

-- ===== 1) corpo pronto =====
local T_EFEITO
local campo_lista = nil -- false: nao achei
local function efeito_montado(go) -- true/false; nil = este corpo nao tem o efeito, ou nao da para saber
    T_EFEITO = T_EFEITO or sdk.typeof("chainsaw.EPVExpertDamageEffect")
    if not T_EFEITO then uma("tipo", "efeito de dano: tipo nao achado"); return nil end
    local ef = go:call("getComponent(System.Type)", T_EFEITO)
    if not ef then return nil end
    if campo_lista == nil then
        campo_lista = false
        local td = sdk.find_type_definition("chainsaw.EPVExpertDamageEffect")
        for _, f in ipairs(td and td:get_fields() or {}) do
            if not f:is_static() and f:get_type():get_full_name():find("EPVExpertDamageEffectPlayer", 1, true) then campo_lista = f; break end
        end
        if not campo_lista then uma("campo", "efeito de dano: lista nao achada") end
    end
    if not campo_lista then return nil end
    local l = campo_lista:get_data(ef)
    if l == nil then return false end
    local n = l:get_size()
    if n > 0 and (l:get_element(0) == nil or l:get_element(n - 1) == nil) then return false end
    return true
end
local ligados, desligados = 0, 0 -- se o jogo nunca responder "ligado", a pergunta nao serve e nao conta
local function ligado(go)
    local ok, v = pcall(function() return go:call("get_Update") end)
    if not ok or type(v) ~= "boolean" then ok, v = pcall(function() return go:call("get_UpdateSelf") end) end
    if not ok or type(v) ~= "boolean" then uma("liga", "nao deu para ler se o corpo esta ligado"); return true end
    if v then ligados = ligados + 1; return true end
    desligados = desligados + 1
    if ligados == 0 and desligados > 400 then uma("sempre", "todo corpo aparece desligado: pergunta ignorada"); return true end
    return false
end
local vistos, n_vistos = {}, 0 -- endereco do corpo -> { t = quando olhei, e = estado }
function coop_corpo_estado(go, na_hora)
    if not go then return "sem" end
    local agora, a = os.clock(), go:get_address()
    local x = vistos[a]
    if x and not na_hora and agora - x.t < (x.e == "pronto" and 0.5 or 0.2) then return x.e end
    local ok, e = pcall(function()
        if coop_go_vivo and not coop_go_vivo(go) then return "sem" end
        if efeito_montado(go) == false then return "cru" end
        return ligado(go) and "pronto" or "desligado"
    end)
    if not ok then uma("erro", "conferir corpo: " .. tostring(e)); e = "desligado" end -- na duvida, nao mexe
    if not x then
        n_vistos = n_vistos + 1
        if n_vistos > 400 then vistos, n_vistos = {}, 1 end
        x = {}; vistos[a] = x
    end
    x.t, x.e = agora, e
    return e
end
-- s = estado do inimigo no coop_inimigos. true: nada de dano, morte nem lugar ainda (o dano vem somado e a morte se repete no pacote)
function coop_corpo_espera(s, go, agora)
    if not go then s.desl_em = nil; return false end -- sem corpo na cena: so a vida muda, como sempre
    local e = coop_corpo_estado(go)
    if e == "cru" then
        if not s.cru then s.cru = true; L("corpo que ainda nao comecou: " .. tostring(s.id) .. " (" .. tostring(s.tipo) .. "), esperando") end
        return true
    end
    if s.cru then s.cru = nil; L("corpo comecou: " .. tostring(s.id)) end
    if e == "desligado" then
        s.desl_em = s.desl_em or agora
        return agora - s.desl_em < 3 -- continua parado: a vida e a morte seguem, mas sem golpe
    end
    s.desl_em = nil
    return false
end

-- ===== 2) o morto que nao termina =====
-- x = { camada, morrendo, golpear, em_cima, trocar }, funcoes do coop_inimigos. Devolve "sumir" quando nada resolveu.
local FINGE, SOLTA, DESISTE = 10, 3, 3 -- segundos: fingindo de morto demais / vida em zero e fingindo / tempo ate mexer num morto que se mexe
local function anim(s, c, x)
    local lay = x.camada(s, c)
    if not lay then return nil end
    return lay, lay:call("get_MotionBankID"), lay:call("get_MotionID"), lay:call("get_Frame") or 0, lay:call("get_EndFrame") or 0, lay:call("get_Loop") == true
end
local function passo(id, s, c, hp, x, agora, porque)
    local g = s.vg
    g.n, g.em = (g.n or 0) + 1, agora
    s.vg_mexeu = true -- v121: o item dele e conferido depois
    local _, b, m, f, fim, laco = anim(s, c, x)
    local feito
    if g.n == 1 then -- o pedido do proprio jogo: toque a acao de morrer
        feito = pcall(function() c:call("get_HeadUpdater"):call("entryDeadAction") end) and "acao de morrer" or "acao de morrer falhou"
    elseif g.n == 2 then
        feito = x.golpear(s, c, hp) and "golpe" or "golpe nao deu"
        if (hp:call("get_CurrentHitPoint") or 0) > 0 then hp:call("set_CurrentHitPoint", 0) end
        s.ultimo_hp = 0
    elseif g.n == 3 and b == 9103 and f > 240 then -- v120: o HUNK de um amigo quebrou o pescoco dele: ja esta deitado. A queda comum o levantaria para cair de novo
        s.vg, s.vg_ok, feito = nil, true, "ja estava no chao"
    elseif g.n == 3 then
        local lay = x.camada(s, c)
        feito = "queda nao tem"
        for _, o in ipairs({ { 3, 10 }, { 3, 11 }, { 3, 0 }, { 3, 5 } }) do if lay and x.trocar(s, lay, o[1], o[2], 0.0, 6.0) then feito = "queda " .. o[2]; break end end
    else feito = "sumir" end
    L(string.format("%s %s dono=%s: %s, anim %s/%s quadro %.0f de %.0f%s -> %s", tostring(id), tostring(s.tipo), tostring(s.dono), porque, tostring(b), tostring(m),
        f or 0, fim or 0, laco and " repetindo" or "", feito))
    return feito == "sumir" and "sumir" or nil
end
function coop_vigia_morto(id, s, c, hp, v, agora, x)
    local g = s.vg
    if not g then
        if s.vg_ok then return end
        g = { desde = agora }; s.vg = g
    end
    if g.olhei and agora - g.olhei < 0.1 then return end
    g.olhei = agora
    if x.em_cima(c) then g.desde, g.parado = agora, nil; return end -- agarrando ou sendo agarrado: o golpe termina primeiro
    local finge = coop_fases and coop_fases.fingindo and coop_fases.fingindo(s, c, v)
    if finge then
        g.finge = g.finge or agora
        if agora - g.finge < (v <= 0 and SOLTA or FINGE) then return end
        g.finge, g.desde = nil, agora - 100
        L(tostring(id) .. " " .. tostring(s.tipo) .. (v <= 0 and ": fingindo de morto sem vida" or ": fingindo de morto ha 10 s") .. ", morre agora")
        coop_fases.desistir(s, c)
        if v > 0 then
            x.golpear(s, c, hp)
            if (hp:call("get_CurrentHitPoint") or 0) > 0 then hp:call("set_CurrentHitPoint", 0) end
            s.vg = nil
            return
        end
        return passo(id, s, c, hp, x, agora, "fingia")
    end
    g.finge = nil
    if v > 0 or s.trocando then s.vg = nil; return end
    if x.morrendo(s, c) then
        g.cai = g.cai or agora
        if agora - g.cai > 0.4 then s.vg, s.vg_ok = nil, true end
        return
    end
    g.cai = nil
    if g.em and agora - g.em < 1.5 then return end
    local ha = agora - g.desde
    if ha < DESISTE - 1 and not g.n then return end
    local lay, b, m, f, fim, laco = anim(s, c, x)
    if not lay then return end
    local k = b * 65536 + m
    -- v121: deitado e com a animacao parada (acabou, ou o corpo esta mole) ele ja terminou de morrer, seja qual for a animacao. Antes o script o
    -- matava de novo e, no fim, tirava o corpo: registro de 29/12 as 03:04
    if g.fk ~= k or math.abs(f - (g.ff or -9)) > 0.05 then g.fk, g.ff, g.fq = k, f, agora end
    if coop_morto_opcoes().deitado and agora - g.fq > 0.8 and coop_morto_deitado(c) then s.vg, s.vg_ok = nil, true; return end
    if ha < DESISTE and not g.n then return end
    if g.k ~= k or f < fim - 1.5 then g.k, g.parou = k, nil else g.parou = g.parou or agora end
    -- uma morte propria e comprida (cai rolando, fogo, golpe de perto) toca uma vez e para no fim: essa termina sozinha
    if not laco and ha < 10 then
        if f < fim - 1.5 then return end
        local ok, r = pcall(function() return c:call("get_IsRegisteredDeadBody") end)
        if ok and r == true or agora - (g.parou or agora) < 1.5 then return end -- o jogo ja guardou o corpo assim, ou acabou de parar
    end
    if (g.n or 0) >= 4 then s.vg, s.vg_ok = nil, true; return end
    return passo(id, s, c, hp, x, agora, string.format("morto ha %.1f s e nao caiu", ha < 90 and ha or 0))
end
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() vistos, n_vistos = {}, 0 end

-- ===== 3) v121: o morto, o chao e o item dele =====
-- Relato no Nexus (02/01): "inimigos somem no vazio depois de morrer e nao da para pegar o item". Lido no codigo do jogo:
--   * o item sai pela acao de morrer, num ponto certo da animacao, e leva alguns quadros. Animacao trocada ou pulada antes disso: sem item;
--   * corpo que cai para fora do mapa e apagado. Vivo, o jogo deixa o item no ultimo lugar bom; ja morto, nao deixa nada;
--   * levar o corpo para um ponto sem chao (warpPosition) apaga tambem o lugar que o jogo usaria para traze-lo de volta;
--   * eliminate apaga o corpo na hora, com o item ainda na fila.
-- Aqui o pedido do item e o mesmo que o jogo faz (EnemyHeadUpdater.dropItem), e a conta dele (ItemDropCount) nao deixa sair duas vezes.
local MORTO = { deitado = true, chao = true, item = true, cru = true } -- cada um desliga so a sua parte
function coop_morto_opcoes() return MORTO end -- para teste
local function pl() return sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef"):call("get_BodyGameObject") end
local raio_q, raio_r, raio_m, T_CC
-- altura do chao embaixo do ponto, de 1 m acima ate "baixo" metros abaixo. Corpos nao contam como chao. nil = nao ha; false = nao deu para medir
local function chao(x, y, z, baixo)
    if MORTO.raio then return MORTO.raio(x, y, z, baixo) end -- teste
    local ok, r = pcall(function()
        T_CC = T_CC or sdk.typeof("via.physics.CharacterController")
        raio_q = raio_q or sdk.create_instance("via.physics.CastRayQuery", true):add_ref()
        raio_r = raio_r or sdk.create_instance("via.physics.CastRayResult", true):add_ref()
        raio_m = raio_m or sdk.find_type_definition("via.physics.System"):get_method("castRay(via.physics.CastRayQuery, via.physics.CastRayResult)")
        raio_q:call("clearOptions"); raio_q:call("enableAllHits"); raio_q:call("enableNearSort")
        raio_q:call("setRay(via.vec3, via.vec3)", Vector3f.new(x, y + 1.0, z), Vector3f.new(x, y - baixo, z))
        raio_q:call("set_FilterInfo", pl():call("getComponent(System.Type)", T_CC):call("get_FilterInfo"))
        raio_r:call("clear")
        raio_m:call(nil, raio_q, raio_r)
        for i = 0, math.min(raio_r:call("get_NumContactPoints") or 0, 16) - 1 do
            local ok2, corpo = pcall(function() return raio_r:call("getContactCollidable", i):call("get_GameObject"):call("getComponent(System.Type)", T_CC) ~= nil end)
            if not (ok2 and corpo) then return raio_r:call("getContactPoint", i):get_field("Position").y end
        end
        return "nada"
    end)
    if not ok then uma("raio", "chao: " .. tostring(r):sub(1, 120)); return false end
    if r == "nada" then return nil end
    return r
end
local function junta_y(c, n)
    local ok, p = pcall(function() local j = c:call("get_BodyGameObject"):call("get_Transform"):call("getJointByName", n); return j and j:call("get_Position") end)
    return ok and p or nil
end
-- ja esta no chao? cabeca e quadril baixos. De pe a cabeca fica a mais de 1,0 m do pe, e de joelhos a uns 0,9. nil = nao deu para ver
local function deitado(c)
    local h, q = junta_y(c, "Head"), junta_y(c, "Hip")
    local p = h and q and junta_y(c, "root")
    if not h or not q then return nil end
    return h.y - math.min(q.y, p and p.y or q.y) < 0.8 and math.abs(h.y - q.y) < 0.5
end
function coop_morto_deitado(c) return deitado(c) == true end
local function itens(c) local ok, n = pcall(function() return c:call("get_ItemDropCount") end); return ok and type(n) == "number" and n or nil end
local m_item = {} -- tipo da cabeca -> o metodo dropItem(via.vec3), ou false
local function pedir(c, x, y, z)
    local ok, r = pcall(function()
        local h, go = c:call("get_HeadUpdater"), c:call("get_BodyGameObject")
        if not h or not go or coop_go_vivo and not coop_go_vivo(go) then return false end
        local td = h:get_type_definition()
        local n = td:get_full_name()
        if m_item[n] == nil then
            m_item[n] = false
            while td and not m_item[n] do
                for _, m in ipairs(td:get_methods() or {}) do
                    if m:get_name() == "dropItem" and m:get_num_params() == 1 and m:get_param_types()[1]:get_full_name() == "via.vec3" then m_item[n] = m; break end
                end
                td = td:get_parent_type()
            end
            if not m_item[n] then uma("item" .. n, n .. ": sem como pedir o item") end
        end
        if not m_item[n] then return false end
        m_item[n]:call(h, Vector3f.new(x, y, z))
        return true
    end)
    if not ok then uma("pedir", "pedir o item: " .. tostring(r):sub(1, 160)) end
    return ok and r
end
local function ultimo_bom(c) -- o ultimo lugar em que o proprio jogo viu ele bem
    local ok, v = pcall(function() return c:call("get_LastValidPosition") end)
    if ok and v and (v.x ~= 0 or v.y ~= 0 or v.z ~= 0) then return v end
end
local function lugar_do_item(c, g, p) -- um ponto com chao, do mais perto do corpo para o mais longe
    local h = chao(p.x, p.y, p.z, 2.5)
    if h then return p.x, h, p.z end
    if g and g.bom then return g.bom[1], g.bom[2], g.bom[3] end
    local v = ultimo_bom(c)
    h = v and chao(v.x, v.y, v.z, 2.5)
    if h then return v.x, h, v.z end
    if h == false then return v.x, v.y, v.z end -- sem como medir: o do jogo
end
local function soltar_item(id, s, c, g, p, agora, porque)
    g.pedi = agora
    local x, y, z = lugar_do_item(c, g, p)
    local r = "sem lugar com chao"
    if not x then g.fim = true
    else
        if coop_rastro then coop_rastro("item do morto " .. tostring(id) .. ": " .. porque, true) end
        r = pedir(c, x, y, z) and string.format("item pedido em %.1f %.1f %.1f", x, y, z) or "nao deu para pedir o item"
    end
    L(string.format("%s %s: %s (corpo em %.1f %.1f %.1f, morreu a %.1f) -> %s", tostring(id), tostring(s.tipo), porque, p.x, p.y, p.z, g.y0 or 0, r))
end
-- a cada quadro, para quem ja morreu (menos chefes). p = lugar do corpo agora
function coop_morto_olhar(id, s, c, v, agora, p)
    if not MORTO.item or not p then return end
    local g = s.mo
    if g and (g.fim or agora - g.olhei < 0.1) then return end
    if not g then
        g = { t = agora, y = p.y, y0 = p.y, olhei = agora, px = p.x, pz = p.z, mexeu = agora }; s.mo = g
        local h = chao(p.x, p.y, p.z, 2.5)
        if h then g.bom = { p.x, h, p.z } end
        return
    end
    g.olhei = agora
    if coop_fases and coop_fases.fingindo and coop_fases.fingindo(s, c, v) then g.t = agora; return end -- vai levantar: ainda nao e a morte
    if agora - g.t > 25 then g.fim = true; return end
    local n = itens(c)
    if n == nil then g.fim = true; return end
    if n > 0 then
        if g.pedi then L(tostring(id) .. ": item do morto entregue") end
        g.fim = true; return
    end
    if g.pedi then if agora - g.pedi > 4 then L(tostring(id) .. ": o jogo nao tinha item para ele"); g.fim = true end return end
    local q = junta_y(c, "Hip") -- corpo mole: o quadril cai antes do resto
    local y = q and math.min(q.y, p.y) or p.y
    if math.abs(p.x - g.px) + math.abs(p.z - g.pz) + math.abs(y - (g.py or y)) > 0.05 then g.mexeu = agora end
    g.px, g.py, g.pz = p.x, y, p.z
    local ok, apagado = pcall(function() return c:call("get_IsEliminated") == true end)
    if ok and apagado then return soltar_item(id, s, c, g, p, agora, "o jogo esta apagando o corpo") end
    if y < g.y - 1.5 then
        local h = chao(p.x, y, p.z, 60)
        if h then g.y = y -- ha chao la embaixo: caiu de um lugar alto, como no jogo sem o mod
        elseif h == nil then return soltar_item(id, s, c, g, { x = p.x, y = y, z = p.z }, agora, "caiu onde nao ha chao") end
        return
    end
    -- o mod trocou ou adiantou a queda dele: o ponto da animacao que solta o item pode ter ficado para tras
    if (s.queda_ini or s.mexido or s.vg_mexeu) and agora - g.t > 5 and agora - g.mexeu > 1 then soltar_item(id, s, c, g, p, agora, "a queda dele foi cortada") end
end
-- antes de apagar um corpo: primeiro o item. true = ja pode apagar
function coop_morto_some(id, s, c, agora, p)
    if not MORTO.item or itens(c) ~= 0 then return true end
    local g = s.mo
    if not g then g = { t = agora, y = p and p.y or 0, olhei = agora, px = 0, pz = 0, mexeu = agora }; s.mo = g end
    if not g.pedi then
        if not p then return true end
        soltar_item(id, s, c, g, p, agora, "o mod vai tirar o corpo")
    end
    return agora - g.pedi >= 1.5
end
-- onde deixar o corpo de quem acabou de morrer. nil = nao levar para lugar nenhum
function coop_morto_lugar(c, x, y, z)
    if not MORTO.chao then return x, y, z end
    local h = chao(x, y, z, 4)
    if h == false then return x, y, z end
    if h then return x, math.max(y, h), z end -- um pouco dentro do chao ele cairia por baixo do mapa
    local v = ultimo_bom(c)
    if v and (v.x - x) ^ 2 + (v.z - z) ^ 2 < 36 then
        local k = chao(v.x, v.y, v.z, 2.5)
        if k then return v.x, k, v.z end
    end
    if chao(x, y, z, 40) then return x, y, z end
    L(string.format("morto em %.1f %.1f %.1f, sem chao embaixo: o corpo fica com o jogo", x, y, z))
end

-- ===== 4) v121: tiro num corpo que ainda nao existe por inteiro =====
-- O crash provado em 28/12 foi um golpe copiado num corpo sem os efeitos de dano montados. Os golpes copiados ja conferem isso desde a v117; um
-- tiro, uma explosao ou a copia da granada de um amigo chegam pelo proprio jogo e nao passavam por conferencia nenhuma. true = nao deixa entrar
local ult_ruim, cru_em = -10, {} -- corpo ligado e mesmo assim sem os efeitos: desde quando
function coop_corpo_recusa(go, tipo)
    if not MORTO.cru then return false end
    local ok, e = pcall(function()
        if coop_go_vivo and not coop_go_vivo(go) then return "sem" end
        local a = go:get_address()
        if efeito_montado(go) ~= false then cru_em[a] = nil; return "pronto" end
        if not ligado(go) then return "cru" end
        cru_em[a] = cru_em[a] or os.clock()
        return os.clock() - cru_em[a] > 1.5 and "pronto" or "cru" -- a lista nunca chega neste tipo: fica como no jogo, ninguem vira imortal
    end)
    if not ok or e == "pronto" then return false end
    if os.clock() - ult_ruim > 0.5 then
        ult_ruim = os.clock()
        L("tiro em corpo que " .. (e == "cru" and "ainda nao comecou" or "ja saiu") .. " (" .. tostring(tipo) .. "): nao entrou")
        if coop_rastro then coop_rastro("tiro recusado, corpo " .. e .. " " .. tostring(tipo)) end
    end
    return true
end
