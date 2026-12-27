-- RE4 Coop v111 (4P v8): a mesma seed para todos quando quem hospeda comeca um jogo novo. O mesmo arquivo nas versoes de 2 e de 4 jogadores.
-- Antes, o convidado que comecava o jogo novo primeiro pegava a seed do jogo ANTERIOR de quem hospeda, e ficava com ela para sempre
-- (registro de 26/12: "sorteios diferentes: meu 2037653092, dele 1062971200"). Agora:
--  1. Quem hospeda ja deixa combinada a seed do PROXIMO jogo novo e a manda no pacote (campo sp), tambem na tela inicial.
--  2. O convidado que comeca antes usa essa; o que comeca depois usa a do jogo que quem hospeda ja abriu.
--  3. Se mesmo assim ficar diferente, o convidado passa para a de quem hospeda e o co-op reinicia sozinho, uma vez para cada par de jogos.
-- sp = { proxima dos inimigos, proxima das armas, proxima dos itens, estado de quem mandou, jogo aberto }
-- estado: 0 = tela inicial ou carregando, 1 = jogo novo ainda no comeco, 2 = jogo mais adiantado
local ARQ = "coop/semente_proxima.json"
local ORDEM = { al = 1, wr = 2, ia = 3 }
local prox, pares, ultimo_par = {}, {}, nil -- pares: meu jogo (guid) -> jogo de quem hospeda em que as seeds ja bateram
pcall(function()
    local d = json.load_file(ARQ)
    if type(d) ~= "table" then return end
    for k in pairs(ORDEM) do local s = type(d.p) == "table" and tonumber(d.p[k]); if s and s > 0 then prox[k] = math.floor(s) end end
    for g, t in pairs(type(d.pares) == "table" and d.pares or {}) do if type(g) == "string" and type(t) == "number" then pares[g] = math.floor(t) end end
    ultimo_par = type(d.ult) == "number" and math.floor(d.ult) or nil
end)
local function salvar()
    local n = 0
    for _ in pairs(pares) do n = n + 1 end
    if n > 60 then pares = {} end
    pcall(json.dump_file, ARQ, { p = prox, pares = pares, ult = ultimo_par })
