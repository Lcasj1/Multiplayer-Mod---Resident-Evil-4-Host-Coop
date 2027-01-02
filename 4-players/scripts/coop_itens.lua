-- RE4 Coop: itens de historia. Quando um pega um item do grupo sm7x (chaves, emblemas, tesouros),
-- v79: registros (logs) gravados no maximo a cada 2 s, todos juntos, em vez de a cada linha nova (cada gravacao
-- de arquivo custa ~1 ms no quadro; no meio do tiroteio eram varias por segundo)
if not coop_log_gravar then
    local pend, ult = {}, 0
    function coop_log_gravar(arq, t) pend[arq] = t end
    re.on_frame(function()
        if next(pend) == nil then return end
        local a = os.clock()
        if a - ult < 2 then return end
        ult = a
        for arq, t in pairs(pend) do pcall(json.dump_file, arq, t, -1) end
        pend = {}
    end)
end
-- o script avisa o parceiro, e o jogo dele coloca o mesmo item no inventario dele.
-- Usa a marca "ja pego" do proprio jogo (getItemGetFlag) para saber o que e novo.
local inv_tipos = { ["chainsaw.KeyItemInventoryController"] = "chave", ["chainsaw.TreasureInventoryController"] = "tesouro" }
local quadro, ids, pegos, base_ok = 0, nil, {}, false
local meus_novos = {}      -- itens que eu peguei nesta sessao (vao no pacote)
local recebidos = {}       -- itens que o parceiro pegou e eu ja tratei
local fila = {}            -- itens do parceiro esperando voce clicar "Receber agora"
local log = {}
local ligado = true
local function L(t) log[#log + 1] = os.date("%H:%M:%S ") .. t; if #log > 100 then table.remove(log, 1) end; coop_log_gravar("coop/itens_log.json", log) end

-- os itens que interessam: grupo sm7x do jogo
local function carregar_ids()
    ids = {}
    local td = sdk.find_type_definition("chainsaw.ItemID")
    for _, f in ipairs(td:get_fields()) do
        local n = f:get_name()
        if n:find("^it_sm74") then ids[#ids + 1] = { nome = n, v = f:get_data(nil) } end
    end
end

-- v112: chave pequena (e outras iguais que existem em varios lugares). A marca "ja pego" e uma so para todas: depois da primeira, as
-- outras nunca iam para o parceiro. Agora cada LUGAR vai por conta propria: quem pega avisa o lugar, e o jogo do outro pega o do mesmo lugar.
local lugares_de, contei_em = {}, -100 -- numero do item -> em quantos lugares do mapa existe
local fila_lugar = {}                  -- { cod, id, vez } esperando o Leon parar; { gastar = id } gasta uma chave
local function contar_lugares()
    if os.clock() - contei_em < 30 then return end
    local dm = sdk.get_managed_singleton("chainsaw.DropItemManager")
    local col = dm and dm:get_field("_DropItemContext")
    if not col then return end
    local r, n = {}, 0
    local en = col:call("get_Values"):call("GetEnumerator")
    local quais = {}
    for _, it in ipairs(ids or {}) do quais[it.v] = true end
    while en:call("MoveNext") do
        local c = en:call("get_Current")
        local sc = c and c:get_field("_SaveCur")
        local v = sc and sc:get_field("ItemID")
        if v and quais[v] then r[v] = (r[v] or 0) + 1; n = n + 1 end
    end
    if n > 0 then lugares_de, contei_em = r, os.clock() end
end
local function repetida(v) return (lugares_de[v] or 0) > 1 end
local recebendo_lugar = false
-- v115: os itens da campanha que estao na lista do coop_historia.lua vao por ESTADO (quem entra depois recebe tambem). Aqui ficam a entrega,
-- com o Leon parado, e os poucos que nao estao na lista
local function da_historia(v) return coop_historia_item ~= nil and coop_historia_item(v) end
pcall(function()
    sdk.hook(sdk.find_type_definition("chainsaw.DropItemContext"):get_method("addCount"), function(args)
        if recebendo_lugar or not ligado or not ids or sdk.to_int64(args[4]) & 1 == 0 then return end
        pcall(function()
            local add = sdk.to_int64(args[3]) & 0xFFFFFFFF
            if add < 0x80000000 then return end -- so quando sai do chao
            local c = sdk.to_managed_object(args[2])
            local sc = c:get_field("_SaveCur")
            local v = sc and sc:get_field("ItemID")
            if v and repetida(v) and coop_evento_mandar and not da_historia(v) then
                local cod = string.format("%X", math.floor(c:call("get_ID"):call("get_Code")) & 0xFFFFFFFF)
                coop_evento_mandar("ck", cod, v)
                L("peguei a chave repetida " .. v .. " do lugar " .. cod)
            end
        end)
    end, function(r) return r end)
end)
coop_evento_ao = coop_evento_ao or {}
coop_evento_ao.ck = function(cod, v)
    if not ligado or type(cod) ~= "string" or type(v) ~= "number" then return end
    for _, f in ipairs(fila_lugar) do if f.cod == cod then return end end
    fila_lugar[#fila_lugar + 1] = { cod = cod, id = v, em = os.clock(), prox = 0 }
end
function coop_itens_gastar(id, historia)
    if not ligado or da_historia(id) and not historia then return end -- dos da lista, quem faz a conta e o coop_historia.lua (gastar duas vezes tirava uma chave a mais)
    if historia then for _, f in ipairs(fila_lugar) do if f.gastar == id then return end end end
    fila_lugar[#fila_lugar + 1] = { gastar = id, historia = historia, em = os.clock(), prox = 0 }
end
function coop_itens_lugar(cod, v) coop_evento_ao.ck(cod, v) end
function coop_itens_pedir(v, nome, k)
    for _, f in ipairs(fila) do if f.v == v then return end end
    fila[#fila + 1] = { v = v, nome = nome }
    L("P" .. tostring(k) .. " ja tem " .. nome .. ": na fila")
end
local function controles()
    local inv = sdk.get_managed_singleton("chainsaw.InventoryManager")
    local out = {}
    local tabela = inv and inv:get_field("_ControllerTable")
    if not tabela then return out end
    local en = tabela:call("get_Values"):call("GetEnumerator")
    while en:call("MoveNext") do
        local c = en:call("get_Current")
        local t = c and inv_tipos[c:get_type_definition():get_full_name()]
        if t then out[t] = c end
    end
    return out
end

-- v50: o script nao cria o item. Ele acha a mesma chave no mapa daqui, pede para o proprio jogo
-- montar o item a partir dela (generateItemData) e usa o caminho de pegar do jogo (pickupItem).
-- O jeito antigo (criar o item e enfiar no inventario) gravou itens com defeito no save.
-- v60: depois de entregar a chave do parceiro, tira a mesma chave do SEU mapa pelo contador do proprio jogo
-- (addCount, o que zera quando voce mesmo pega). Assim ela some do chao e do mapa e nao da para pegar de novo.
-- Primeiro junta os itens do mapa, depois mexe (mexer no meio da lista pode estragar a leitura dela).
local function limpar_mapa(v, nome)
    local dm = sdk.get_managed_singleton("chainsaw.DropItemManager")
    local col = dm and dm:get_field("_DropItemContext")
    if not col then return 0 end
    local alvos, lugares = {}, 0
    local en = col:call("get_Values"):call("GetEnumerator")
    while en:call("MoveNext") do
        local c = en:call("get_Current")
        local sc = c and c:get_field("_SaveCur")
        local n = (sc and sc:get_field("Count")) or 0
        if sc and sc:get_field("ItemID") == v then
            lugares = lugares + 1
            if n > 0 then alvos[#alvos + 1] = { c = c, n = n } end
        end
    end
    -- v60b: chave que existe em mais de um lugar (ex: chave pequena) e item repetido de verdade:
    -- cada uma e pega separado, entao nao tira nenhuma do mapa
    -- v115: as da lista da historia so valem uma vez (a do chale existe em dois lugares, e a mesma chave): tira de todos
    if lugares > 1 and not (da_historia(v) and v ~= 119244800) then
        L(string.format("mapa: %s existe em %d lugares, nao tirei", nome, lugares))
        return 0
    end
    local tirados = 0
    for _, a in ipairs(alvos) do
        local ok, e = pcall(function() a.c:call("addCount(System.Int32, System.Boolean)", -a.n, false) end)
        local depois = nil
        pcall(function() depois = a.c:get_field("_SaveCur"):get_field("Count") end)
        L(string.format("mapa: %s qtd %d -> %s (%s)", nome, a.n, tostring(depois), ok and "ok" or tostring(e)))
        if depois == 0 then tirados = tirados + 1 end
    end
    return tirados
end

local function gerente_uso() return sdk.get_managed_singleton("chainsaw.ItemUseManager") end
local function dar_item(v, nome)
    local inv = sdk.get_managed_singleton("chainsaw.InventoryManager")
    local tem = inv:call("getItemGetFlag", v)
    -- v115: nas da historia vale a mochila (a marca "ja pego" fica ligada de uma campanha para a outra no jogo novo+)
    if da_historia(v) then
        local m = controles()["chave"]
        tem = m and (m:call("getItemCountSum(chainsaw.ItemID)", v) or 0) > 0
        if not tem and coop_historia_quer and not coop_historia_quer(v) then return "ja tinha: nao precisa mais" end -- v119: ja usei ou vendi a minha enquanto esta esperava
    end
    if tem then
        local t = limpar_mapa(v, nome)
        return t > 0 and "ja tinha, tirei do mapa" or "ja tinha"
    end
    local dm = sdk.get_managed_singleton("chainsaw.DropItemManager")
    local col = dm and dm:get_field("_DropItemContext")
    if not col then return "mapa nao carregado" end
    local en = col:call("get_Values"):call("GetEnumerator")
    local achado
    while en:call("MoveNext") do
        local c = en:call("get_Current")
        local sc = c and c:get_field("_SaveCur")
        if sc and sc:get_field("ItemID") == v and (sc:get_field("Count") or 0) > 0 then achado = c; break end
    end
    local todos = controles()
    local c = todos["chave"]
    if not c then return "sem inventario de chaves" end
    if not achado then
        if not da_historia(v) then return "nao achei essa chave no seu mapa" end
        -- v115: largada por inimigo ou dada por uma cena: nao existe no chao daqui. O jogo tem um jeito proprio de repor uma chave que falta
        -- (usa para a chave do Luis e a da moto aquatica): e ele que monta o item e poe na mochila
        local info = sdk.create_instance("chainsaw.InventoryControllersInfo", true)
        info:set_field("KeyItemInventoryController", c)
        if todos["tesouro"] then info:set_field("TreasureInventoryController", todos["tesouro"]) end
        gerente_uso():call("repareKeyItem(chainsaw.InventoryControllersInfo, chainsaw.ItemID)", info, v)
        if (c:call("getItemCountSum(chainsaw.ItemID)", v) or 0) <= 0 then return "o jogo nao repos o item" end
        pcall(function() inv:call("setItemGetFlag", v, true) end)
        pegos[v] = true
        if coop_historia_recebido then pcall(coop_historia_recebido, v) end
        return "colocado em chave, reposto pelo jogo"
    end
    local item = achado:call("generateItemData")
    if not item then return "o jogo nao montou o item" end
    local ok = c:call("pickupItem(chainsaw.Item)", item)
    if not ok then return "o jogo recusou" end
    if coop_historia_recebido then pcall(coop_historia_recebido, v) end
    pegos[v] = true
    local t = limpar_mapa(v, nome)
    return t > 0 and "colocado em chave, tirei do mapa" or "colocado em chave"
end

-- v112: uma por vez, com o Leon parado
local function atender_lugar()
    local agora = os.clock()
    for i, f in ipairs(fila_lugar) do
        if agora >= f.prox then
            if f.gastar then
                table.remove(fila_lugar, i)
                if f.historia and coop_historia_gasta and not coop_historia_gasta(f.gastar) then return end -- v119: ja saiu, ou voltou a servir
                local c = controles()["chave"]
                local n = c and c:call("getItemCountSum(chainsaw.ItemID)", f.gastar) or 0
                if n > 0 then c:call("reduceItem(chainsaw.ItemID, System.Int32)", f.gastar, 1) end
                L("chave gasta na mesma gaveta: " .. f.gastar .. " (tinha " .. tostring(n) .. ")")
                return
            end
            f.prox = agora + 15
            local col = sdk.get_managed_singleton("chainsaw.DropItemManager"):get_field("_DropItemContext")
            local n = tonumber(f.cod, 16)
            local ctx = col and col:call("ContainsKey", n) == true and col:call("get_Item", n) or nil
            local sc = ctx and ctx:get_field("_SaveCur")
            if sc then
                table.remove(fila_lugar, i)
                local tem = sc:get_field("Count") or 0
                if sc:get_field("ItemID") ~= f.id or tem <= 0 then L("chave do lugar " .. f.cod .. ": ja tinha pego"); return end
                local item, c = ctx:call("generateItemData"), controles()["chave"]
                if not item or not c then L("chave do lugar " .. f.cod .. ": o jogo nao montou"); return end
                recebendo_lugar = true
                local ok, r = pcall(function()
                    if not c:call("pickupItem(chainsaw.Item)", item) then return "o jogo recusou" end
                    ctx:call("addCount(System.Int32, System.Boolean)", -tem, false)
                    return "recebida"
                end)
                recebendo_lugar = false
                pegos[f.id] = true
                if r == "recebida" and coop_historia_recebido then pcall(coop_historia_recebido, f.id) end
                L("chave do lugar " .. f.cod .. ": " .. tostring(r))
                return
            elseif agora - f.em > 1800 then table.remove(fila_lugar, i); return end
        end
    end
end

-- posicao.lua chama esta funcao para colocar os itens no pacote
function coop_lista_itens() return meus_novos end
function coop_itens_ligado(v) if v ~= nil then ligado = v end; return ligado end

re.on_frame(function()
    quadro = quadro + 1
    if (quadro + 7) % 30 ~= 0 then return end -- v53: desencontrado das outras tarefas periodicas
    pcall(function()
        local inv = sdk.get_managed_singleton("chainsaw.InventoryManager")
        local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
        if not (inv and cm and cm:call("getPlayerContextRef")) then base_ok = false; return end
        if not ids then carregar_ids() end
        contar_lugares()
        -- 1) o que eu peguei agora
        for _, it in ipairs(ids) do
            local sim = inv:call("getItemGetFlag", it.v) == true
            if sim and not pegos[it.v] then
                pegos[it.v] = true
                if base_ok and not recebidos[it.v] and not repetida(it.v) and not da_historia(it.v) then
                    meus_novos[#meus_novos + 1] = it.v
                    if #meus_novos > 30 then table.remove(meus_novos, 1) end
                    L("eu peguei " .. it.nome)
                end
            end
        end
        if not base_ok then base_ok = true; L("itens: " .. #ids .. " itens de historia vigiados") end
        -- 2) o que os outros pegaram. Vale para os 4 uma vez so: "recebidos" e um so para todos, e a chave que eu recebi
        -- nao sai de novo no meu pacote (so quem pegou de verdade manda)
        if not ligado then return end
        for _, J in ipairs(coop_outros and coop_outros(3) or {}) do
            for _, v in ipairs(type(J.r.it) == "table" and J.r.it or {}) do
                if not recebidos[v] and not da_historia(v) then
                    -- v45: nao entrega na hora (entregar no meio de uma acao, como usar a manivela, crashou o jogo).
                    -- Fica na fila e entra com o Leon parado (ou no botao "Receber agora" do menu F10).
                    recebidos[v] = true
                    local nome = tostring(v)
                    local chave = false
                    for _, it in ipairs(ids) do if it.v == v then nome, chave = it.nome, true end end
                    if chave then
                        fila[#fila + 1] = { v = v, nome = nome }
                        L("P" .. J.k .. " pegou " .. nome .. ": na fila")
                    end
                end
            end
        end
    end)
end)

-- o menu F10 mostra quantos estao na fila e chama esta funcao no botao "Receber agora"
-- v50: entrega de volta, so de chaves (sm74), pelo caminho de pegar do jogo. Continua pela fila:
-- entra quando voce clica "Receber agora" no F10, com o Leon parado.
function coop_itens_fila() return #fila end
coop_itens_ultimo = nil
-- v115: com o jogo sem pausa, a maleta, o mapa ou uma cena podem estar abertos com o mundo andando: nada entra nem sai da mochila agora
local function mochila_ocupada()
    if coop_menu_do_jogo_aberto and coop_menu_do_jogo_aberto() then return true end
    if coop_partilha_menu_aberto and coop_partilha_menu_aberto() then return true end -- v119: a loja tambem (a pessoa pode estar vendendo a chave)
    local ok, v = pcall(function() return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true end)
    return ok and v
end
function coop_itens_receber()
    if mochila_ocupada() then return 0 end
    local entregues = 0
    local resto = {}
    for _, f in ipairs(fila) do
        local ok, res = pcall(dar_item, f.v, f.nome)
        local r = ok and res or ("erro " .. tostring(res))
        L("entregando " .. f.nome .. ": " .. r)
        if ok and (tostring(res):find("^colocado em chave") or tostring(res):find("^ja tinha")) then
            entregues = entregues + 1
        else
            resto[#resto + 1] = f
            coop_itens_ultimo = r
        end
    end
    fila = resto
    return entregues
end

-- v75: recebe sozinho. A chave entra quando o Leon esta parado de verdade ha 1 s (o jogo diz "parado", no chao,
-- sem cena, porta, escada, manivela, mira ou dano). Era isso que o "Receber agora" pedia; entregar no meio de
-- uma acao (manivela) ja derrubou o jogo, por isso as condicoes.
coop_itens_auto = true
pcall(function() local c = json.load_file("coop/itens_opcoes.json"); if c and c.auto ~= nil then coop_itens_auto = c.auto == true end end)
function coop_itens_auto_ligar(v) coop_itens_auto = v; pcall(json.dump_file, "coop/itens_opcoes.json", { auto = v }) end
local parado_desde, quadro_auto, prox_auto = nil, 0, 0
local function leon_parado(ctx)
    if coop_leon_pronto and not coop_leon_pronto(ctx) then return false end
    local function q(m) local ok, v = pcall(function() return ctx:call(m) end); return ok and v end
    if mochila_ocupada() or q("get_IsJacked") == true then return false end
    if q("get_IsIdle") ~= true or q("get_IsGround") ~= true then return false end
    for _, m in ipairs({ "get_IsEventLocked", "get_IsTerrainAction", "get_IsMoveGimmickRide", "get_IsDoorPass", "get_IsDamaging",
        "get_IsHolding", "get_IsAiming", "get_IsLadder", "get_IsBoat", "get_IsWeaponChanging", "get_IsReloading", "get_IsTalkActing" }) do
        if q(m) == true then return false end
    end
    return true
end
re.on_frame(function()
    quadro_auto = quadro_auto + 1
    if not (coop_itens_auto and #fila > 0 or #fila_lugar > 0) or quadro_auto % 10 ~= 3 then return end
    pcall(function()
        local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
        local ctx = cm and cm:call("getPlayerContextRef")
        if not ctx or not leon_parado(ctx) then parado_desde = nil; return end
        parado_desde = parado_desde or os.clock()
        if os.clock() - parado_desde < 1.0 then return end
        parado_desde = nil
        if #fila_lugar > 0 then
            local ok, e = pcall(atender_lugar)
            if not ok then recebendo_lugar = false; table.remove(fila_lugar, 1); L("chave repetida: " .. tostring(e)) end
            return
        end
        if not coop_itens_auto or os.clock() < (prox_auto or 0) then return end
        local n = coop_itens_receber()
        if n > 0 then L("recebido sozinho: " .. n) end
        -- sobrou chave que nao deu (ex.: ainda nao esta no seu mapa): tenta de novo so daqui a 15 s
        if #fila > 0 then prox_auto = os.clock() + 15 end
    end)
end)

-- save carregado ou jogo novo: o que ja foi pego e recebido vale so para a partida de antes. A lista que vai para o parceiro
-- fica so com o que este jogo ainda tem; o que ele manda volta a ser conferido (quem ja tem a chave nao recebe outra).
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    pegos, recebidos, fila, base_ok = {}, {}, {}, false
    fila_lugar, contei_em = {}, -100
    parado_desde, prox_auto = nil, 0
    local inv = sdk.get_managed_singleton("chainsaw.InventoryManager")
    local ficam = {}
    for _, v in ipairs(meus_novos) do
        local ok, tem = pcall(function() return inv:call("getItemGetFlag", v) == true end)
        if ok and tem then ficam[#ficam + 1] = v end
    end
    meus_novos = ficam
end

-- aviso discreto quando tem chave do parceiro esperando
re.on_frame(function()
    if #fila > 0 and not coop_itens_auto then
        draw.text(coop_tr and coop_tr("Chave de outro jogador esperando: F10 > Jogo > Receber agora", "Another player's key waiting: F10 > Game > Receive now") or "", 20, 340, 0xFF66CCEE)
    end
end)

