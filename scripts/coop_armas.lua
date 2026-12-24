-- RE4 Coop: armas aleatorias (opcao de quem hospeda, desligada de fabrica).
-- O jogo so deixa 4 armas de fogo no mapa da campanha (W-870, Red9, CQBR e LE 5). Com a opcao ligada, 15 armas sao
-- embaralhadas em 15 pontos: esses 4 e mais 11 onde havia um pouco de municao, polvora ou dinheiro solto no chao.
-- Cada arma aparece uma vez. O host sorteia UM numero (semente), que vai no pacote (campo wr): os dois tem a mesma arma no
-- mesmo lugar, e cada um pega a sua. O que a historia usa (chaves, lanca-foguetes do fim), as facas e o que os inimigos
-- soltam nao mudam. Quem ja tem a arma do ponto encontra ali o item normal do jogo.
-- v102: as 13 armas que a loja vende trocam de lugar na fila: quando cada uma aparece, e o preco daquele lugar da fila.
-- v104: o jogo novo comeca com qualquer uma das 15 armas no lugar da SG-09 R, com municao dela na maleta.
--
-- Como troca: so o numero do item no registro do ponto (DropItemContext._SaveCur), que e de onde o jogo tira o que voce pega,
-- e o mesmo numero no objeto da cena antes de ele nascer (DropItem.awake), que e de onde sai o modelo no chao. Nada e criado
-- (so a municao da maleta inicial, ver embaixo): pegar, guardar, espaco e save sao do proprio jogo. Um ponto que ja esta na cena nao e mexido.
-- Lido no re4.exe e nos arquivos do jogo em 24/12/2026: os 15 pontos nao tem condicao nenhuma da historia.
local VERSAO = 3 -- muda quando a conta ou a lista mudar: os dois precisam ter a mesma
local ARQ, COPIA = "coop/armas.json", "coop/armas_copia.json"
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end

-- numero do item, municao, balas no pente, nome
local ARMAS = {
    { 274837056, 112800000, 12, "Punisher" }, { 274838656, 112800000, 8, "Red9" }, { 274840256, 112800000, 9, "Blacktail" },
    { 274841856, 112800000, 18, "Matilda" }, { 274995456, 112803200, 5, "W-870" }, { 274997056, 112803200, 7, "Riot Gun" },
    { 274998656, 112803200, 12, "Striker" }, { 275155456, 112806400, 30, "TMP" }, { 275158656, 112806400, 20, "LE 5" },
    { 275475456, 112804800, 5, "SR M1903" }, { 275477056, 112804800, 10, "Stingray" }, { 275478656, 112804800, 20, "CQBR" },
    { 275635456, 112801600, 6, "Broken Butterfly" }, { 275637056, 112801600, 7, "Killer7" }, { 275795456, 112808000, 3, "Bolt Thrower" },
}
-- numero do ponto (ContextID), item e quantidade que o jogo poe ali
local PONTOS = {
    { 0x4003011E, 112800000, 7 }, { 0x400300C0, 274995456, 1 },    -- vila
    { 0x40030141, 112803200, 3 }, { 0x4003010B, 124000000, 1000 }, -- vale e fabrica
    { 0x40030123, 112800000, 10 }, { 0x40030184, 274838656, 1 },   -- cemiterio, lago
    { 0x400880DF, 117600000, 5 },                                  -- pedreira
    { 0x4002C173, 117600000, 5 }, { 0x4002C10D, 117600000, 5 }, { 0x4002C14A, 117600000, 5 }, { 0x4002C18A, 275478656, 1 }, -- castelo
    { 0x4002C135, 117600000, 5 }, { 0x400880BB, 117600000, 5 },    -- salao de baile, minas
    { 0x4008C076, 275158656, 1 }, { 0x400DC009, 117600000, 5 },    -- ilha
}
-- o jogo poe uma barra de ouro no lugar da Red9, da CQBR e da LE 5 para quem ja tem a arma: ela passa a olhar a arma sorteada
local GEMEO = { [0x400301EA] = 0x40030184, [0x4002C1C9] = 0x4002C18A, [0x4004415A] = 0x4008C076 }
-- a arma do comeco no jogo normal
local SG = { 274835456, 112800000, 10, "SG-09 R" }
-- v104: quantas colunas cada arma ocupa na maleta (todas cabem em 2 linhas; a maleta do comeco tem 7 linhas e 10 colunas)
local COLUNAS = { [274995456] = 8, [274997056] = 8, [274998656] = 5, [275158656] = 6, [275475456] = 9, [275477056] = 7, [275478656] = 7, [275795456] = 4 }
-- v104: municao que vai junto na maleta: colunas de cada caixa e quanto vem em cada uma (nunca mais do que o jogo deixa empilhar).
-- Mais do que a SG-09 R do jogo: so quem tem uma pistola acha municao de pistola nos inimigos, e a das outras cai bem menos.
local CAIXAS = {
    [112800000] = { 2, 10 }, [112803200] = { 2, 15, 10 }, [112804800] = { 2, 15, 10 }, [112806400] = { 2, 120, 30 },
    [112801600] = { 2, 10, 10 }, [112808000] = { 3, 10, 10 },
}
-- v102: as armas que a loja vende por pesetas: item, a partir de qual novidade da loja aparece, preco de compra e de venda.
-- (Punisher e Matilda sao da troca por espinelio, e a faca, o lanca-foguetes e o resto tem regra propria: nao mudam.)
local LOJA = {
    { 274838656, 4, 14000, 7000 }, { 274840256, 6, 24000, 12000 }, { 274995456, 1, 12000, 6000 }, { 274997056, 5, 28000, 14000 },
    { 274998656, 9, 38000, 19000 }, { 275155456, 2, 10000, 5000 }, { 275158656, 13, 35000, 17500 }, { 275475456, 1, 12000, 6000 },
    { 275477056, 6, 30000, 15000 }, { 275478656, 10, 40000, 20000 }, { 275635456, 6, 42000, 21000 }, { 275637056, 12, 77700, 38850 },
    { 275795456, 1, 10000, 5000 },
}
local ARMA, PONTO = { [SG[1]] = SG }, {}
for i, a in ipairs(ARMAS) do ARMA[a[1]] = a end
for i, p in ipairs(PONTOS) do PONTO[p[1]] = i end

