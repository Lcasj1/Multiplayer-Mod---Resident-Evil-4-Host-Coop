-- v115: largar um item da sua maleta aos pes de um amigo (F10 > Jogadores, e v116: no painel que aparece com a maleta aberta, coop_mala.lua). So o que se empilha e existe solto no chao do jogo: municao,
-- ervas, spray, polvora, recursos e granadas. Arma, chave, tesouro e dinheiro nao entram.
-- Como nao se perde nem dobra: 1) sai da sua maleta e recebe um numero; 2) o aviso vai em todos os pacotes ate o jogo do amigo responder;
-- 3) o jogo dele poe o item no chao uma vez por numero e responde; 4) sem resposta, voce cancela, e so depois do "cancelado" (ou de ele ter
-- saido) o item volta, no chao, aos seus pes. Quem recebe nunca mexe na propria maleta: pega do chao como qualquer item.
-- v116: o item largado aparece no chao para TODOS, e quem pegar primeiro fica com ele. Quem recebeu cuida da conta (o "dono" da ficha): os outros
-- mostram uma copia, e quando um deles pega manda { quanto levou } ate o dono responder { quanto valeu }. O dono atende um pedido por vez, entao
-- dois pegando juntos nunca dobram: o que nao valeu sai da maleta de quem chegou depois, com o corpo parado. O que ainda resta no chao vai em
-- todo pacote, entao quem entra depois, esta longe ou perdeu pacotes chega no mesmo resultado. Reset scripts continua de onde parou (arquivo).
local TR = coop_tr or function(pt) return pt end
local PROTO = 2
-- id, maximo por vez, nomes de reserva (o nome de verdade vem do jogo)
local LISTA = {
    { 112800000, 50, "Munição de pistola", "Handgun ammo" }, { 112803200, 15, "Cartuchos de escopeta", "Shotgun shells" },
    { 112806400, 120, "Munição de submetralhadora", "Submachine gun ammo" }, { 112804800, 15, "Munição de rifle", "Rifle ammo" },
    { 112801600, 10, "Munição de magnum", "Magnum ammo" }, { 112808000, 10, "Virotes", "Bolts" },
    { 114400000, 1, "Erva verde", "Green herb" }, { 114401600, 1, "Erva vermelha", "Red herb" }, { 114403200, 1, "Erva amarela", "Yellow herb" },
    { 114416000, 1, "Spray de primeiros socorros", "First aid spray" },
    { 117600000, 10, "Pólvora", "Gunpowder" }, { 117601600, 1, "Recursos", "Resources" }, { 117606400, 1, "Recursos", "Resources" },
    { 277075456, 1, "Granada", "Hand grenade" }, { 277078656, 1, "Granada de luz", "Flash grenade" }, { 277077056, 1, "Granada pesada", "Heavy grenade" },
}
local PODE, PAR = {}, { [114400000] = 114400160, [114401600] = 114401760, [114416000] = 114416160 } -- (o jogo da outro numero ao que caiu)
for _, x in ipairs(LISTA) do PODE[x[1]] = x end
local ESPERA, PACIENCIA = 20, 12 -- segundos: sem resposta com ele aqui; sem sinal dele
local aviso, aviso_ate = nil, 0
local function L(s) if coop_log then pcall(coop_log, "largar: " .. s) else log.info("[coop_largar] " .. s) end end
local function avisar(s, t) aviso, aviso_ate = s, os.clock() + (t or 5) end
local function num(v) return type(v) == "number" and v == v and math.floor(v) or nil end
local function gerente(n) return sdk.get_managed_singleton("chainsaw." .. n) end
local function jogador()
    local cm = gerente("CharacterManager")
    return cm and cm:call("getPlayerContextRef") or nil
end

-- o seu corpo esta parado e no chao firme? (vale para tirar da maleta e para por no chao)
local CHAO = { "get_IsEventLocked", "get_IsJacked", "get_IsLadder", "get_IsBoat", "get_IsMoveGimmickRide", "get_IsInsideElevator", "get_IsInsideSuspensionBridge",
    "get_IsDoorPass", "get_IsHookShot", "get_IsJumping", "get_IsFalling", "get_IsTerrainAction", "get_IsInGrappleDamage", "get_IsLiftActing" }
local MAOS = { "get_IsReloading", "get_IsExReload", "get_IsThrowing", "get_IsHolding", "get_IsWeaponChanging", "get_IsDamaging", "get_IsBoxBreak", "get_IsShooting" }
local function livre(maos)
    local ok, r = pcall(function()
        local c = jogador()
        if not c then return false end
        if coop_leon_pronto and not coop_leon_pronto(c) then return false end
        if gerente("GuiManager"):call("get_IsPlayingEvent") == true then return false end
        if num(c:call("get_KindID")) == 110000 then return false end -- na parte da Ashley a maleta nao e a mesma
        if coop_caido and coop_caido() then return false end
        for _, m in ipairs(CHAO) do if c:call(m) == true then return false end end
        if maos then
            if coop_menu_do_jogo_aberto and coop_menu_do_jogo_aberto() then return false end
            if coop_mala_aberta and coop_mala_aberta() then return false end
            for _, m in ipairs(MAOS) do if c:call(m) == true then return false end end
        end
        return true
    end)
    return ok and r == true
end
local chao_desde, maos_desde, visto_em = nil, nil, -1
local function olhar()
    local t = os.clock()
    if t - visto_em < 0.1 and t >= visto_em then return end
    visto_em = t
    chao_desde = livre(false) and (chao_desde or t) or nil
    maos_desde = chao_desde and livre(true) and (maos_desde or t) or nil