end
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 80 then table.remove(linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/semente_log.json", linhas) end
    pcall(function() log.info("[coop_semente] " .. m) end)
end
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end

-- ===== o meu jogo =====
local COMECO = { [20100] = true, [21000] = true, [21100] = true }
local eu = { em = -10, estado = 0, tag = 0, guid = nil }
local function etiqueta(g) local h = 2166136261; for i = 1, #g do h = ((h ~ g:byte(i)) * 16777619) & 0xFFFFFFFF end; return (h % 2000000000) + 1 end
local function olhar(ja)
    if not ja and os.clock() - eu.em < 0.5 and os.clock() >= eu.em then return eu end
    eu.em, eu.estado, eu.tag, eu.guid = os.clock(), 0, 0, nil
    pcall(function()
        local c = sdk.get_managed_singleton("chainsaw.CampaignManager")
        local g = c:call("get_CampaignUniqueGuid"):call("ToString()")
        if type(g) ~= "string" or g:find("^0+%-") then return end
        eu.guid, eu.tag = g, etiqueta(g)
        if sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef") == nil then return end
        eu.estado = c:call("get_SaveCount") == 0 and COMECO[c:call("get_CurrentChapter")] == true and 1 or 2
    end)
    return eu
end
local modo, modo_em = "parado", -10
local function sessao()
    if coop_sou_host then return coop_sessao() end
    if os.clock() - modo_em > 1 then modo_em = os.clock(); pcall(function() modo = (json.load_file("coop/status.json") or {}).modo or "parado" end) end
    return modo
end

-- o jogo novo que nasceu com o mod aberto (abrir um save passa pela mesma funcao, mas de dentro do onApplyLoadedGameSaveData)
local dentro_do_save, nascido = false, nil
pcall(function()
    local t = sdk.find_type_definition("chainsaw.CampaignManager")
    sdk.hook(t:get_method("onApplyLoadedGameSaveData"), function(args) dentro_do_save, nascido = true, nil end, function(r) dentro_do_save = false; return r end)
    sdk.hook(t:get_method("initializeForStartingCampaign"), function(args) end, function(r)
        if not dentro_do_save then pcall(function() nascido = sdk.get_managed_singleton("chainsaw.CampaignManager"):call("get_CampaignUniqueGuid"):call("ToString()") end) end
        return r
    end)
end)
function coop_semente_nasceu(guid) return guid ~= nil and guid == nascido end

-- ===== quem hospeda =====
-- cada sorteio (al = inimigos, wr = armas, ia = itens) diz aqui como inventa uma seed nova e se esta ligado
coop_semente_fontes = coop_semente_fontes or {} -- chave -> { ligado = funcao, nova = funcao }
-- a seed combinada para o proximo jogo novo
function coop_semente_proxima(k)
    if prox[k] then return prox[k] end
    local f = coop_semente_fontes[k]
    local ok, s = pcall(function() return f.nova() end)
    if not ok or type(s) ~= "number" or s <= 0 then return nil end
    prox[k] = math.floor(s)
    salvar()
    return prox[k]
end
-- o jogo novo comecou com ela: a proxima e outra
function coop_semente_gasta(k) if prox[k] then prox[k] = nil; salvar() end end
local function reservada(k)
    local f = coop_semente_fontes[k]
    local ok, v = pcall(function() return f and f.ligado() end)
    return ok and v and coop_semente_proxima(k) or 0
end
coop_extras = coop_extras or {}
coop_extras.sp = function()
    local e, h = olhar(true), sessao() ~= "entrar" -- na hora: o estado e as seeds do mesmo pacote sao do mesmo jogo
    return { h and reservada("al") or 0, h and reservada("wr") or 0, h and reservada("ia") or 0, e.estado, e.tag }
end

-- ===== o convidado =====
local do_host, do_host_em, host_desde = nil, -1000, nil
function coop_semente_recebi(sp) -- o posicao.lua chama com o campo sp de cada pacote de quem hospeda (tambem os da tela inicial)
    if type(sp) ~= "table" or type(sp[5]) ~= "number" then return end
    local e, t = math.floor(tonumber(sp[4]) or 0), math.floor(sp[5])
    if not do_host or do_host.t ~= t or (do_host.e == 0) ~= (e == 0) then host_desde = os.clock() end
    do_host = { p = { al = tonumber(sp[1]) or 0, wr = tonumber(sp[2]) or 0, ia = tonumber(sp[3]) or 0 }, e = e, t = t }
    do_host_em = os.clock()
end
local function host() if do_host and os.clock() - do_host_em < 900 and os.clock() >= do_host_em then return do_host end end
local function fresco() return do_host ~= nil and os.clock() - do_host_em < 3 and os.clock() >= do_host_em end
function coop_semente_tem(k) local h = host(); return h ~= nil and (h.p[k] or 0) > 0 end -- quem hospeda tem este sorteio ligado para o proximo jogo novo
-- jogo que acabou de nascer aqui: qual seed ele leva? dele = a que vale no jogo de quem hospeda agora (0 = nenhuma). nil = esperar
function coop_semente_do_novo(k, dele)
    dele = math.floor(tonumber(dele) or 0)
    local h = host()
    if not h then return dele > 0 and dele or nil end
    local p = math.floor(h.p[k] or 0)
    if h.e == 1 and h.t ~= ultimo_par and dele > 0 then return dele end -- ele ja comecou o dele
    if p > 0 then return p end                                         -- ele ainda vai comecar: a combinada
    return dele > 0 and dele or nil
end
-- jogo aberto com uma seed diferente da de quem hospeda. true = pode passar para a dele agora
local difere, difere_de = {}, {} -- chave -> desde quando; e de quais seeds, para um caso nao herdar a espera do outro
function coop_semente_trocar_agora(k, guid, minha, dele)
    dele, minha = math.floor(tonumber(dele) or 0), math.floor(tonumber(minha) or 0)
    if not guid or dele <= 0 or dele == minha or not fresco() or do_host.e == 0 then difere[k] = nil; return false end
    local agora, caso = os.clock(), guid .. ":" .. minha .. ":" .. dele
    if not difere[k] or difere_de[k] ~= caso then difere[k], difere_de[k] = agora, caso end
    local espera = 2
    if do_host.e == 1 and pares[guid] ~= nil and pares[guid] ~= do_host.t then
        -- ele comecou um jogo novo e eu ainda estou no antigo: o normal e eu comecar o meu agora. Um jogo adiantado nunca pega a seed dele
        if olhar().estado == 2 then difere[k] = nil; return false end
        espera = 45
    -- este jogo dele e o mesmo que ja estava aberto antes de eu recomecar: ele tambem pode estar para comecar um novo
    elseif do_host.e == 1 and do_host.t == ultimo_par and pares[guid] == nil and minha > 0 and minha == math.floor(do_host.p[k] or 0) then espera = 45 end
    if agora - difere[k] < espera or agora - (host_desde or agora) < math.min(espera, 2) then return false end
    difere[k] = nil
    return true
end
function coop_semente_iguais(guid) -- as seeds dos dois jogos sao as mesmas
    if not guid or not fresco() or do_host.e == 0 or do_host.t == 0 then return end
    if pares[guid] == nil then pares[guid], ultimo_par = do_host.t, do_host.t; salvar() end -- so o primeiro: e com ele que este jogo comecou
end

-- ===== o "Reset scripts" sozinho =====
-- Quem hospeda abriu outro jogo, ou a minha seed mudou: o co-op esquece o que era do jogo anterior (o mesmo do botao Reiniciar o co-op do F10).
-- Uma vez para cada par (meu jogo, jogo dele): nao ha volta. A conexao, o personagem e as opcoes ficam.
local pedido, feitos, dele_antes = nil, {}, nil
function coop_semente_pedir_reset(motivo) pedido = pedido or { em = os.clock(), motivo = motivo } end
local aviso_ate = 0
local quadro = 0
re.on_frame(function()
    quadro = quadro + 1
    dentro_do_save = false -- garantia: o jogo nunca desenha um quadro no meio dela
    if quadro % 15 == 0 then
        local ok, e = pcall(function()
            local m = olhar()
            if sessao() ~= "entrar" then pedido, dele_antes = nil, nil; return end
            if fresco() and do_host.e > 0 and m.estado > 0 and do_host.t ~= 0 then
                if dele_antes and dele_antes ~= do_host.t then coop_semente_pedir_reset("quem hospeda abriu outro jogo") end
                dele_antes = do_host.t
            end
            if not pedido or m.estado == 0 or not fresco() or do_host.e == 0 or os.clock() - pedido.em < 1.5 or not coop_reset_agora then return end
            local ctx = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef")
            if not ctx or (coop_leon_pronto and not coop_leon_pronto(ctx)) then return end
            if sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true then return end
            local par, p = m.tag .. ":" .. do_host.t, pedido
            pedido = nil
            if (feitos[par] or 0) >= 2 then L("reinicio ja feito neste par de jogos: " .. p.motivo); return end
            feitos[par] = (feitos[par] or 0) + 1
            L("co-op reiniciado sozinho: " .. p.motivo)
            coop_reset_agora()
            aviso_ate = os.clock() + 7
        end)
        if not ok then pedido = nil; L("erro: " .. tostring(e):sub(1, 200)) end
    end
    if os.clock() < aviso_ate then
        draw.text(TR("Seeds iguais às de quem hospeda. O co-op reiniciou sozinho.", "Seeds now match the host's. The co-op reset itself."), 20, 484, 0xFF66DD66)
    end
end)
coop_semente_teste = { host = function() return do_host end, eu = olhar, pares = function() return pares, ultimo_par end, prox = function() return prox end }