-- ===== a conta (nada do jogo aqui dentro: da o mesmo resultado nos dois PCs) =====
local function numero(s)
    local h = 2166136261
    for i = 1, #s do h = ((h ~ s:byte(i)) * 16777619) & 0xFFFFFFFF end
    h = ((h ~ (h >> 15)) * 2246822519) & 0xFFFFFFFF
    h = ((h ~ (h >> 13)) * 3266489917) & 0xFFFFFFFF
    return h ~ (h >> 16)
end
local function dado(n, ...) return numero(table.concat({ ... }, "|")) % n + 1 end
local sorteios = {}
local function sorteio(semente) -- lista: ponto -> arma; nenhum dos 4 pontos de arma do jogo fica com a dele
    semente = math.floor(semente)
    if sorteios[semente] then return sorteios[semente] end
    local l
    for vez = 1, 200 do
        l = { table.unpack(ARMAS) }
        for i = #l, 2, -1 do
            local k = dado(i, semente, "arma", vez, i)
            l[i], l[k] = l[k], l[i]
        end
        local igual = false
        for i, p in ipairs(PONTOS) do if l[i][1] == p[2] then igual = true end end
        if not igual then break end
    end
    sorteios[semente] = l
    return l
end

local function inicial(semente) return ARMAS[dado(#ARMAS, math.floor(semente), "inicial")] end
local function inicial_v102(semente) return ARMAS[dado(4, math.floor(semente), "inicial")] end -- jogo comecado na v102: so pistolas
local function fila_da_loja(semente) -- lista: arma i da LOJA -> de quem ela pega o lugar na fila e o preco
    local l = {}
    for i = 1, #LOJA do l[i] = i end
    for i = #l, 2, -1 do
        local k = dado(i, math.floor(semente), "loja", i)
        l[i], l[k] = l[k], l[i]
    end
    return l
end

-- ===== o que esta ligado, e a semente de cada campanha =====
local dados = { ligado = false, saves = {} } -- saves: guid -> { s = semente, on = valendo }
pcall(function()
    local d = json.load_file(ARQ) or json.load_file(COPIA)
    if type(d) ~= "table" then return end
    dados.ligado = d.ligado == true
    for g, s in pairs(type(d.saves) == "table" and d.saves or {}) do
        if type(s) == "table" and type(s.s) == "number" and s.s > 0 then dados.saves[g] = { s = math.floor(s.s), on = s.on == true } end
    end
end)
local function salvar() pcall(json.dump_file, ARQ, dados); pcall(json.dump_file, COPIA, dados) end
local linhas = {}
pcall(function() local v = json.load_file("coop/armas_log.json"); if type(v) == "table" and #v > 3 then json.dump_file("coop/armas_log_antes.json", v) end end)
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 200 then table.remove(linhas, 41) end
    if coop_log_gravar then coop_log_gravar("coop/armas_log.json", linhas) end
end

local quadro, erros, pausado = 0, 0, false
local campanha, ativo = nil, nil       -- guid aberto; semente valendo nele, ou nil (itens do jogo)
local dito, pego, visto = {}, {}, {}   -- ponto -> o que ja foi anotado nesta campanha
local aviso, aviso_ate = nil, 0
local function avisar(t, seg) aviso, aviso_ate = t, os.clock() + (seg or 10) end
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
    if type(r.wr) ~= "table" then return false end
    return { v = tonumber(r.wr[1]), on = tonumber(r.wr[2]) or -1, s = math.floor(tonumber(r.wr[3]) or 0) }
end
coop_extras = coop_extras or {}
coop_extras.wr = function() return { VERSAO, not campanha and -1 or ativo and not pausado and 1 or 0, ativo or 0 } end

-- ===== os pontos no jogo =====
local function gerente(n) return sdk.get_managed_singleton("chainsaw." .. n) end
local function em_u32(v) return math.floor(v) & 0xFFFFFFFF end
local function contexto(dm, codigo)
    local col = dm and dm:get_field("_DropItemContext")
    if not col or col:call("ContainsKey", codigo) ~= true then return nil end
    return col:call("get_Item", codigo)
end
local function na_cena(dm, codigo)
    local col = dm:get_field("_DropItem")
    return col ~= nil and col:call("ContainsKey", codigo) == true
end
local function ja_teve(id) return gerente("InventoryManager"):call("getItemGetFlag", id) == true end
-- { item, quantidade, municao, balas } que este ponto deve ter agora
local function certo(i, ini)
    if ativo then
        local a = sorteio(ativo)[i]
        if not ja_teve(a[1]) then return a[1], 1, a[2], a[3], a[4] end
        -- a arma deste ponto e a que ele ganhou no comeco: aqui fica a pistola que ele nao ganhou
        if (a == inicial(ativo) or a == inicial_v102(ativo)) and not ja_teve(SG[1]) then return SG[1], 1, SG[2], SG[3], SG[4] end
    end
    return ini:get_field("ItemID"), ini:get_field("Count"), ini:get_field("AmmoItemID"), ini:get_field("AmmoCount"), nil
end
-- poe no registro o que o ponto deve ter. Devolve o numero do item que esta valendo, ou nil se o ponto nao e nosso ou ja foi pego
local function acertar(dm, i)
    local codigo = PONTOS[i][1]
    local c = contexto(dm, codigo)
    local ini, cur = c and c:get_field("_SaveInit"), c and c:get_field("_SaveCur")
    if not ini or not cur then return nil end
    -- so mexe se o ponto e mesmo o que esta na lista (outra campanha pode usar o mesmo numero para outra coisa)
    if ini:get_field("ItemID") ~= PONTOS[i][2] or ini:get_field("Count") ~= PONTOS[i][3] then return nil end
    local tem, qtd = cur:get_field("ItemID"), cur:get_field("Count")
    if qtd <= 0 or cur:call("get_IsDeleted") == true then
        if ARMA[tem] and not pego[i] then pego[i] = ARMA[tem][4]; if dito[i] then L("pego: " .. ARMA[tem][4]) end end
        return nil
    end
    if tem ~= PONTOS[i][2] and not ARMA[tem] then return nil end -- outro mod mexeu aqui
    local id, n, mun, balas, nome = certo(i, ini)
    if tem ~= id or qtd ~= n or cur:get_field("AmmoCount") ~= balas or cur:get_field("AmmoItemID") ~= mun then
        cur:set_field("ItemID", id)
        cur:set_field("Count", n)
        cur:set_field("AmmoItemID", mun)
        cur:set_field("AmmoCount", balas)
        if cur:get_field("ItemID") ~= id then error("o jogo nao aceitou a troca") end
        local t = string.format("%X: ", codigo) .. (nome or "item do jogo")
        if dito[i] ~= t then dito[i] = t; L(t) end
    end
    return id
end
local conferir_campanha
local ult_dele, ult_em = nil, -100
-- o objeto da cena vai nascer: o modelo sai do numero que esta nele
local function nascendo(d)
    local cid = d:get_field("_ID")
    if not cid then return end
    local codigo = em_u32(cid:call("get_Code"))
    local par = GEMEO[codigo]
    local i = PONTO[codigo] or (par and PONTO[par])
    if not i then return end
    conferir_campanha() -- ao abrir um save, os itens podem nascer antes da conferencia de todo quadro
    if not campanha or not dados.saves[campanha] then return end
    local dm = gerente("DropItemManager")
    if par then
        local c = ativo and contexto(dm, par)
        local cur = c and c:get_field("_SaveCur")
        local id = cur and cur:get_field("ItemID")
        if id and ARMA[id] then d:set_field("_WaitGetItemID", id) end
        return
    end
    local id = acertar(dm, i)
    local it = id and d:get_field("_ItemData")
    if it and it:get_field("ItemID") ~= id then it:set_field("ItemID", id) end
end

-- ===== a arma do comeco =====
-- Ao comecar um jogo novo, o jogo guarda a maleta inicial de cada personagem (InventoryManager.setupInitialSetting) e so depois cria
-- o Leon com uma COPIA dela. Entre uma coisa e outra, o numero da arma muda. A copia procura sozinha tudo o que e daquela arma;
-- com a categoria da primeira melhoria em -1 (o "vazio" do jogo) ela tambem monta as melhorias do zero para a arma certa.
-- v104: a lista da maleta inicial vira uma lista nova, com as mesmas coisas e mais as caixas de municao. O spray vai para o lado da arma.
local comecou_sem = nil -- campanha que comecou agora sem semente (convidado sem sinal do host): a arma ficou a do jogo
local LEON = 2151681952
local function maleta_inicial()
    local en = gerente("InventoryManager"):get_field("_InitialInventoryTable"):call("get_Values"):call("GetEnumerator")
    while en:call("MoveNext") do
        local d = en:call("get_Current")
        if d and d:get_type_definition():get_full_name() == "chainsaw.InventorySaveData" and em_u32(d:get_field("ContextID"):call("get_Code")) == LEON then return d end
    end
end
local SPRAY, FACA = 114416000, 276435456
local function lugar(v) local p = v:get_field("SlotIndex"); return p:get_field("Row"), p:get_field("Column") end
local function por_em(v, linha, coluna)
    local o = sdk.find_type_definition("chainsaw.InventoryItemSaveData"):get_field("SlotIndex"):get_offset_from_base()
    local l, c = lugar(v)
    if (v:read_dword(o) ~ l) & 0xFFFFFFFF ~= 0 or (v:read_dword(o + 4) ~ c) & 0xFFFFFFFF ~= 0 then error("lugar na maleta: campo em outro ponto") end
    v:write_dword(o, linha); v:write_dword(o + 4, coluna)
    l, c = lugar(v)
    if l ~= linha or c ~= coluna then error("lugar na maleta: nao aceitou") end
end
local function caixa_nova(id, n, coluna)
    local x = sdk.create_instance("chainsaw.Item"):add_ref()
    x:call(".ctor(chainsaw.ItemID, System.Int32)", id, n)
    if x:get_field("_ItemId") ~= id or x:get_field("_CurrentItemCount") ~= n then error("municao nao aceita: " .. id .. " x" .. tostring(x:get_field("_CurrentItemCount"))) end
    local v = sdk.create_instance("chainsaw.InventoryItemSaveData"):add_ref()
    v:call(".ctor()")
    v:set_field("Item", x)
    v:set_field("SlotType", 0)
    v:set_field("CurrDirection", 0)
    if v:get_field("SlotType") ~= 0 or v:get_field("CurrDirection") ~= 0 or not v:get_field("Item") then error("caixa de municao nao aceita") end
    por_em(v, 2, coluna)
    return v
end
local function lista_nova(t)
    local l = sdk.create_managed_array("chainsaw.InventoryItemSaveData", #t):add_ref()
    for i, v in ipairs(t) do l[i - 1] = v end
    for i, v in ipairs(t) do
        local e = l:get_size() == #t and l:get_element(i - 1)
        if not e or e:get_field("Item"):get_field("_ItemId") ~= v:get_field("Item"):get_field("_ItemId") then error("lista da maleta nao aceita") end
    end
    return l
end
local function trocar_inicial()
    local d = maleta_inicial()
    if not d then return end
    local quer = ativo and inicial(ativo) or SG
    local itens = d:get_field("InventoryItems")
    -- so mexe se for a maleta do comeco do jogo: uma arma, o spray, a faca e, se ja teve sorteio nesta sessao, a municao que eu pus
    local arma, spray, resto, minhas, estranha = nil, nil, {}, 0, false
    for i = 0, itens:get_size() - 1 do
        local v = itens:get_element(i)
        local x = v and v:get_field("Item")
        local id = x and x:get_field("_ItemId")
        local l, c = 0, 0
        if x then l, c = lugar(v) end
        if ARMA[id] and not arma and l == 0 and c == 0 and x:get_type_definition():get_full_name() == "chainsaw.WeaponItem" then arma = v; resto[#resto + 1] = v
        elseif id == SPRAY and not spray and l == 0 then spray = v; resto[#resto + 1] = v
        elseif id == FACA and l == 2 and c == 0 then resto[#resto + 1] = v
        elseif CAIXAS[id] and l == 2 and c >= 3 then minhas = minhas + 1
        else estranha = true end
    end
    local tem = arma and arma:get_field("Item"):get_field("_ItemId")
    if quer == SG and minhas == 0 and (tem == SG[1] or not arma) then return end
    local w = arma and arma:get_field("Item")
    local niveis = w and w:get_field("_CustomLevelInWeapon"):get_field("_CommonLevelInWeapon")
    local nivel = niveis and niveis:call("get_Count") > 0 and niveis:call("get_Item", 0)
    if estranha or not nivel then L("arma inicial: a maleta nao e a que eu conheco; ficou a do jogo"); return end
    local function por(a, lista)
        if spray then por_em(spray, 0, math.max(3, COLUNAS[a[1]] or 3)) end
        nivel:set_field("_CommonCustomCategory", a == SG and 0 or -1)
        w:set_field("_ItemId", a[1])
        w:set_field("_CurrentAmmo", a[2])
        w:set_field("_CurrentAmmoCount", a[3])
        local at = d:get_field("ShortcutInfos")
        for i = 0, at:get_size() - 1 do
            local k = at:get_element(i)
            if ARMA[k:get_field("ItemId")] then k:set_field("ItemId", a[1]) end
        end
        if lista then d:set_field("InventoryItems", lista) end
        if w:get_field("_ItemId") ~= a[1] or lista and d:get_field("InventoryItems"):get_size() ~= lista:get_size() then error("o jogo nao aceitou a arma") end
    end
    -- a lista sem municao nenhuma: para a SG-09 R, e para voltar atras se algo nao der certo
    local limpa = minhas > 0 and lista_nova(resto) or itens
    if quer ~= SG then
        local ok, e = pcall(function()
            local t, coluna, cx = { table.unpack(resto) }, 3, CAIXAS[quer[2]]
            for i = 2, #cx do t[#t + 1] = caixa_nova(quer[2], cx[i], coluna); coluna = coluna + cx[1] end
            por(quer, lista_nova(t))
        end)
        if ok then L("arma inicial: " .. quer[4] .. ", com municao: " .. table.concat(CAIXAS[quer[2]], " + ", 2)); return end
        por(SG, limpa)
        L("arma inicial: nao deu para por " .. quer[4] .. " (" .. tostring(e):sub(1, 160) .. "); ficou a SG-09 R")
        return
    end
    por(SG, limpa)
    L("arma inicial: " .. SG[4])
end

-- ===== v102: a loja =====
-- A loja monta a lista toda vez que abre, lendo de uma tabela na memoria quando cada arma aparece e quanto custa. So esses numeros
-- trocam de lugar entre as 13 armas (preco de compra e de venda juntos: comprar e revender nunca da lucro). Nada disso vai no save.
-- Se a tabela nao tiver exatamente os numeros do jogo (outro mod de precos, Separate Ways), a loja fica como esta.
local loja_dita, loja_estranha = nil, false
local function ficha(tab, id)
    if tab:call("ContainsKey", id) ~= true then return nil end
    local d = tab:call("get_Item", id)
    local u, p = d:get_field("<UnlockSetting>k__BackingField"), d:get_field("<PriceSettings>k__BackingField")
    if not u or not p or p:call("get_Count") ~= 1 or u:get_field("_UnlockCondition") ~= 2 then return nil end
    return u, p:call("get_Item", 0):get_field("_Price")
end
local function chave_loja(a, b, c) return a .. ":" .. b .. ":" .. c end
local function loja()
    local g = gerente("InGameShopManager")
    local tab = g and g:get_field("_ShopItemSettingTable")
    if not tab or tab:call("ContainsKey", LOJA[1][1]) ~= true or g:call("get_IsShopFlowBusy") == true then return end -- aberta: espera fechar
    local f, conta = {}, {}
    for _, a in ipairs(LOJA) do local k = chave_loja(a[2], a[3], a[4]); conta[k] = (conta[k] or 0) + 1 end
    for i, a in ipairs(LOJA) do
        local u, p = ficha(tab, a[1])
        local k = u and p and chave_loja(u:get_field("_UnlockTiming"), p:get_field("_PurchasePrice"), p:get_field("_SellingPrice"))
        if not k or (conta[k] or 0) == 0 then
            if not loja_estranha then loja_estranha = true; L("loja: os numeros nao sao os do jogo (" .. a[1] .. " " .. tostring(k) .. "); nao mexo") end
            return
        end
        conta[k] = conta[k] - 1
        f[i] = { u, p, k }
    end
    loja_estranha = false
    local fila, n = ativo and fila_da_loja(ativo), 0
    for i in ipairs(LOJA) do
        local v = LOJA[fila and fila[i] or i]
        if f[i][3] ~= chave_loja(v[2], v[3], v[4]) then
            f[i][1]:set_field("_UnlockTiming", v[2])
            f[i][2]:set_field("_PurchasePrice", v[3])
            f[i][2]:set_field("_SellingPrice", v[4])
            n = n + 1
        end
    end
    local q = ativo or 0
    if n > 0 and loja_dita ~= q then
        loja_dita = q
        if not ativo then L("loja: de volta ao normal"); return end
        local t = {}
        for i, a in ipairs(LOJA) do t[i] = string.format("%s %d %d", ARMA[a[1]][4], LOJA[fila[i]][2], LOJA[fila[i]][3]) end
        L("loja: " .. table.concat(t, ", "))
    end
end

local ganchos = false
local function por_ganchos()
    if ganchos then return end
    ganchos = true
    local ok, e = pcall(function()
        sdk.hook(sdk.find_type_definition("chainsaw.DropItem"):get_method("awake"), function(args)
            if pausado then return end
            local ok2, e2 = pcall(function() nascendo(sdk.to_managed_object(args[2])) end)
            if not ok2 then erro("nascer", e2) end
        end, function(r) return r end)
    end)
    L("gancho: " .. (ok and "ok" or tostring(e)))
    if not ok then pausado = true end
    local ok3, e3 = pcall(function()
        sdk.hook(sdk.find_type_definition("chainsaw.InventoryManager"):get_method("setupInitialSetting"), function() end, function(r)
            if not pausado then
                local ok2, e2 = pcall(function()
                    conferir_campanha() -- a campanha nova ja tem numero aqui
                    comecou_sem = not ativo and sessao() == "entrar" and campanha or nil
                    trocar_inicial()
                    loja()
                end)
                if not ok2 then erro("comecar", e2) end
            end
            return r
        end)
    end)
    if not ok3 then L("gancho do comeco: " .. tostring(e3)) end
end

-- os pontos que nao estao na cena: acerta o registro. Os que estao: so confere que o modelo e o registro dizem a mesma coisa
local function varrer()
    if pausado or not campanha or not dados.saves[campanha] then return end
    local dm = gerente("DropItemManager")
    if not dm or dm:get_field("_HasInitialized") ~= true then return end
    for i, p in ipairs(PONTOS) do
        if not na_cena(dm, p[1]) then
            visto[i] = nil
            acertar(dm, i)
        else
            local primeira = not visto[i]
            visto[i] = true
            local d = dm:get_field("_DropItem"):call("get_Item", p[1])
            local it, c = d and d:get_field("_ItemData"), contexto(dm, p[1])
            local cur = c and c:get_field("_SaveCur")
            if it and cur and cur:get_field("Count") > 0 then
                local m, r = it:get_field("ItemID"), cur:get_field("ItemID")
                -- o save entrou depois de o objeto nascer: o registro voltou ao do jogo (ou sem as balas) e o modelo e o da arma
                local a = ativo and ARMA[m]
                if a and (m ~= r or cur:get_field("AmmoCount") ~= a[3]) and m == certo(i, c:get_field("_SaveInit")) then
                    cur:set_field("ItemID", m); cur:set_field("Count", 1); cur:set_field("AmmoItemID", a[2]); cur:set_field("AmmoCount", a[3])
                    L(string.format("%X: %s (registro acertado depois do save)", p[1], a[4]))
                elseif primeira and m ~= r then L(string.format("%X: modelo %d e registro %d diferentes; o que se pega e o registro", p[1], m, r))
                elseif primeira and ARMA[r] then L(string.format("%X: na cena, %s", p[1], ARMA[r][4])) end
            end
        end
    end
end

-- ===== qual semente vale na campanha aberta =====
local function semente_nova() return numero(tostring(os.time()) .. ":" .. tostring(os.clock()) .. ":" .. tostring(campanha)) % 1000000000 + 1 end
local function valer(s, on, motivo)
    local g = dados.saves[campanha]
    if g and g.s == s and g.on == on then return end
    dados.saves[campanha] = { s = s, on = on }
    salvar()
    ativo = on and s or nil
    if on then por_ganchos() end
    dito, visto = on and {} or dito, {}
    L((on and "ligado, semente " .. s or "desligado") .. " (" .. motivo .. ")")
    local ok, e = pcall(varrer)
    if not ok then erro("varrer", e) end
    ok, e = pcall(loja)
    if not ok then erro("loja", e) end
    if on then avisar(TR("Armas aleatórias ligadas. Os pontos perto de você mudam quando você sair da área e voltar.", "Random guns are on. Spots near you change once you leave the area and come back."), 9)
    else avisar(TR("Armas aleatórias desligadas. As que vocês já pegaram continuam com vocês.", "Random guns are off. You keep the ones you already picked up."), 9) end
end
conferir_campanha = function()
    local ok, g = pcall(function() return gerente("CampaignManager"):call("get_CampaignUniqueGuid"):call("ToString()") end)
    if not ok or type(g) ~= "string" or g:find("^0+%-") then g = nil end
    if g ~= campanha then
        campanha, dito, pego, visto = g, {}, {}, {}
        local s = g and dados.saves[g]
        ativo = s and s.on and s.s or nil
        if g then L("campanha " .. g:sub(1, 8) .. (ativo and ", semente " .. ativo or ", itens do jogo")) end
        if ativo then por_ganchos() end
    end
    if not campanha then return end
    local s = dados.saves[campanha]
    if sessao() == "entrar" then
        local d = dele()
        -- a tela de carregar o jogo novo segura os pacotes por uns segundos: vale o ultimo sinal do host, por ate 1 minuto
        if d == nil and os.clock() - ult_em < 60 then d = ult_dele end
        if not d or d.v ~= VERSAO then return end
        if d.on == 1 and d.s > 0 then valer(d.s, true, "do host")
        elseif d.on == 0 and s and s.on then valer(s.s, false, "o host desligou") end
    elseif dados.ligado and not s then valer(semente_nova(), true, "sorteada aqui") end
end

re.on_frame(function()
    quadro = quadro + 1
    if quadro % 30 == 11 then
        local ok, e = pcall(conferir_campanha)
        if not ok then erro("campanha", e) end
    elseif quadro % 60 == 26 then
        local ok, e = pcall(varrer)
        if not ok then erro("varrer", e) elseif erros > 0 then erros = erros - 1 end -- so para se o erro nao passar
    end
    -- desligado e nunca usado: nem olha a loja
    if quadro % 120 == 41 and not pausado and campanha and next(dados.saves) then
        local ok, e = pcall(loja)
        if not ok then erro("loja", e) end
    end
    if aviso and os.clock() < aviso_ate then draw.text(aviso, 20, 460, 0xFF66DD66) end
end)
-- o convidado nao liga nada, mas precisa do gancho antes de comecar o jogo novo: o sinal do host poe
if dados.ligado or next(dados.saves) then por_ganchos() end
re.on_frame(function()
    if quadro % 30 ~= 3 or sessao() ~= "entrar" then return end
    local d = dele()
    if d then ult_dele, ult_em = d, os.clock() end
    if d and d.v == VERSAO and d.on == 1 then por_ganchos() end
end)

-- ===== menu (F10 > Inimigos) =====
function coop_armas_menu(U)
    U.cartao("ini_armas", TR("Armas aleatórias", "Random guns"), function()
        local d, s = dele(), campanha and dados.saves[campanha]
        if sessao() == "entrar" then
            U.info(ativo and TR("Quem hospeda ligou.", "The host turned this on.") or TR("Só quem hospeda liga esta opção.", "Only the host can turn this on."))
        else
            local v0 = dados.ligado
            if s then v0 = s.on end
            local m, v = U.chave("armas", TR("Embaralhar as armas", "Shuffle the guns"),
                TR("Muda as armas do mapa, a arma inicial e a ordem e o preço das armas da loja.", "Changes the guns on the map, the starting gun, and the order and price of the guns in the shop."), v0)
            if m then
                dados.ligado = v; salvar()
                if v then por_ganchos() end -- ligado na tela inicial: o jogo novo ja comeca com a arma sorteada
                if campanha and (v or s) then valer(s and s.s or semente_nova(), v, "pelo menu") end
            end
        end
        if pausado then U.info(TR("Parou nesta sessão por causa de um erro. Reinicie o jogo.", "Stopped for this session because of an error. Restart the game."), U.VERMELHO); return end
        if not ativo then return end
        local n = 0
        for _ in pairs(pego) do n = n + 1 end
        U.info(TR("Vocês encontram as mesmas armas nos mesmos lugares, e cada um pega a sua. Se você já tem a arma, ali fica o item normal.", "You both find the same guns in the same places, and each of you picks up your own. If you already have that gun, the regular item is there instead."))
        U.info(TR("A arma inicial vem com munição e só muda em jogo novo. Conectem antes, e quem hospeda começa primeiro.", "The starting gun comes with ammo and only changes in a new game. Connect first, and let the host start first."))
        if comecou_sem and comecou_sem == campanha then
            U.info(TR("Você começou sem o sinal do host, então ficou com a pistola normal.", "You started without the host's signal, so you got the regular pistol."), U.AMARELO)
        end
        U.info(TR("Armas que você já achou no mapa: ", "Guns you've found on the map: ") .. n .. " / " .. #ARMAS, U.VERDE)
        if d == false or (d and d.v ~= VERSAO) then
            U.info(TR("Seu parceiro está numa versão antiga do mod e não recebe as armas aleatórias.", "Your partner has an older version of the mod and doesn't get the random guns."), U.VERMELHO)
        elseif d and d.on == 1 and d.s == ativo then
            U.info(TR("Seu parceiro está com as mesmas armas.", "Your partner has the same guns."), U.VERDE)
        end
    end)
end

-- textos nos outros idiomas (o coop_idiomas.lua carrega depois deste)
local IDI = {
    ["Random guns"] = { "Armas aleatorias", "Armes aléatoires", "Zufällige Waffen", "Armi casuali", "Случайное оружие" },
    ["Shuffle the guns"] = { "Mezclar las armas", "Mélanger les armes", "Waffen mischen", "Mescola le armi", "Перемешать оружие" },
    ["Changes the guns on the map, the starting gun, and the order and price of the guns in the shop."] = { "Cambia las armas del mapa, el arma inicial y el orden y el precio de las armas de la tienda.", "Change les armes de la carte, l'arme de départ, et l'ordre et le prix des armes de la boutique.", "Ändert die Waffen auf der Karte, die Startwaffe sowie Reihenfolge und Preis der Waffen beim Händler.", "Cambia le armi sulla mappa, l'arma iniziale, e l'ordine e il prezzo delle armi nel negozio.", "Меняет оружие на карте, стартовое оружие, а также порядок и цену оружия в магазине." },
    ["The starting gun comes with ammo and only changes in a new game. Connect first, and let the host start first."] = { "El arma inicial viene con munición y solo cambia en una partida nueva. Conectaos antes, y que empiece primero el anfitrión.", "L'arme de départ vient avec des munitions et ne change que dans une nouvelle partie. Connectez-vous avant, et l'hôte commence en premier.", "Die Startwaffe kommt mit Munition und ändert sich nur in einem neuen Spiel. Verbindet euch vorher, und der Host fängt zuerst an.", "L'arma iniziale arriva con le munizioni e cambia solo in una nuova partita. Connettetevi prima, e l'host inizia per primo.", "Стартовое оружие идёт с патронами и меняется только в новой игре. Сначала подключитесь, и первым начинает хост." },
    ["You started without the host's signal, so you got the regular pistol."] = { "Empezaste sin la señal del anfitrión, así que tienes la pistola normal.", "Tu as commencé sans le signal de l'hôte, tu as donc le pistolet normal.", "Du hast ohne das Signal des Hosts angefangen und hast deshalb die normale Pistole.", "Hai iniziato senza il segnale dell'host, quindi hai la pistola normale.", "Ты начал без сигнала хоста, поэтому у тебя обычный пистолет." },
    ["The host turned this on."] = { "El anfitrión lo activó.", "L'hôte l'a activé.", "Der Host hat es aktiviert.", "L'host l'ha attivato.", "Хост включил это." },
    ["You both find the same guns in the same places, and each of you picks up your own. If you already have that gun, the regular item is there instead."] = { "Los dos encuentran las mismas armas en los mismos lugares, y cada uno recoge la suya. Si ya tienes el arma, ahí está el objeto normal.", "Vous trouvez les mêmes armes aux mêmes endroits, et chacun prend la sienne. Si tu as déjà l'arme, l'objet normal est là à la place.", "Ihr findet dieselben Waffen an denselben Orten, und jeder nimmt seine eigene. Hast du die Waffe schon, liegt dort der normale Gegenstand.", "Trovate le stesse armi negli stessi punti e ognuno prende la sua. Se hai già l'arma, lì c'è l'oggetto normale.", "Вы оба находите одно и то же оружие в одних местах, и каждый берёт своё. Если оружие у тебя уже есть, там лежит обычный предмет." },
    ["Guns you've found on the map: "] = { "Armas que encontraste en el mapa: ", "Armes trouvées sur la carte : ", "Auf der Karte gefundene Waffen: ", "Armi trovate sulla mappa: ", "Найдено оружия на карте: " },
    ["Your partner has the same guns."] = { "Tu compañero tiene las mismas armas.", "Ton partenaire a les mêmes armes.", "Dein Partner hat dieselben Waffen.", "Il tuo compagno ha le stesse armi.", "У напарника то же оружие." },
    ["Your partner has an older version of the mod and doesn't get the random guns."] = { "Tu compañero tiene una versión antigua del mod y no recibe las armas aleatorias.", "Ton partenaire a une ancienne version du mod et ne reçoit pas les armes aléatoires.", "Dein Partner hat eine ältere Mod-Version und bekommt die zufälligen Waffen nicht.", "Il tuo compagno ha una versione vecchia della mod e non riceve le armi casuali.", "У напарника старая версия мода, и он не получает случайное оружие." },
    ["Stopped for this session because of an error. Restart the game."] = { "Se detuvo en esta sesión por un error. Reinicia el juego.", "Arrêté pour cette session à cause d'une erreur. Redémarre le jeu.", "Für diese Sitzung wegen eines Fehlers gestoppt. Starte das Spiel neu.", "Fermato per questa sessione a causa di un errore. Riavvia il gioco.", "Остановлено на этот сеанс из-за ошибки. Перезапусти игру." },
    ["Random guns are on. Spots near you change once you leave the area and come back."] = { "Armas aleatorias activadas. Los puntos cercanos cambian cuando salgas de la zona y vuelvas.", "Armes aléatoires activées. Les points proches changent quand tu quittes la zone et reviens.", "Zufällige Waffen sind an. Orte in deiner Nähe ändern sich, wenn du das Gebiet verlässt und zurückkommst.", "Armi casuali attive. I punti vicini cambiano quando esci dalla zona e torni.", "Случайное оружие включено. Места рядом изменятся, когда ты уйдёшь и вернёшься." },
    ["Random guns are off. You keep the ones you already picked up."] = { "Armas aleatorias desactivadas. Conservas las que ya recogiste.", "Armes aléatoires désactivées. Tu gardes celles que tu as déjà prises.", "Zufällige Waffen sind aus. Bereits gefundene behältst du.", "Armi casuali disattivate. Tieni quelle che hai già preso.", "Случайное оружие выключено. То, что уже подобрано, остаётся." },
}
local idi_feito = false
re.on_frame(function()
    if idi_feito or type(coop_idiomas_txt) ~= "table" then return end
    idi_feito = true
    for k, v in pairs(IDI) do if not coop_idiomas_txt[k] then coop_idiomas_txt[k] = v end end
end)
if coop_armas_teste then
    coop_armas_teste.sorteio, coop_armas_teste.PONTOS, coop_armas_teste.ARMAS, coop_armas_teste.GEMEO = sorteio, PONTOS, ARMAS, GEMEO
    coop_armas_teste.inicial, coop_armas_teste.fila, coop_armas_teste.LOJA, coop_armas_teste.SG = inicial, fila_da_loja, LOJA, SG
    coop_armas_teste.inicial_v102, coop_armas_teste.COLUNAS, coop_armas_teste.CAIXAS = inicial_v102, COLUNAS, CAIXAS
    coop_armas_teste.estado = function() return { ativo = ativo, campanha = campanha, dados = dados, pausado = pausado, pego = pego, linhas = linhas, ganchos = ganchos } end
end