end
local function chao_pronto() olhar(); return chao_desde ~= nil and os.clock() - chao_desde >= 0.4 end
local function maos_prontas() olhar(); return maos_desde ~= nil and os.clock() - maos_desde >= 0.4 and livre(true) end -- (e confere de novo na hora)

local nomes = {}
local function nome_de(id)
    if nomes[id] then return nomes[id] end
    local ok, s = pcall(function()
        local g = gerente("ItemMessageManager"):call("getItemNameMsgId(chainsaw.ItemID)", id)
        return sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)"):call(nil, g)
    end)
    if ok and type(s) == "string" then
        s = s:gsub("<[^>]*>", ""):gsub("[%c]+", " ")
        if s:match("%S") and #s < 80 then nomes[id] = s; return s end
    end
    local x = PODE[id]
    return x and TR(x[3], x[4]) or tostring(id)
end

local function maleta() local c = jogador(); return c and c:call("get_HeadUpdater"):call("get_InventoryController") end
local function quantos_tenho(cs, id)
    local n = num(cs:call("getItemCountSum(chainsaw.ItemID)", id)) or 0 -- nao conta o que ja esta na arma
    return n + (PAR[id] and num(cs:call("getItemCountSum(chainsaw.ItemID)", PAR[id])) or 0)
end
local function tirar(id, n)
    local cs, saiu = maleta(), 0
    if not cs then return 0 end
    for _, i in ipairs({ id, PAR[id] }) do
        local tem = num(cs:call("getItemCountSum(chainsaw.ItemID)", i)) or 0
        local k = math.min(n - saiu, tem)
        if k > 0 then
            cs:call("reduce(chainsaw.ItemID, System.Int32)", i, k)
            saiu = saiu + math.max(0, tem - (num(cs:call("getItemCountSum(chainsaw.ItemID)", i)) or tem))
        end
        if saiu >= n then break end
    end
    return saiu
end

-- poe no chao, aos pes do seu personagem. O coop_partilha.lua nao pode tratar este item como "caiu para todos": coop_item_dado diz quais sao
local criando, nasceu, dados = false, nil, {}
function coop_item_dado(cod) return cod ~= nil and dados[cod] == true end
pcall(function()
    sdk.hook(sdk.find_type_definition("chainsaw.DropItemManager"):get_method("emitLostItemContextID"), function() end, function(r)
        pcall(function()
            local cid = sdk.to_managed_object(r)
            if not cid then return end
            local cod = string.format("%X", math.floor(cid:call("get_Code")) & 0xFFFFFFFF)
            dados[cod] = criando or nil -- o jogo reaproveita numeros
            if criando then nasceu = cod end
        end)
        return r
    end)
end)
local function por_no_chao(id, n, onde)
    local p = onde or jogador():call("get_Position")
    local x = sdk.create_instance("chainsaw.Item"):add_ref()
    x:call(".ctor(chainsaw.ItemID, System.Int32)", id, n)
    if x:get_field("_ItemId") ~= id then error("item nao aceito: " .. tostring(id)) end
    local o = sdk.create_instance("chainsaw.DropItemManager.GenerateItemOption"):add_ref()
    o:call(".ctor()")
    o:set_field("VerticallyDownward", 1.0)
    criando, nasceu = true, nil
    local ok, e = pcall(function()
        gerente("DropItemManager"):call("requestGenerateLostItem(chainsaw.Item, via.vec3, chainsaw.StageID, chainsaw.DropItemManager.GenerateItemOption)",
            x, Vector3f.new(p.x, p.y + 0.3, p.z), -1, o)
    end)
    criando = false
    if not ok and not nasceu then error(e) end
    return nasceu, { x = p.x, y = p.y, z = p.z }
end

local seq = (os.time() % 100000) * 1000
local mandados = {}  -- { n, para, id, q, em, cancelar, falha }: esperando a resposta
local acertar = {}   -- v116: ele sumiu sem responder e o item voltou para mim. Se ele voltar e disser que ja tinha posto no chao, eu devo
local respostas = {} -- { de, n, r (1 = no chao, 0 = cancelado), t }
local vistos = {}    -- "de:n" -> 1 ou 0
local fila = {}      -- recebidos, esperando um lugar para cair
local devolver = {}  -- { id, q }
local pedido = nil   -- { para, id, q, em }: esperando o corpo parar
-- v116: escolhidos no painel da maleta. Com ela aberta nada sai da grade: os itens so saem depois que a maleta fecha, um por vez
local reserva = {}   -- { para, id, q }
local reserva_em = nil -- desde quando a maleta esta fechada com itens na lista
local RESERVA_ESPERA = 60
local function tela_fechada()
    if coop_menu_do_jogo_aberto and coop_menu_do_jogo_aberto() then return false end
    return not (coop_mala_aberta and coop_mala_aberta())
end

-- a versao de 2 jogadores nao tem numeros: o parceiro e sempre o 2, e tudo o que vem dele e comigo
local function outros() if coop_outros then return coop_outros(3) end return coop_mundo_lib and coop_mundo_lib.outros and coop_mundo_lib.outros(3) or {} end
local function sou_eu(k) return coop_eu_slot == nil or k == coop_eu_slot end
-- v117: "de" 0 = o dono largou no proprio chao, sem amigo no meio (numero de jogador nunca e 0; na de 2, sou_eu diz sim para qualquer um)
local function dei_eu(x) return x.de ~= 0 and sou_eu(x.de) end
local function nome_do(k)
    if coop_nome_de then return coop_nome_de(k) end
    if type(coop_nome_dele) == "string" and #coop_nome_dele > 0 then return coop_nome_dele end
    local r = coop_ler_remoto and coop_ler_remoto()
    if r and type(r.nm) == "string" and #r.nm > 0 then return r.nm end
    return TR("Parceiro", "Partner")
