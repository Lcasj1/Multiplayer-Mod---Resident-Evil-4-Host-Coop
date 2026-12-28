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
    local _, b, m, f, fim, laco = anim(s, c, x)
    local feito
    if g.n == 1 then -- o pedido do proprio jogo: toque a acao de morrer
        feito = pcall(function() c:call("get_HeadUpdater"):call("entryDeadAction") end) and "acao de morrer" or "acao de morrer falhou"
    elseif g.n == 2 then
        feito = x.golpear(s, c, hp) and "golpe" or "golpe nao deu"
        if (hp:call("get_CurrentHitPoint") or 0) > 0 then hp:call("set_CurrentHitPoint", 0) end
        s.ultimo_hp = 0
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
    if ha < DESISTE and not g.n then return end
    local lay, b, m, f, fim, laco = anim(s, c, x)
    if not lay then return end
    local k = b * 65536 + m
    if g.k ~= k or f < fim - 1.5 then g.k, g.parou = k, nil else g.parou = g.parou or agora end
    -- uma morte propria e comprida (cai rolando, fogo, golpe de perto) toca uma vez e para no fim: essa termina sozinha
    if not laco and ha < 10 then
        if f < fim - 1.5 then return end
        local ok, r = pcall(function() return c:call("get_IsRegisteredDeadBody") end)
        if ok and r == true or agora - g.parou < 1.5 then return end -- o jogo ja guardou o corpo assim, ou acabou de parar
    end
    if (g.n or 0) >= 4 then s.vg, s.vg_ok = nil, true; return end
    return passo(id, s, c, hp, x, agora, string.format("morto ha %.1f s e nao caiu", ha < 90 and ha or 0))
end
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() vistos, n_vistos = {}, 0 end