end
local function parceiro(k) for _, J in ipairs(outros()) do if J.k == k then return J end end return nil end
local function dele(J) local d = J and J.r and J.r.lg; return type(d) == "table" and d[1] == PROTO and d or nil end

-- ===== v116: o item no chao e de todos =====
local function minha_vez() return (os.time() % 100000) * 1000 + math.random(0, 999) end
local sid = minha_vez()   -- muda quando carrego um save: as fichas de antes nao valem mais
local fichas = {}         -- as minhas: "de:n" -> { de, n, id, sobrou, p, cod, c, chao = quanto vi no meu chao, t, fechou }
local copias = {}         -- as dos outros: "sid:de:n" -> { sid, de, n, id, sobrou, p, cod, c, chao, k, visto }
local pegas = {}          -- o que peguei de uma copia, ate o dono responder: { s = numero, sid, de, n, id, q, em }
local respondi = {}       -- "sid dele:numero" -> { quanto valeu, visto = hora do ultimo pedido }
local dividas = {}        -- { id, q, ate }: levei e nao valeu
local mudou = false       -- gravar para o Reset scripts
local pega_n = 0
local function cm(v) return math.floor(v * 100 + 0.5) end
local function no_mapa(x) -- o registro do item no meu chao; guardo o objeto, porque ele sai da lista do jogo quando acaba
    if x.c then return x.c end
    if not x.cod then return nil end
    local por_fase = gerente("DropItemManager"):get_field("_LostItemContext")
    local en = por_fase and por_fase:call("get_Values"):call("GetEnumerator")
    local n = tonumber(x.cod, 16)
    if en and x.volta then x.sumiu = true end
    while en and en:call("MoveNext") do
        local col = en:call("get_Current")
        if col and col:call("ContainsKey", n) == true then
            local c = col:call("get_Item", n)
            local f = c and c:get_field("_SaveCur")
            local id = f and num(f:get_field("ItemID"))
            if id and (id == x.id or id == PAR[x.id]) then x.c, x.sumiu = c:add_ref(), nil; return x.c end
        end
    end
    return nil
end
local function no_chao(x) local c = no_mapa(x); if not c and x.sumiu then return 0 end -- (peguei antes do Reset scripts e ainda nao tinha contado)
    local f = c and c:get_field("_SaveCur"); return f and num(f:get_field("Count")) or nil end
local function deixar(x, q) -- tira do meu chao o que outro ja levou
    local tem = no_chao(x)
    if tem and tem > q then x.c:call("addCount(System.Int32, System.Boolean)", q - tem, false) end
    x.chao = math.min(tem or q, q)
end
-- nada some do chao com uma janela do jogo aberta (pode ser justamente a de pegar este item) nem no meio de uma cena
local function posso_tirar()
    if not tela_fechada() or coop_partilha_menu_aberto and coop_partilha_menu_aberto() then return false end
    local ok, v = pcall(function() local c = jogador(); return not ((not coop_ctx_inteiro or coop_ctx_inteiro(c)) and c:call("get_IsEventLocked") == true) and c:call("get_IsJacked") ~= true and c:call("get_IsBoxBreak") ~= true end)
    return ok and v
end
local function dever(id, q)
    dividas[#dividas + 1] = { id = id, q = q, ate = os.clock() + 180 }
    avisar(TR("Outro jogador pegou primeiro: ", "Another player got it first: ") .. nome_de(id))
    L("outro pegou primeiro: devo " .. id .. " x" .. q)
end
local function nova_ficha(de, n, id, q, cod, p)
    fichas[de .. ":" .. n] = { de = de, n = n, id = id, sobrou = q, p = p, cod = cod, chao = q, t = os.clock() }
    pcall(no_mapa, fichas[de .. ":" .. n]) -- ja guarda o registro: ele sai da lista do jogo assim que alguem pega
    mudou = true
end
local function contar(x) -- quanto saiu do meu chao desde a ultima vez (fui eu que peguei)
    local tem = no_chao(x)
    if not tem or tem >= x.chao then return 0 end
    local q = x.chao - tem
    x.chao = tem
    mudou = true
    return q
end
local function cuidar_das_fichas()
    local pode, agora = posso_tirar(), os.clock()
    for ch, x in pairs(fichas) do
        if not x.c then no_mapa(x) end
        if not pode then goto segue end -- com a janela aberta a pessoa ainda pode desistir de pegar
        do
            local q = contar(x)
            local vale = math.min(q, x.sobrou)
            x.sobrou = x.sobrou - vale
            if q > vale then dever(x.id, q - vale) end
            if x.chao > x.sobrou then deixar(x, x.sobrou); mudou = true end
            if x.sobrou <= 0 then
                x.fechou = x.fechou or agora
                if agora - x.fechou > 600 then fichas[ch] = nil end
            end
        end
        ::segue::
    end
end
local function falta_responder(x) local q = 0; for _, g in ipairs(pegas) do if g.sid == x.sid and g.de == x.de and g.n == x.n then q = q + g.q end end return q end
-- v117: quem largou no chao saiu da partida. Sem ele nao ha quem decida quem pegou primeiro, entao a copia fica com um so dos que sobraram (o de
-- numero menor) e some do chao dos outros: ninguem perde o item e ninguem pega dobrado. Ele voltou: tudo como antes.
local function so_de_outro(x, agora)
    if x.de ~= 0 or x.orfa then return false end
    local d = dele(parceiro(x.k))
    if d and num(d[5]) == x.sid then
        if x.herdeiro then x.herdeiro = nil; mudou = true end
        x.sem_dono = nil
        return false
    end
    x.sem_dono = x.sem_dono or agora
    if not x.herdeiro and agora - x.sem_dono > PACIENCIA then
        local m = coop_eu_slot or 1
        for _, J in ipairs(outros()) do if J.k ~= x.k and dele(J) then m = math.min(m, J.k) end end
        x.herdeiro = m; mudou = true
    end
    return x.herdeiro ~= nil and x.herdeiro ~= (coop_eu_slot or 1)
end
local function cuidar_das_copias()
    local pode, agora = posso_tirar(), os.clock()
    for ch, x in pairs(copias) do
        if x.cod and not x.c then no_mapa(x) end
        if x.cod and pode then
            local q = contar(x)
            if q > 0 then
                pega_n = pega_n + 1
                pegas[#pegas + 1] = { s = pega_n, sid = x.sid, de = x.de, n = x.n, id = x.id, q = q, em = agora }
                L("peguei " .. x.id .. " x" .. q .. " do P" .. x.k)
            end
            local alvo = math.max(0, x.sobrou - falta_responder(x))
            if x.orfa and not dei_eu(x) then alvo = 0 end
            if so_de_outro(x, agora) then
                alvo = 0
                if x.chao <= 0 and falta_responder(x) == 0 then x.cod, x.c, x.chao, x.vezes = nil, nil, 0, 0; mudou = true; goto segue end -- se o dono voltar, ela aparece de novo
            end
            if x.chao > alvo then deixar(x, alvo); mudou = true end
        elseif x.de == 0 then so_de_outro(x, agora) end
        if (x.sobrou <= 0 or x.orfa) and (not x.cod or x.chao <= 0 or x.orfa and dei_eu(x)) and agora - x.visto > 60 and falta_responder(x) == 0 then copias[ch] = nil; mudou = true end
        ::segue::
    end
    if not chao_pronto() then return end
    for _, x in pairs(copias) do -- a copia nasce quando chego perto
        if not x.cod and not x.orfa and x.sobrou > 0 and agora >= (x.depois or 0) and not (x.herdeiro and x.herdeiro ~= (coop_eu_slot or 1)) then
            local p = jogador():call("get_Position")
            if (p.x - x.p.x) ^ 2 + (p.z - x.p.z) ^ 2 < 900 and math.abs(p.y - x.p.y) < 8 then
                local ok, cod = pcall(por_no_chao, x.id, x.sobrou, x.p)
                x.vezes = (x.vezes or 0) + 1
                if ok and cod then x.cod, x.chao = cod, x.sobrou; pcall(no_mapa, x); mudou = true; L("item do P" .. x.k .. " aparece aqui: " .. x.id .. " x" .. x.sobrou)
                else x.depois = agora + 2 * x.vezes; if x.vezes > 5 then x.depois = agora + 1e6 end; L("copia nao nasceu: " .. tostring(cod)) end
                return
            end
        end
    end
end
local function pagar()
    local d = dividas[1]
    if not d then return end
    if os.clock() > d.ate then L("ja tinha gastado " .. d.id .. " x" .. d.q); table.remove(dividas, 1); mudou = true
    elseif maos_prontas() then
        local ok, saiu = pcall(tirar, d.id, d.q)
        saiu = ok and saiu or 0
        d.q = d.q - saiu
        if saiu > 0 then mudou = true end
        if d.q <= 0 then table.remove(dividas, 1) end
    end
end
local function receber_fichas(k, d)
    local s, agora = num(d[5]), os.clock()
    if not s then return end
    for ch, x in pairs(copias) do if x.k == k and x.sid ~= s and not x.orfa then x.orfa = true; mudou = true end end -- ele carregou um save
    -- 1) os pedidos dele que sao comigo, um por vez
    for _, c in ipairs(type(d[8]) == "table" and d[8] or {}) do
        local n, q = num(c[1]), num(c[5])
        if n and q and num(c[2]) == sid then
            local r = respondi[s .. ":" .. n]
            if not r then
                local x = fichas[tostring(num(c[3])) .. ":" .. tostring(num(c[4]))]
                local vale = x and math.min(q, x.sobrou) or not x and q or 0 -- (sem ficha: nao sei mais dela, fica com ele)
                if x then x.sobrou = x.sobrou - vale; if vale > 0 then L("P" .. k .. " pegou " .. x.id .. " x" .. vale) end end
                r = { vale }
                respondi[s .. ":" .. n] = r
                mudou = true
            end
            r.visto, r.k, r.sid, r.s = agora, k, s, n
        end
    end
    -- 2) as respostas dele aos meus
    for _, a in ipairs(type(d[7]) == "table" and d[7] or {}) do
        if num(a[1]) == sid then
            for i = #pegas, 1, -1 do
                local g = pegas[i]
                if g.sid == s and g.s == num(a[2]) then
                    table.remove(pegas, i); mudou = true
                    local vale = num(a[3]) or g.q
                    local x = copias[s .. ":" .. g.de .. ":" .. g.n]
                    if x then x.sobrou = math.max(0, x.sobrou - vale) end -- o que esta na lista dele pode ter vindo antes
                    if vale < g.q then dever(g.id, g.q - vale) end
                end
            end
        end
    end
    -- 3) o que ha no chao dele
    for _, g in ipairs(type(d[6]) == "table" and d[6] or {}) do
        local de, n, id, q = num(g[1]), num(g[2]), num(g[3]), num(g[4])
        if de and n and PODE[id] and q and num(g[5]) and num(g[6]) and num(g[7]) then
            local ch = s .. ":" .. de .. ":" .. n
            local x = copias[ch]
            if not x and q > 0 then
                x = { sid = s, de = de, n = n, id = id, sobrou = math.min(q, PODE[id][2]), p = { x = g[5] / 100, y = g[6] / 100, z = g[7] / 100 }, chao = 0 }
                copias[ch] = x; mudou = true
            end
            if x then x.k, x.visto, x.orfa = k, agora, nil; if q < x.sobrou then x.sobrou = math.max(0, q); mudou = true end end
        end
    end
end

coop_extras = coop_extras or {}
coop_extras.lg = function()
    local e, r = {}, {}
    for i, m in ipairs(mandados) do if i > 8 then break end e[i] = { m.n, m.para, m.id, m.q, m.cancelar and 1 or 0 } end
    for _, m in ipairs(acertar) do if #e >= 8 then break end e[#e + 1] = { m.n, m.para, m.id, m.q, 1 } end
    for i, x in ipairs(respostas) do r[i] = { x.de, x.n, x.r } end
    local agora, g, a, c = os.clock(), {}, {}, {}
    local l = {}
    for _, x in pairs(fichas) do if x.sobrou > 0 or agora - (x.fechou or agora) < 90 then l[#l + 1] = x end end
    table.sort(l, function(u, v) if (u.sobrou > 0) ~= (v.sobrou > 0) then return u.sobrou > 0 end if u.t ~= v.t then return u.t > v.t end return u.n > v.n end)
    -- cabem 8 por pacote; se houver mais, os outros vao em rodizio
    local volta = #l > 8 and math.floor(agora * 2) * 4 or 0
    for i = 1, math.min(8, #l) do local x = l[(i - 1 + volta) % #l + 1]; g[i] = { x.de, x.n, x.id, x.sobrou, cm(x.p.x), cm(x.p.y), cm(x.p.z) } end
    for ch, x in pairs(respondi) do
        if agora - x.visto < 5 then if #a < 12 then a[#a + 1] = { x.sid, x.s, x[1] } end
        elseif agora - x.visto > 900 then respondi[ch] = nil end
    end
    for i, x in ipairs(pegas) do if i > 8 then break end c[i] = { x.s, x.sid, x.de, x.n, x.q } end
    return { PROTO, chao_pronto() and 1 or 0, e, r, sid, g, a, c }
end
local function responder(de, n, r)
    vistos[de .. ":" .. n] = r
    respostas[#respostas + 1] = { de = de, n = n, r = r, t = os.clock() }
    while #respostas > 12 do table.remove(respostas, 1) end
end

local function receber(k, d)
    for _, e in ipairs(type(d[3]) == "table" and d[3] or {}) do
        local n, para, id, q, cancelar = num(e[1]), num(e[2]), num(e[3]), num(e[4]), e[5] == 1
        if n and sou_eu(para) then
            local ja, esperando = vistos[k .. ":" .. n], nil
            for i, f in ipairs(fila) do if f.de == k and f.n == n then esperando = i end end
            if ja ~= nil then
                local tem = false
                for _, x in ipairs(respostas) do if x.de == k and x.n == n then tem = true; x.t = os.clock() end end
                if not tem then responder(k, n, ja) end -- a resposta ja tinha saido da lista e ele ainda pergunta
            elseif cancelar then
                if esperando then table.remove(fila, esperando) end
                responder(k, n, 0)
            elseif not PODE[id] or not q or q < 1 or q > PODE[id][2] then responder(k, n, 0)
            elseif not esperando then fila[#fila + 1] = { de = k, n = n, id = id, q = q } end
        end
    end
    for _, x in ipairs(type(d[4]) == "table" and d[4] or {}) do
        if sou_eu(num(x[1])) then
            for i = #acertar, 1, -1 do
                local m = acertar[i]
                if m.para == k and m.n == num(x[2]) then table.remove(acertar, i); mudou = true; if x[3] == 1 then dever(m.id, m.q) end end
            end
            for i = #mandados, 1, -1 do
                local m = mandados[i]
                if m.para == k and m.n == num(x[2]) then
                    table.remove(mandados, i); mudou = true
                    if x[3] == 1 then
                        avisar(nome_de(m.id) .. " x" .. m.q .. TR(" está no chão, aos pés de ", " is on the floor, at the feet of ") .. nome_do(k))
                        L("P" .. k .. " recebeu " .. m.id .. " x" .. m.q)
                    else
                        if not m.sem_volta then devolver[#devolver + 1] = { id = m.id, q = m.q } end
                        L("P" .. k .. " nao recebeu " .. m.id .. (m.sem_volta and ": cancelado" or ": volta"))
                    end
                end
            end
        end
    end
end

local function preso(id) -- peguei ha um instante e o dono ainda nao respondeu, ou ja sei que era de outro
    for _, g in ipairs(pegas) do if g.id == id and os.clock() - g.em < 3 then return true end end
    for _, d in ipairs(dividas) do if d.id == id then return true end end
    return false
end
local function trabalhar()
    local agora = os.clock()
    for _, J in ipairs(outros()) do local d = dele(J); if d then receber(J.k, d); receber_fichas(J.k, d) end end
    if gerente("DropItemManager") and jogador() then
        cuidar_das_fichas()
        cuidar_das_copias()
        pagar()
    end
    for i = #pegas, 1, -1 do -- o dono saiu ou carregou um save: fico com o que peguei
        local g, vivo = pegas[i], false
        for _, J in ipairs(outros()) do local d = dele(J); if d and num(d[5]) == g.sid then vivo = true end end
        if vivo then g.em = agora elseif agora - g.em > 900 then table.remove(pegas, i); mudou = true end
    end
    for i = #acertar, 1, -1 do if agora - acertar[i].em > 900 then table.remove(acertar, i) end end
    for i = #respostas, 1, -1 do if agora - respostas[i].t > 60 then table.remove(respostas, i) end end
    -- os meus avisos sem resposta
    for i = #mandados, 1, -1 do
        local m = mandados[i]
        if parceiro(m.para) then
            m.sumiu = nil
            if not m.cancelar and agora - m.em > ESPERA then m.cancelar = true; L("P" .. m.para .. " nao respondeu: cancelando " .. m.n) end
        else
            m.sumiu = m.sumiu or agora
            if agora - m.sumiu > PACIENCIA then
                table.remove(mandados, i); mudou = true
                if not m.sem_volta then
                    devolver[#devolver + 1] = { id = m.id, q = m.q }
                    acertar[#acertar + 1] = { n = m.n, para = m.para, id = m.id, q = m.q, em = agora }
                end
                L("P" .. m.para .. " saiu: " .. m.id .. " volta")
            end
        end
    end
    if #fila > 0 and chao_pronto() then
        local f = table.remove(fila, 1)
        local ok, foi, lugar = pcall(por_no_chao, f.id, f.q)
        foi = ok and foi
        if foi then nova_ficha(f.de, f.n, f.id, f.q, foi, lugar) end
        mudou = true
        responder(f.de, f.n, foi and 1 or 0)
        if foi then avisar(nome_do(f.de) .. TR(" largou para você: ", " dropped for you: ") .. nome_de(f.id) .. " x" .. f.q, 8)
        else L("nao deu para por no chao: " .. tostring(foi)) end
        return
    end
    if #devolver > 0 and chao_pronto() then
        local d = devolver[1]
        local ok, foi = pcall(por_no_chao, d.id, d.q)
        d.vezes = (d.vezes or 0) + 1
        mudou = true
        if ok and foi then table.remove(devolver, 1); avisar(nome_de(d.id) .. " x" .. d.q .. TR(" voltou: está no chão, aos seus pés", " came back: it's on the floor at your feet"), 8)
        elseif d.vezes > 5 then table.remove(devolver, 1); L("nao deu para devolver " .. d.id .. " x" .. d.q)
        else chao_desde = nil end
        return
    end
    if #reserva > 0 then
        if not tela_fechada() then reserva_em = nil
        else
            reserva_em = reserva_em or agora
            if agora - reserva_em > RESERVA_ESPERA then
                reserva, reserva_em = {}, nil
                avisar(TR("Não deu para entregar. Os itens continuam na sua maleta.", "Couldn't deliver. The items are still in your case."))
            elseif not pedido and #mandados < 4 and agora - reserva_em > 0.3 then
                local r = reserva[1]
                local k = math.min(r.q, PODE[r.id][2]) -- o jogo so solta um tanto por vez
                pedido = { para = r.para, id = r.id, q = k, em = agora, lista = true }
                r.q = r.q - k
                if r.q <= 0 then table.remove(reserva, 1) end
            end
        end
    else reserva_em = nil end
    if pedido and pedido.para == 0 then -- v117: largar no chao, aos meus pes
        local p = pedido
        if p.lista and not tela_fechada() then p.em = agora
        elseif agora - p.em > 30 then pedido = nil; avisar(TR("Não deu para largar. O item continua na sua maleta.", "Couldn't drop it. The item is still in your case."))
        elseif preso(p.id) then -- o que acabei de pegar ainda pode ser de outro: um instante
        elseif maos_prontas() then
            pedido = nil
            local tinha = quantos_tenho(maleta(), p.id)
            local q = math.min(p.q, tinha)
            if q > 0 then
                -- primeiro nasce no chao, depois sai da maleta: se o jogo recusar, nada se perde
                local ok, cod, lugar = pcall(por_no_chao, p.id, q)
                if ok and cod then
                    local ok2, saiu = pcall(tirar, p.id, q)
                    if not ok2 then L("tirar: " .. tostring(saiu)); saiu = math.max(0, math.min(q, tinha - quantos_tenho(maleta(), p.id))) end
                    seq = seq + 1
                    nova_ficha(0, seq, p.id, q, cod, lugar)
                    fichas["0:" .. seq].sobrou = saiu -- o que nao saiu da maleta tambem sai do chao
                    L("larguei no chao: " .. p.id .. " x" .. saiu)
                else
                    L("nao deu para largar no chao: " .. tostring(cod))
                    avisar(TR("Não deu para largar. O item continua na sua maleta.", "Couldn't drop it. The item is still in your case."))
                end
            else avisar(TR("Esse item não está mais na maleta", "That item is no longer in your case")) end
        end
    elseif pedido then
        local p = pedido
        local J = parceiro(p.para)
        local d = dele(J)
        if p.lista and not tela_fechada() then p.em = agora -- abriu a maleta de novo: espera
        elseif agora - p.em > (p.lista and 30 or 6) then pedido = nil; avisar(TR("Não deu: fique parado, sem mirar nem recarregar", "Couldn't do it: stand still, without aiming or reloading"))
        elseif not d then pedido = nil; avisar(TR("Esse jogador não está na fase agora", "That player isn't in the level right now"))
        elseif d[2] ~= 1 then avisar(nome_do(p.para) .. TR(" ainda não pode receber (cena, escada, barco ou porta)", " can't receive yet (scene, ladder, boat or door)"), 1)
        elseif preso(p.id) then -- o que acabei de pegar ainda pode ser de outro: um instante
        elseif maos_prontas() then
            pedido = nil
            local saiu = tirar(p.id, p.q)
            if saiu > 0 then
                seq = seq + 1
                mudou = true
                mandados[#mandados + 1] = { n = seq, para = p.para, id = p.id, q = saiu, em = agora }
                L("larguei para P" .. p.para .. ": " .. p.id .. " x" .. saiu)
            else avisar(TR("Esse item não está mais na maleta", "That item is no longer in your case")) end
        end
    end
end

-- para o menu e para os testes
function coop_largar(para, id, q)
    if pedido or #mandados >= 4 then return false end
    local x = PODE[id]
    q = num(q)
    if not x or not q or q < 1 or para == coop_eu_slot then return false end
    pedido = { para = para, id = id, q = math.min(q, x[2]), em = os.clock() }
    return true
end
-- v116: a lista do painel da maleta. q = 0 tira da lista. Devolve quanto ficou
function coop_largar_reservar(para, id, q)
    if not PODE[id] or para == coop_eu_slot then return 0 end
    q = math.max(0, num(q) or 0)
    for i, r in ipairs(reserva) do
        if r.para == para and r.id == id then
            if q == 0 then table.remove(reserva, i) else r.q = q end
            return q
        end
    end
    if q > 0 then reserva[#reserva + 1] = { para = para, id = id, q = q } end
    return q
end
function coop_largar_limpar(para) for i = #reserva, 1, -1 do if not para or reserva[i].para == para then table.remove(reserva, i) end end end
function coop_largar_lista() return reserva end
function coop_largar_andando() return pedido ~= nil or #mandados > 0 end
function coop_largar_para() -- quem pode receber agora
    local l = {}
    for _, J in ipairs(outros()) do if dele(J) then l[#l + 1] = { J.k, nome_do(J.k) } end end
    return l
end
function coop_largar_tenho() -- { id, quantos, maximo por vez, nome }
    local l = {}
    pcall(function()
        if num(jogador():call("get_KindID")) == 110000 then return end
        local cs = maleta()
        for _, x in ipairs(LISTA) do local n = cs and quantos_tenho(cs, x[1]) or 0; if n > 0 then l[#l + 1] = { x[1], n, x[2], nome_de(x[1]) } end end
    end)
    return l
end
function coop_largar_estado() return { sid = sid, fichas = fichas, copias = copias, pegas = pegas, dividas = dividas, reserva = reserva, mandados = mandados, fila = fila, devolver = devolver, pedido = pedido, respostas = respostas } end

-- Reset scripts: a mesma partida continua, entao o que estava a caminho e as fichas tambem. So vale no mesmo jogo aberto (os.clock conta desde
-- que o jogo abriu): depois de fechar o jogo a maleta e a do save, e retomar daria item em dobro
local ARQ, gravei_em = "coop/largar.json", 0
local CAMPOS = { "de", "n", "id", "sobrou", "p", "cod", "chao", "sid", "k", "orfa", "herdeiro" }
local function resumo(t) local l = {}; for _, x in pairs(t) do local r = {}; for _, c in ipairs(CAMPOS) do r[c] = x[c] end; l[#l + 1] = r end return l end
local function gravar()
    if not mudou or os.clock() - gravei_em < 0.5 and os.clock() >= gravei_em then return end
    mudou, gravei_em = false, os.clock()
    local re_, vi = {}, {}
    for ch, x in pairs(respondi) do re_[#re_ + 1] = { ch, x[1] } end
    for ch, v in pairs(vistos) do vi[#vi + 1] = { ch, v } end
    pcall(json.dump_file, ARQ, { h = os.time(), c = os.clock(), sid = sid, seq = seq, pega = pega_n, fichas = resumo(fichas), copias = resumo(copias), pegas = pegas,
        dividas = dividas, mandados = mandados, acertar = acertar, devolver = devolver, respondi = re_, vistos = vi }, -1)
end
local function retomar()
    local d = json.load_file(ARQ)
    if type(d) ~= "table" or not num(d.sid) or type(d.h) ~= "number" or type(d.c) ~= "number" then return end
    local passou = os.clock() - d.c
    if passou < 0 or math.abs(os.time() - d.h - passou) > 5 then return end
    local certo; function certo(v) if type(v) == "table" then for c, y in pairs(v) do if c ~= "p" then v[c] = certo(y) end end elseif type(v) == "number" then return num(v) end return v end
    certo(d.fichas); certo(d.copias); certo(d.pegas); certo(d.dividas); certo(d.mandados); certo(d.acertar); certo(d.devolver); certo(d.respondi); certo(d.vistos)
    sid, seq, pega_n = num(d.sid), math.max(seq, num(d.seq) or 0), num(d.pega) or 0
    for _, x in ipairs(d.fichas or {}) do x.t, x.volta = os.clock(), true; fichas[x.de .. ":" .. x.n] = x; if x.cod then dados[x.cod] = true end end
    for _, x in ipairs(d.copias or {}) do x.visto, x.volta = os.clock(), true; copias[x.sid .. ":" .. x.de .. ":" .. x.n] = x; if x.cod then dados[x.cod] = true end end
    acertar = d.acertar or {}
    pegas, dividas, mandados, devolver = d.pegas or {}, d.dividas or {}, d.mandados or {}, d.devolver or {}
    for _, x in ipairs(d.respondi or {}) do respondi[x[1]] = { x[2], visto = os.clock() - 6 } end
    for _, x in ipairs(d.vistos or {}) do vistos[x[1]] = x[2] end
    for _, m in ipairs(mandados) do m.em, m.sumiu = os.clock(), nil end
    L("continuo de antes do Reset scripts")
end
pcall(retomar)

local ultimo_erro
re.on_frame(function()
    local ok, e = pcall(trabalhar)
    pcall(gravar)
    if not ok and e ~= ultimo_erro then ultimo_erro = e; L("erro: " .. tostring(e)) end
    if aviso and os.clock() < aviso_ate then draw.text(aviso, 20, 348, 0xFF66DD66) end
end)

local sel, qtd, alvo, tenho, tenho_em = nil, 1, nil, {}, -1
function coop_largar_menu(U)
    local ops = coop_largar_para()
    U.cartao("par_largar", TR("Dar um item", "Give an item"), function()
        if coop_mala_menu then coop_mala_menu(U) end -- v116: o painel que aparece com a maleta aberta
        if #ops == 0 then U.info(TR("Conecte com um amigo e entrem na mesma fase para dar um item.", "Connect with a friend and be in the same level to give an item.")); return end
        local tem = false
        for _, o in ipairs(ops) do if o[1] == alvo then tem = true end end
        if not tem then alvo = ops[1][1] end
        if #ops > 1 then local m, v = U.escolha("lg_para", TR("Para quem", "To whom"), ops, alvo); if m then alvo = v end end
        if os.clock() - tenho_em > 0.5 or os.clock() < tenho_em then
            tenho_em, tenho = os.clock(), coop_largar_tenho()
        end
        local l, n_sel = {}, nil
        for i, t in ipairs(tenho) do
            if t[1] == sel then n_sel = t[2] end
            l[i] = { "lg" .. t[1], nome_de(t[1]) .. "  x" .. t[2], t[1] == sel and "marcado" or nil }
        end
        if #l == 0 then U.info(TR("Você não tem munição, cura, pólvora nem granada para dar.", "You have no ammo, healing items, gunpowder or grenades to give.")); return end
        local c = U.botoes(l, 2, 32)
        if c then sel = tonumber(c:sub(3)); qtd = sel and PODE[sel] and math.min(PODE[sel][2], 10) or 1 end
        if not n_sel or not PODE[sel] then
            U.info(TR("Escolha o item. Ele sai da sua maleta e cai no chão, aos pés do seu amigo.", "Pick the item. It leaves your case and lands on the floor at your friend's feet.")); return
        end
        local max = math.min(n_sel, PODE[sel][2])
        qtd = math.max(1, math.min(qtd, max))
        if max > 1 then local m, v = U.barra("lg_qtd", TR("Quantidade", "Amount"), qtd, 1, max, 1); if m then qtd = v end end
        if pedido or #mandados > 0 or #reserva > 0 then U.info(TR("Entregando...", "Delivering..."), U.AMARELO)
        elseif U.botoes({ { "lg_dar", TR("Largar para ", "Drop for ") .. nome_do(alvo), "cheio" } }, 1) then coop_largar(alvo, sel, qtd) end
    end)
end

-- save carregado: a maleta voltou para a do save, entao o que estava a caminho nao pode voltar tambem
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    chao_desde, maos_desde = nil, nil
    if coop_reset_manual then return end -- v116: botao ou troca de personagem: a maleta e a mesma, nada se perde no caminho
    pedido, devolver, fila, dados = nil, {}, {}, {}
    reserva, reserva_em = {}, nil
    sid, fichas, copias, pegas, dividas, acertar = minha_vez(), {}, {}, {}, {}, {}
    mudou = true
    for _, m in ipairs(mandados) do m.cancelar, m.sem_volta = true, true end
end
coop_ao_trocar_jogador = coop_ao_trocar_jogador or {}
coop_ao_trocar_jogador[#coop_ao_trocar_jogador + 1] = function(k)
    for _, x in pairs(copias) do if x.k == k and x.de == 0 then x.k = -1; mudou = true end end -- v117: o lugar pode ser de outra pessoa agora; o que ele largou fica
    for v in pairs(vistos) do if v:match("^" .. k .. ":") then vistos[v] = nil end end
    coop_largar_limpar(k)
    for i = #respostas, 1, -1 do if respostas[i].de == k then table.remove(respostas, i) end end
    for i = #acertar, 1, -1 do if acertar[i].para == k then table.remove(acertar, i) end end
    for i = #fila, 1, -1 do if fila[i].de == k then table.remove(fila, i) end end
    for i = #mandados, 1, -1 do
        local m = mandados[i]
        if m.para == k then
            if not m.sem_volta then devolver[#devolver + 1] = { id = m.id, q = m.q } end
            table.remove(mandados, i)
        end
    end
end
