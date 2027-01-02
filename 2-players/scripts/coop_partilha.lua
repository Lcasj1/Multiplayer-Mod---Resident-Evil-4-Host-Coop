-- RE4 Coop: escadas, caixas, baus e itens iguais nos dois jogos (v105).
-- 1) Escada que um derruba cai no jogo do outro; escada solta de cima tambem desce no outro; escada que um inimigo levanta volta.
-- 2) Caixa, barril, vitrine, bau e armario que um quebra ou abre quebra ou abre no outro, com a animacao e o som do jogo.
-- 3) O que cai de uma caixa ou de um inimigo e o mesmo item nos dois jogos (quem hospeda sorteia). Quem pega, leva: o item some
--    para o outro. Vale para municao, polvora e recursos, ervas e sprays, granadas e dinheiro (o dinheiro entra para os dois).
--    Arma, chave, tesouro, peca, faca, colete, mapa e erva amarela: cada um pega o seu, como antes.
-- v107: a parte 3 e uma opcao, desligada de fabrica (F10 > Inimigos). Desligada, cada um pega o seu; com os itens aleatorios ligados, o que cai
--    continua o mesmo para os dois. E se os dois pegarem o mesmo item ao mesmo tempo, cada um fica com o seu (v112: antes o outro devolvia a copia).
--
-- Como: quase tudo aqui e um sinal que o proprio jogo olha (GmFlag). O script so liga o sinal no jogo do outro.
-- Os itens caidos saem todos de um sorteio so (RandomDrop.calcRandom), e quem pega sempre passa por DropItemContext.addCount.
-- Lido no re4.exe em 24/12/2026.
--
-- No pacote: campo "ob" = { e = minha partida, h = hospedo, o = opcoes, m = primeiro numero que ainda tenho,
--   a = { partida dele, ultimo numero dele que ja recebi }, l = { { numero, tipo, ... }, ... } }.
-- Cada evento vai de novo ate o outro confirmar, entao nada se perde com ping ruim nem com uma queda da conexao.
-- Tipos: b caixa/bau/escada solta { codigo, classe }   k escada derrubada { codigo, acao }   s escada em pe { codigo }
--        d item sorteado { codigo de quem soltou, ordem, item (0 = nada), qtd, balas, uso, efeito, x, y, z, fase }
--        q pegou item sorteado { codigo, ordem, item, sobrou, levou }   p pegou item fixo { codigo, item, sobrou, levou }
--        l pegou item caido sem numero (de antes de um save) { item, qtd, sobrou, x, y, z }   z nada
--        t empate: o convidado ja tinha gasto a copia dele, entao quem hospeda tira a sua { item, qtd }
local jogador_eu = coop_eu or function() local cm = sdk.get_managed_singleton("chainsaw.CharacterManager"); return cm and cm:call("getPlayerContextRef") or nil end -- v120: coop_0_pecas.lua
if not coop_log_gravar then
    local pend, ult = {}, 0
    function coop_log_gravar(arq, t) pend[arq] = t end
    re.on_frame(function()
        if next(pend) == nil or os.clock() - ult < 2 then return end
        ult = os.clock()
        for arq, t in pairs(pend) do pcall(json.dump_file, arq, t, -1) end
        pend = {}
    end)
end
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end

-- ===== opcoes (valem as de quem hospeda) e registro =====
local ARQ = "coop/partilha.json"
-- v107: os itens comecam desligados. O arquivo da v105/v106 guardava "itens" ligado sem ninguem ter escolhido, entao aqui o nome e outro
local op = { objetos = true, itens = false }
pcall(function() local d = json.load_file(ARQ); if type(d) == "table" then op.objetos = d.objetos ~= false; op.itens = d.dividir == true end end)
local function salvar_op() pcall(json.dump_file, ARQ, { objetos = op.objetos, dividir = op.itens }) end
local linhas = {}
pcall(function() local v = json.load_file("coop/partilha_log.json"); if type(v) == "table" and #v > 3 then json.dump_file("coop/partilha_log_antes.json", v) end end)
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 300 then table.remove(linhas, 1) end
    coop_log_gravar("coop/partilha_log.json", linhas)
end
local erros, pausado = 0, false
local function erro(onde, e)
    erros = erros + 1
    if erros <= 12 then L("erro em " .. onde .. ": " .. tostring(e):sub(1, 220)) end
    if erros >= 40 and not pausado then pausado = true; L("parei: erros demais nesta sessao") end
end
local function tentar(onde, f, ...)
    local ok, a, b = pcall(f, ...)
    if not ok then erro(onde, a); return nil end
    return a, b
end

-- ===== o jogo =====
local function gerente(n) return sdk.get_managed_singleton("chainsaw." .. n) end
local function hexa(v) return string.format("%X", math.floor(v) & 0xFFFFFFFF) end
local function codigo_de(cid) return cid and hexa(cid:call("get_Code")) or nil end
local function codigo(o) return o and codigo_de(o:call("get_ID")) or nil end
local function num(v) return type(v) == "number" and math.floor(v) or nil end
local function com_sinal(v) v = num(v) or -1; return v > 0x7FFFFFFF and v - 0x100000000 or v end
local function jogador()
    return jogador_eu()
end
local function em_evento()
    local ok, v = pcall(function() return gerente("GuiManager"):call("get_IsPlayingEvent") == true end)
    return ok and v
end
local TIPO_LEVA = { [1] = true, [2] = true, [4] = true, [7] = true, [11] = true } -- Ammo, Hurb, Powder, Throwing, Money
-- o jogo troca estes tres pela versao "caida" logo depois do sorteio (convRandomDropItem): guardo e mando ja com o numero final
local CAIDO = { [112480000] = 112480160, [114400000] = 114400160, [114401600] = 114401760 }
local AMARELA, VIROTE, DINHEIRO = 114403200, 112808000, 11
local tipos = {}
local function tipo_do_item(id)
    if tipos[id] == nil then
        local ok, t = pcall(function() return sdk.find_type_definition("chainsaw.ItemIDDefine"):get_method("getItemType"):call(nil, id) end)
        tipos[id] = ok and num(t) or -1
    end
    return tipos[id]
end
local function some_para_os_dois(id) return id ~= nil and id ~= AMARELA and TIPO_LEVA[tipo_do_item(id)] == true end

local modo, modo_em = "parado", -10
local function hospedo()
    if os.clock() - modo_em > 2 then
        modo_em = os.clock()
        pcall(function() modo = (json.load_file("coop/status.json") or {}).modo or "parado" end)
    end
    return modo == "hospedar"
end

-- ===== o parceiro =====
local nascido = 0 -- muda a cada partida carregada aqui: o parceiro sabe que comecou uma lista nova
local function partida_nova() nascido = math.max(nascido + 1, (os.time() % 100000000) * 10 + math.floor(os.clock() * 10) % 10) end
partida_nova()
local dele = nil          -- { e, h, o } do ultimo pacote com "ob"
local dele_em = -100
local recebi = 0          -- ultimo numero dele que eu ja recebi, em ordem
local function parceiro() -- o parceiro esta aqui e tem esta sincronizacao?
    return dele ~= nil and os.clock() - dele_em < 3 and not pausado
end
local function mando() -- em caso de empate, vale o meu sorteio?
    if not dele then return true end
    local h = hospedo()
    if h ~= dele.h then return h end
    return nascido < dele.e
end
-- 1 objetos, 2 dividir os itens, 4 itens aleatorios valendo (v107: o que cai e o mesmo para os dois, dividindo ou nao)
local function minhas()
    local ok, v = pcall(function() return coop_itens_aleatorios_valendo ~= nil and coop_itens_aleatorios_valendo() == true end)
    return (op.objetos and 1 or 0) + (op.itens and 2 or 0) + (ok and v and 4 or 0)
end
local function opcoes() if dele and not mando() then return dele.o end; return minhas() end
-- tambem vale numa queda da conexao: o que cair e o que for pego nela vai quando ele voltar
local function sorteio_junto() return dele ~= nil and not pausado and opcoes() & 6 ~= 0 end
local function perto(dist)
    local r = coop_ler_remoto and coop_ler_remoto()
    local ok, v = pcall(function()
        local p = jogador():call("get_Position")
        return (p.x - r.x) ^ 2 + (p.y - r.y) ^ 2 + (p.z - r.z) ^ 2 < dist * dist
    end)
    return ok and v
end

-- ===== a lista do que aconteceu aqui =====
local diario, primeiro, ultimo = {}, 1, 0 -- diario[n] = { t = hora, ... }
local no_jogo_desde = nil                 -- desde quando o meu personagem esta em jogo sem parar
local function anotar(ev)
    if pausado then return end
    ultimo = ultimo + 1
    ev.t = os.clock()
    diario[ultimo] = ev
    while ultimo - primeiro + 1 > 400 do diario[primeiro] = nil; primeiro = primeiro + 1 end
end
local function cortar(ate) while primeiro <= ultimo and primeiro <= ate do diario[primeiro] = nil; primeiro = primeiro + 1 end end
-- o parceiro carregou um save (ou acabou de chegar): so vale para ele o que aconteceu ha pouco, e na partida de agora
local function cortar_velhos()
    local agora = os.clock()
    local desde = no_jogo_desde and math.max(no_jogo_desde, agora - 30) or agora
    -- morto, esperando carregar: o que fiz nesta partida vai sumir tambem para mim
    pcall(function() if jogador():call("get_IsDead") == true then desde = agora end end)
    while primeiro <= ultimo and diario[primeiro].t < desde do diario[primeiro] = nil; primeiro = primeiro + 1 end
end
coop_extras = coop_extras or {}
coop_extras.ob = function()
    if pausado then return nil end
    local l, agora = {}, os.clock()
    -- sem parceiro ouvindo nao adianta mandar a lista
    if parceiro() then
        for n = primeiro, math.min(ultimo, primeiro + 9) do
            local ev = diario[n]
            -- escada so tem graca na hora
            if (ev[1] == "k" or ev[1] == "s" or ev[1] == "m") and agora - ev.t > 20 then l[#l + 1] = { n, "z" }
            else l[#l + 1] = { n, table.unpack(ev) } end
        end
    end
    return { e = nascido, h = hospedo() and 1 or 0, o = minhas(), m = primeiro,
        a = { dele and dele.e or 0, recebi }, l = #l > 0 and l or nil }
end

-- ===== itens caidos: de quem sao =====
local sorteados = {}   -- "codigo:ordem" -> { cod, ordem, id, n, balas, uso, efeito, pos, fase, sobrou, t, dele, rolou, nasceu, local_ }
                       -- rolou = o meu jogo ja fez o sorteio que corresponde a este; nasceu = o item ja apareceu aqui
local conta_so = {}    -- o mesmo, nos sorteios feitos sem parceiro
local conta = {}       -- codigo de quem soltou -> maior ordem ja usada, por mim ou pelo parceiro
local chave_do = {}    -- codigo do item caido aqui -> "codigo:ordem"
local criando = nil    -- chave do item que o jogo esta criando agora
local ordem_lista = {} -- chaves na ordem em que chegaram, para nao guardar para sempre
local aplicando = false -- o que acontece agora veio do parceiro (os ganchos nao anotam)
local quantos = { objetos = 0, itens = 0, dele_objetos = 0, dele_itens = 0 }

local function guardar_sorteio(s)
    local k = s.cod .. ":" .. s.ordem
    if not sorteados[k] then ordem_lista[#ordem_lista + 1] = k end
    sorteados[k] = s
    if #ordem_lista > 300 then
        local v = table.remove(ordem_lista, 1)
        local x = sorteados[v]
        if x and x.local_ then chave_do[x.local_] = nil end
        sorteados[v] = nil
    end
    return k
end
local function contexto_caido(cod)
    local dm = gerente("DropItemManager")
    local por_fase = dm and dm:get_field("_LostItemContext")
    if not por_fase then return nil end
    local en = por_fase:call("get_Values"):call("GetEnumerator")
    while en:call("MoveNext") do
        local col = en:call("get_Current")
        local n = tonumber(cod, 16)
        if col and col:call("ContainsKey", n) == true then return col:call("get_Item", n) end
    end
    return nil
end
local function contexto_fixo(cod)
    local dm = gerente("DropItemManager")
    local col = dm and dm:get_field("_DropItemContext")
    local n = tonumber(cod, 16)
    if not col or col:call("ContainsKey", n) ~= true then return nil end
    return col:call("get_Item", n)
end
local function ficha(c) return c and c:get_field("_SaveCur") or nil end
-- deixa "sobrou" unidades no item daqui, pelo contador do proprio jogo. Devolve quantas sairam
local function deixar(c, sobrou)
    local f = ficha(c)
    local tem = f and num(f:get_field("Count")) or 0
    if tem <= sobrou then return 0 end
    aplicando = true
    local ok, e = pcall(function() c:call("addCount(System.Int32, System.Boolean)", sobrou - tem, false) end)
    aplicando = false
    if not ok then error(e) end
    return tem - sobrou
end
local function dar_dinheiro(n)
    if n <= 0 then return end
    gerente("InventoryManager"):call("addPTAS(System.Int32, System.Boolean)", n, false)
end

-- ===== v107: os dois pegaram o mesmo item =====
-- Com o ping, os dois podem pegar antes de um saber do outro. Cada aviso de "peguei" diz quanto levou, e os dois lados fazem a mesma
-- conta: o que os dois levaram, menos o que havia. O que passar disso e copia. Fica com quem hospeda; o convidado devolve. Se ele ja
-- gastou, avisa (evento t) e quem hospeda devolve no lugar dele. Dinheiro nao entra: e dos dois.
local JANELA = 10       -- so vale para o que peguei ha menos que isto quando o aviso chega: numa queda longa, cada um fica com o seu
local contas = {}       -- chave -> { id, havia, meu, dele, t = quando peguei, acertado }
local devolver = {}     -- { id, n, ate, de_volta }
local empates = 0
local recebendo_em = 0  -- quando chegou o aviso que esta sendo aplicado
local aviso, aviso_ate = nil, 0
local function conta_de(chave, id, havia)
    local c = contas[chave]
    if not c or c.id ~= id then c = { id = id, havia = havia, meu = 0, dele = 0, t = -100, acertado = 0 }; contas[chave] = c end
    c.visto = os.clock()
    return c
end
local function eu_levei(chave, id, tem, levei)
    local c = conta_de(chave, id, tem)
    c.meu, c.t = c.meu + levei, os.clock()
end
-- ele levou: guarda, manda devolver o que for copia, e diz quanto deve sobrar no chao (nil = aviso de uma versao antiga)
local function ele_levou(chave, id, sobrou, levou)
    if not levou or levou <= 0 then return nil end
    local c = conta_de(chave, id, sobrou + levou)
    c.dele = c.dele + levou
    local demais = c.meu + c.dele - c.havia - c.acertado
    if demais > 0 and recebendo_em - c.t < JANELA then
        c.acertado = c.acertado + demais
        empates = empates + 1
        -- v112: antes a copia saia da maleta de quem nao hospeda. Item sumindo da maleta no meio de uma acao derrubou o jogo: agora nada
        -- sai da maleta de ninguem, cada um fica com o que pegou
        L(string.format("os dois pegaram %s (%d x%d): cada um fica com o seu", chave, id, demais))
    end
    return math.max(0, c.havia - c.meu - c.dele)
end
-- tira n unidades deste item da maleta pelo mesmo caminho que o jogo usa quando voce gasta uma. Devolve quantas sairam.
-- As tres ervas/polvora que caem tem dois numeros (CAIDO): o que esta na maleta pode ser qualquer um dos dois
local PAR = {}
for x, y in pairs(CAIDO) do PAR[x], PAR[y] = y, x end
local function tirar_da_maleta(id, n)
    local cs = jogador():call("get_HeadUpdater"):call("get_InventoryController")
    if not cs then return 0 end
    local saiu = 0
    for _, i in ipairs({ id, PAR[id] }) do
        local tem = num(cs:call("getItemCountSum(chainsaw.ItemID)", i)) or 0 -- nao conta a municao que ja esta na arma
        local k = math.min(n - saiu, tem)
        if k > 0 then
            cs:call("reduce(chainsaw.ItemID, System.Int32)", i, k)
            saiu = saiu + math.max(0, tem - (num(cs:call("getItemCountSum(chainsaw.ItemID)", i)) or tem))
        end
        if saiu >= n then break end
    end
    return saiu
end
local maleta_em = 0
local function acertar_maleta()
    if #devolver == 0 or os.clock() - maleta_em < 0.2 then return end
    maleta_em = os.clock()
    local d = devolver[1]
    local ok, saiu = pcall(tirar_da_maleta, d.id, d.n)
    if not ok then erro("devolver", saiu); saiu, d.ate = 0, 0 end
    if saiu > 0 then
        d.n = d.n - saiu
        L(string.format("devolvi %d x%d", d.id, saiu))
        aviso, aviso_ate = TR("Vocês dois pegaram o mesmo item, e ele ficou com o seu parceiro.", "You both picked up the same item, so your partner keeps it."), os.clock() + 5
    end
    if d.n <= 0 then table.remove(devolver, 1); return end
    if os.clock() < d.ate then return end -- pode ainda estar entrando na maleta
    table.remove(devolver, 1)
    if d.de_volta then L(string.format("ninguem pode devolver %d x%d: ja foi gasto pelos dois", d.id, d.n))
    else anotar({ "t", d.id, d.n }); L(string.format("ja gastei %d x%d: quem hospeda devolve", d.id, d.n)) end
end

-- cria aqui um item que caiu no jogo do parceiro
local function criar_item(k, s, pos)
    local x = sdk.create_instance("chainsaw.Item"):add_ref()
    x:call(".ctor(chainsaw.ItemID, System.Int32)", s.id, s.sobrou)
    if x:get_field("_ItemId") ~= s.id then error("item nao aceito: " .. tostring(s.id)) end
    local o = sdk.create_instance("chainsaw.DropItemManager.GenerateItemOption"):add_ref()
    o:call(".ctor()")
    o:set_field("VerticallyDownward", 1.0)
    if s.efeito and s.efeito >= 0 then o:set_field("StatusEffect", s.efeito) end
    criando = k
    local ok, e = pcall(function()
        gerente("DropItemManager"):call("requestGenerateLostItem(chainsaw.Item, via.vec3, chainsaw.StageID, chainsaw.DropItemManager.GenerateItemOption)",
            x, Vector3f.new(pos.x, pos.y, pos.z), s.fase, o)
    end)
    criando = nil
    s.nasceu = true
    if not ok then error(e) end
end

-- ===== ganchos =====
local CLASSES = { "GmSmoothWoodBox", "GmArmaBreak", "GmWoodBox", "GmWoodBoxMotion", "GmGlassBox", "GmLowChest", "GmLocker", "GmLocker4DLC",
    "GmFoldableLadder", "GmOilDrum",
    -- v111: janela (pular por ela, tiro ou qualquer dano), tabua de janela, manivelas, alavanca, botao da ponte e cano do chuveiro. So no fim da lista
    "GmWindow", "GmWindowBoard", "GmHoldHandle", "GmCrank", "GmLever", "GmDrawbridgeButton", "GmFreezingShowerPipe",
    -- v112: botao, alavanca de energia, portao que abre com um item e cadeado do portao grande: ligar o sinal ja toca a animacao de cada um
    "GmButton", "GmPowerSupplyLever", "GmUseItemGate", "GmBigDoorPadlock",
    -- v117: armario com um inimigo dentro (vila e ilha): fechado aqui e aberto la, o corpo do inimigo fica desligado neste jogo
    "GmFireGanadoAppearanceLocker" }
-- v111: nestes, so ligar o sinal nao mostra tudo: chama o que o proprio jogo chama
local FAZER = { GmWindow = "forceBroken", GmWindowBoard = "executeBreak", GmHoldHandle = "setForceProcessMax", GmLever = "setUsed" }
local CLASSE = {}
for i, n in ipairs(CLASSES) do CLASSE["chainsaw." .. n] = i end
local DERRUBAR = { [340] = true, [343] = true, [344] = true }
local ESCADA = "chainsaw.GmLeaningLadder"

local atual = nil      -- o sorteio que o jogo esta fazendo agora
local esperando = {}   -- pedido na fila do jogo -> hora em que apareceu
local function dono_do_topo(dm)
    local fila = dm:get_field("_RandomDropStack")
    local n = fila and fila:call("get_Count") or 0
    if n <= 0 then esperando = {}; return nil end
    local agora, vistos = os.clock(), {}
    for i = 0, math.min(n, 20) - 1 do
        local a = fila:call("get_Item", i):get_address()
        vistos[a] = esperando[a] or agora
    end
    esperando = vistos
    local topo = fila:call("get_Item", 0)
    local cod = codigo(topo:get_field("Order"))
    return cod, topo, agora - vistos[topo:get_address()]
end
local function antes_do_sorteio(dm)
    atual = nil
    local junto = sorteio_junto()
    if not junto and not coop_itens_trocar then return false end
    local cod, topo, ha = dono_do_topo(dm)
    if not cod then return false end
    if not junto then -- sem parceiro, ou com os itens separados: so passa pelos itens aleatorios
        conta_so[cod] = (conta_so[cod] or 0) + 1
        atual = { cod = cod, ordem = conta_so[cod], so = true }
        return false
    end
    -- o primeiro sorteio do parceiro para este dono que o meu jogo ainda nao fez; senao, um novo
    local ordem = (conta[cod] or 0) + 1
    for i = 1, ordem - 1 do
        local s = sorteados[cod .. ":" .. i]
        if s and s.dele and not s.rolou then ordem = i; break end
    end
    local k = cod .. ":" .. ordem
    -- quem nao hospeda espera um instante a palavra de quem hospeda
    if not sorteados[k] and parceiro() and not mando() and ha < 0.6 and perto(100) then return true end
    atual = { cod = cod, ordem = ordem, k = k, pos = topo:get_field("Pos"), fase = topo:get_field("Stage") }
    return false
end
local CAMPOS = { { "ID", "id" }, { "Count", "n" }, { "AmmoCount", "balas" }, { "Durability", "uso" }, { "StatusEffect", "efeito" } }
local ultimo_resultado = nil -- segura o objeto que devolvi ao jogo
local function resultado_novo()
    local r = sdk.create_instance("chainsaw.RandomDrop.ItemResult"):add_ref()
    r:call(".ctor()")
    r:set_field("AmmoCount", 0); r:set_field("Durability", -1); r:set_field("StatusEffect", -1)
    ultimo_resultado = r
    return r
end
-- itens aleatorios (outro script): da a ele a chance de trocar antes de o item nascer e de ir para o parceiro. id nil = nada ia cair
local function trocar(cod, ordem, id, n)
    if not coop_itens_trocar then return end
    local ok, nid, nqtd = pcall(coop_itens_trocar, cod, ordem, id, n)
    if not ok then erro("coop_itens_trocar", nid); return end
    nid, nqtd = num(nid), math.max(1, num(nqtd) or 1)
    if not nid or nid <= 0 or nid == id and nqtd == n then return end
    nid = CAIDO[nid] or nid
    local r = resultado_novo()
    r:set_field("ID", nid); r:set_field("Count", nqtd)
    return r, nid, nqtd
end
local function depois_do_sorteio(r) -- r: o que o jogo sorteou (ou nil). Devolve: nada = deixa; false = nao cai nada; objeto = cai isto
    local a = atual
    atual = nil
    if not a then return end
    if a.so then
        local id = r and num(r:get_field("ID"))
        return (trocar(a.cod, a.ordem, id and (CAIDO[id] or id), r and num(r:get_field("Count")) or nil))
    end
    conta[a.cod] = math.max(conta[a.cod] or 0, a.ordem)
    local s = sorteados[a.k]
    if s then
        s.rolou = true
        if s.nasceu or s.id == 0 or s.sobrou <= 0 then s.nasceu = true; return false end
        r = r or resultado_novo()
        for _, c in ipairs(CAMPOS) do if s[c[2]] then r:set_field(c[1], s[c[2]]) end end
        if s.sobrou ~= s.n then r:set_field("Count", s.sobrou) end
        s.nasceu, s.pos = true, { x = a.pos.x, y = a.pos.y, z = a.pos.z }
        criando = a.k
        return r
    end
    s = { cod = a.cod, ordem = a.ordem, id = 0, n = 0, balas = 0, uso = -1, efeito = -1, pos = { x = a.pos.x, y = a.pos.y, z = a.pos.z },
        fase = num(a.fase) or -1, t = os.clock(), rolou = true, nasceu = true }
    local novo
    if r then for _, c in ipairs(CAMPOS) do s[c[2]] = com_sinal(r:get_field(c[1])) end end
    s.id = CAIDO[s.id] or s.id
    local id, n
    novo, id, n = trocar(s.cod, s.ordem, s.id ~= 0 and s.id or nil, s.id ~= 0 and s.n or nil)
    if novo then s.id, s.n, s.balas, s.uso, s.efeito = id, n, 0, -1, -1 end
    s.sobrou = s.n
    guardar_sorteio(s)
    if s.id ~= 0 then criando = a.k end
    anotar({ "d", s.cod, s.ordem, s.id, s.n, s.balas, s.uso, s.efeito, math.floor(s.pos.x * 100) / 100, math.floor(s.pos.y * 100) / 100,
        math.floor(s.pos.z * 100) / 100, s.fase })
    return novo
end
local meus_soltos = {} -- itens sem numero que peguei ha pouco
local na_mao = {} -- v112: endereco -> { c, tinha, t }: pego com a janela aberta, ainda da para desistir
local gastei = nil -- a ultima chave que eu gastei: { id, t }
local function pegou(c, add, tinha) -- o jogo vai tirar "-add" deste item porque o jogador pegou
    local f = ficha(c)
    local id, tem = f and num(f:get_field("ItemID")), tinha or f and num(f:get_field("Count"))
    if not id or not tem or tem <= 0 then return end
    local cid = c:call("get_ID")
    local cod, sobrou = codigo_de(cid), math.max(0, tem + add)
    if coop_item_dado and cid:get_field("_Category") ~= 3 and coop_item_dado(cod) then return end -- v115: um amigo largou so para mim: nao e queda de todos
    if cid:get_field("_Category") == 3 or c:call("isLostItem") == true then
        local k = chave_do[cod]
        local s = k and sorteados[k]
        if s and s.id == id then
            s.sobrou = sobrou
            if not some_para_os_dois(id) then return end
            if tipo_do_item(id) ~= DINHEIRO then eu_levei(k, id, tem, tem - sobrou) end
            anotar({ "q", s.cod, s.ordem, id, sobrou, tem - sobrou })
        elseif some_para_os_dois(id) and id ~= VIROTE then
            local p = c:call("getPosition")
            if tipo_do_item(id) ~= DINHEIRO then
                meus_soltos[#meus_soltos + 1] = { id = id, tem = tem, x = p.x, y = p.y, z = p.z, t = os.clock(), k = "solto" .. ultimo + 1 }
                if #meus_soltos > 20 then table.remove(meus_soltos, 1) end
                eu_levei("solto" .. ultimo + 1, id, tem, tem - sobrou)
            end
            anotar({ "l", id, tem, sobrou, math.floor(p.x * 100) / 100, math.floor(p.y * 100) / 100, math.floor(p.z * 100) / 100 })
        else return end
    else
        if not some_para_os_dois(id) then return end
        if tipo_do_item(id) ~= DINHEIRO then eu_levei(cod, id, tem, tem - sobrou) end
        anotar({ "p", cod, id, sobrou, tem - sobrou })
    end
    quantos.itens = quantos.itens + 1
    L(string.format("voce pegou %d x%d de %s (sobrou %d)", id, tem - sobrou, cod, sobrou))
end

local prontos = {}
local function gancho(tipo, metodo, antes, depois)
    local nome = tipo .. "." .. metodo
    local ok, e = pcall(function()
        sdk.hook(sdk.find_type_definition("chainsaw." .. tipo):get_method(metodo), antes, depois or function(r) return r end)
    end)
    prontos[nome] = ok
    if not ok then L("gancho " .. nome .. ": " .. tostring(e)) end
end
local function verdade(a) return sdk.to_int64(a) & 1 == 1 end
local function inteiro(a) local v = sdk.to_int64(a) & 0xFFFFFFFF; return v >= 0x80000000 and v - 0x100000000 or v end

gancho("GmBase", "setGmFlag(System.Boolean, chainsaw.InteractTrigger, chainsaw.InteractActionArgs)", function(args)
    if pausado or aplicando or not verdade(args[3]) or coop_historia_aplicando and coop_historia_aplicando() then return end
    tentar("caixa", function()
        local g = sdk.to_managed_object(args[2])
        local classe = g and CLASSE[g:get_type_definition():get_full_name()]
        if not classe or g:call("get_HasInitialized") ~= true or g:call("getGmFlag") == true then return end
        local cod = codigo(g)
        if not cod then return end
        quantos.objetos = quantos.objetos + 1
        if CLASSES[classe]:find("^GmLocker") and gastei and os.clock() - gastei.t < 60 then anotar({ "m", "lk", cod, gastei.id }); gastei = nil end
        anotar({ "b", cod, classe })
        L("voce: " .. CLASSES[classe] .. " " .. cod)
    end)
end)
gancho("GmLeaningLadder", "executeFSMAction", function(args)
    if pausado or aplicando then return end
    local acao = inteiro(args[3])
    if not DERRUBAR[acao] and acao ~= 11 then return end
    tentar("escada", function()
        local cod = codigo(sdk.to_managed_object(args[2]))
        if not cod then return end
        quantos.objetos = quantos.objetos + 1
        anotar(acao == 11 and { "s", cod } or { "k", cod, acao })
        L("aqui: escada " .. cod .. (acao == 11 and " em pe" or " derrubada"))
    end)
end)
gancho("DropItemManager", "updateRandomDropStack", function(args)
    if pausado then return end
    if tentar("fila", antes_do_sorteio, sdk.to_managed_object(args[2])) == true then return sdk.PreHookResult.SKIP_ORIGINAL end
end, function(r) atual, criando = nil, nil; return r end)
gancho("RandomDrop", "calcRandom", function() end, function(r)
    if pausado or not atual then return r end
    local ok, v = pcall(depois_do_sorteio, sdk.to_managed_object(r))
    if not ok then erro("sorteio", v); return r end
    if v == nil then return r end
    return sdk.to_ptr(v and v:get_address() or 0)
end)
gancho("DropItemManager", "emitLostItemContextID", function() end, function(r)
    if pausado then return r end
    tentar("numero", function()
        local cod = codigo_de(sdk.to_managed_object(r))
        local k = criando
        criando = nil
        if not cod then return end
        chave_do[cod] = k -- o jogo reaproveita numeros: sem chave, apaga a antiga
        if k and sorteados[k] then sorteados[k].local_ = cod end
    end)
    return r
end)
gancho("DropItemContext", "addCount", function(args)
    if pausado or aplicando or not verdade(args[4]) then return end
    local add = inteiro(args[3])
    if add >= 0 then return end
    tentar("pegar", function()
        local c = sdk.to_managed_object(args[2])
        -- v112: com a janela de pegar ou a maleta aberta, a pessoa ainda pode desistir: so aviso os outros quando ela fechar
        if coop_partilha_menu_aberto and coop_partilha_menu_aberto() then
            local a, f = c:get_address(), ficha(c)
            if not na_mao[a] then na_mao[a] = { c = c:add_ref(), tinha = f and num(f:get_field("Count")) or 0, t = os.clock() } end
            return
        end
        pegou(c, add)
    end)
end)

-- ===== o que o parceiro fez =====
local fila_dele = {}   -- eventos recebidos, ainda nao aplicados (na ordem)
local pend_obj = {}    -- codigo -> { classe, t }: caixa ou bau que ainda nao esta carregado aqui
local pend_escada = {} -- { cod, acao, ate = hora de desistir, depois, feita }
local pend_itens = {}  -- itens fixos que ainda nao existem na lista daqui

local function cena() return sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()") end
local function achar(tipo, cods) -- objetos carregados desta classe com estes codigos: codigo -> objeto
    local r = {}
    local comps = cena():call("findComponents(System.Type)", sdk.typeof(tipo))
    for _, g in ipairs(comps and comps:get_elements() or {}) do
        local ok, cod = pcall(codigo, g)
        if ok and cod and cods[cod] then r[cod] = g end
    end
    return r
end
local destrancadas, chaves_dela = {}, {} -- gavetas que destranquei aqui; codigo -> chave que o outro gastou nela
gancho("ItemUseManager", "reduceItem", function(args)
    if pausado then return end
    pcall(function() gastei = { id = inteiro(args[3]), t = os.clock() } end)
end)
coop_evento_ao = coop_evento_ao or {}
coop_evento_ao.lk = function(cod, id)
    if type(cod) ~= "string" or not num(id) then return end
    if destrancadas[cod] then if coop_itens_gastar then coop_itens_gastar(num(id)) end else chaves_dela[cod] = num(id) end
end
-- v117: ligar so o sinal nao abre o armario do inimigo. Encostar nele poe a rotina em 1 (abrindo) no passo 0, e dai o proprio jogo toca a
-- porta, liga o corpo do inimigo e solta ele. O passo e o numero guardado logo depois da rotina.
local campo_rotina = nil
local function abrir_armario(g)
    if campo_rotina == nil then
        campo_rotina = false
        for _, f in ipairs(g:get_type_definition():get_fields()) do
            if not f:is_static() and f:get_name():find("Routine", 1, true) then
                local o = f:get_offset_from_base()
                if g:read_dword(o) == num(g:call("get_Routine")) then campo_rotina = o; break end
            end
        end
        if not campo_rotina then L("armario do inimigo: rotina nao achada") end
    end
    if not campo_rotina then return true end
    if g:read_dword(campo_rotina) ~= 0 then return true end -- ja abrindo ou aberto aqui
    if g:read_dword(campo_rotina + 4) == 0 then return false end -- acabou de carregar: ainda vai fechar a porta e guardar o inimigo
    g:write_dword(campo_rotina + 4, 0)
    g:write_dword(campo_rotina, 1)
    return true
end
local NA_MAO_ESPERA = { GmHoldHandle = true, GmCrank = true, GmLever = true, GmButton = true, GmPowerSupplyLever = true, GmUseItemGate = true, GmDrawbridgeButton = true,
    GmBigDoorPadlock = true, GmLocker = true, GmLocker4DLC = true }
-- quebra ou abre aqui. true = feito (ou ja estava); nil = ainda nao da
local function abrir(g, classe, cod, novo)
    if g:call("get_HasInitialized") ~= true then return nil end
    if g:call("getGmFlag") == true then return true end
    local nome = CLASSES[classe]
    -- v121: manivela, alavanca, botao ou gaveta que EU estou usando agora: espero soltar (marcado como pronto na mao, a pessoa podia ficar presa nele)
    if NA_MAO_ESPERA[nome] and coop_historia_ocupo and coop_historia_ocupo(tonumber(cod, 16) or 0) then return nil end
    if nome:find("^GmLocker") and num(g:get_field("_Routine")) == 3 then
        -- v112: trancado aqui e aberto la: abre as fechaduras daqui (a gaveta anda sozinha no quadro seguinte) e gasta a minha chave tambem
        aplicando = true
        local ok, er = pcall(function()
            for _, campo in ipairs({ "_KeyHoles", "_DialLocks" }) do
                local l = g:get_field(campo)
                for _, f in ipairs(l and l:get_elements() or {}) do
                    if f and f:call("getGmFlag") ~= true then f:call("setGmFlag(System.Boolean, chainsaw.InteractTrigger, chainsaw.InteractActionArgs)", true, nil, nil) end
                end
            end
        end)
        aplicando = false
        if not ok then error(er) end
        if not destrancadas[cod] then
            destrancadas[cod] = true
            L("outro abriu: destranquei " .. cod)
            if chaves_dela[cod] and coop_itens_gastar then coop_itens_gastar(chaves_dela[cod]); chaves_dela[cod] = nil end
        end
        return nil
    end
    if nome == "GmFireGanadoAppearanceLocker" and not abrir_armario(g) then return nil end
    if nome == "GmOilDrum" then -- o dano nos inimigos vem do jogo dele; o desta copia nao soma
        pcall(function() coop_explosoes_dele = coop_explosoes_dele or {}; coop_explosoes_dele[g:call("get_GameObject"):get_address()] = os.clock() end)
    end
    aplicando = true
    local ok, e = pcall(function()
        if FAZER[nome] then g:call(FAZER[nome]) end
        if g:call("getGmFlag") ~= true then g:call("setGmFlag(System.Boolean, chainsaw.InteractTrigger, chainsaw.InteractActionArgs)", true, nil, nil) end
    end)
    aplicando = false
    if not ok then error(e) end
    quantos.dele_objetos = quantos.dele_objetos + 1
    L("parceiro: " .. nome .. " " .. cod .. (novo and "" or " (agora que carregou)"))
    return true
end
-- v119: a janela de itens do jogo (maleta, chaves, tesouros, item sendo pego) desde o PRIMEIRO passo. Ela leva varios quadros para abrir (espera a
-- vez, o save, a camera, a maleta carregar), e nesse tempo isOpenGui ainda diz "fechada". Em 29/12, 03:17, o item saiu do chao nessa hora porque
-- o outro pegou, e ao confirmar na maleta o jogo fechou (InstanceGetFlowParam.subCountAll com o item vazio: provado pelo despejo).
local jan, jan_olhei, jan_abrindo = nil, -100, nil
gancho("ItemWindowGuiControlBehavior", "open", function(args)
    pcall(function()
        local a = sdk.to_int64(args[2])
        if not jan or jan:get_address() ~= a then jan = sdk.to_managed_object(args[2]):add_ref() end
    end)
end)
function coop_janela_item_aberta()
    local agora = os.clock()
    if not jan and agora - jan_olhei > 5 then -- so ate achar (ex.: depois do Reset scripts com a maleta ja aberta)
        jan_olhei = agora
        pcall(function()
            local l = cena():call("findComponents(System.Type)", sdk.typeof("chainsaw.ItemWindowGuiControlBehavior"))
            for _, b in ipairs(l and l:get_elements() or {}) do jan = b:add_ref(); break end
        end)
    end
    if not jan then return false end
    local ok, p = pcall(function() return jan:call("get_GameObject") and num(jan:call("get_CurrStep")) end)
    if not ok or not p then jan = nil; return false end
    if p < 3 then jan_abrindo = nil; return false end -- 0 a 2: esperando alguem abrir
    if p < 8 then -- 3 a 7: abrindo. Se nunca abrir, nao prende os avisos para sempre
        jan_abrindo = jan_abrindo or agora
        return agora - jan_abrindo < 20
    end
    jan_abrindo = nil
    return true -- 8 aberta, 9 e 10 fechando
end
-- rede de seguranca: se mesmo assim o item escolhido ja nao existe no chao (tambem por tempo ou troca de area), estes tres passos do jogo leem um
-- item vazio e fecham o jogo. Sem item no chao nao ha nada para descontar: pulo o passo. O que ja estava na maleta fica nela.
for _, m in ipairs({ "subCountAll", "subCount", "addCount" }) do
    gancho("InstanceGetFlowParam", m, function(args)
        local vazio = false
        pcall(function()
            local p = sdk.to_managed_object(args[2])
            if num(p:call("get_TargetDropItemType")) ~= 0 then return end
            local c = p:call("getDropItemContext")
            if not c then return end
            local f = ficha(c)
            vazio = not f or (num(f:get_field("Count")) or 0) <= 0
        end)
        if vazio then
            L("o item escolhido na maleta ja nao estava no chao: pulei " .. m)
            return sdk.PreHookResult.SKIP_ORIGINAL
        end
    end)
end
local function menu_aberto()
    if coop_janela_item_aberta() then return true end
    local ok, v = pcall(function()
        local gm = gerente("GuiManager")
        for _, t in ipairs({ 61, 62, 56, 60, 65 }) do -- maleta, janela de pegar item, loja (a escolha e a compra), busca
            if gm:call("isOpenGui(chainsaw.GuiType, chainsaw.RenderOutputType)", t, 2) == true then return true end
        end
        return false
    end)
    return ok and v
end

coop_partilha_menu_aberto = menu_aberto
local function conferir_na_mao()
    if next(na_mao) == nil or menu_aberto() then return end
    local l = na_mao
    na_mao = {}
    for _, x in pairs(l) do
        tentar("pegar depois", function()
            local f = ficha(x.c)
            local agora = f and num(f:get_field("Count")) or 0
            if agora < x.tinha then pegou(x.c, agora - x.tinha, x.tinha) else L("desistiu de pegar") end
        end)
    end
end
local segurando_desde = nil
local function ocupado() -- no meio de pegar, usar ou ser agarrado: nada some do chao agora (no maximo 8 s)
    local ok, v = pcall(function() local c = jogador(); return ((not coop_ctx_inteiro or coop_ctx_inteiro(c)) and c:call("get_IsEventLocked") == true) or c:call("get_IsJacked") == true or c:call("get_IsBoxBreak") == true end)
    if not (ok and v) then segurando_desde = nil; return false end
    segurando_desde = segurando_desde or os.clock()
    return os.clock() - segurando_desde < 8
end
local function tirar(c, id, sobrou, quem)
    local f = ficha(c)
    if not f or num(f:get_field("ItemID")) ~= id then return end
    local saiu = deixar(c, sobrou)
    if saiu <= 0 then return end
    if tipo_do_item(id) == DINHEIRO then dar_dinheiro(saiu) end
    quantos.dele_itens = quantos.dele_itens + 1
    L(string.format("parceiro pegou %d x%d de %s", id, saiu, quem))
end
local TIPO = {}
local function trocar_depois(ev) -- v119: vai para o comeco da fila, na ordem em que chegou: vale antes do que o outro pegou
    local i = 1
    while fila_dele[i] and fila_dele[i][2] == "d" do i = i + 1 end
    table.insert(fila_dele, i, ev)
end
function TIPO.b(ev)
    if opcoes() & 1 == 0 then return end
    local cod, classe = ev[3], num(ev[4])
    if type(cod) ~= "string" or not CLASSES[classe or 0] then return end
    if coop_historia_tem and coop_historia_tem(tonumber(cod, 16) or 0) then return end -- v115: peca da historia vai por estado (coop_historia.lua)
    pend_obj[cod] = { classe = classe, t = os.clock(), agora = true }
end
-- v111: avisos de outros scripts (coop_mundo.lua: elevador e chuveiro), com a mesma garantia de chegar dos daqui
function coop_evento_mandar(nome, ...) if not pausado then anotar({ "m", nome, ... }) end end
function TIPO.m(ev)
    if opcoes() & 1 == 0 then return end
    local f = coop_evento_ao and coop_evento_ao[ev[3]]
    if f then f(table.unpack(ev, 4)) end
end
function TIPO.k(ev)
    if opcoes() & 1 == 0 or type(ev[3]) ~= "string" or not DERRUBAR[ev[4]] then return end
    pend_escada[#pend_escada + 1] = { cod = ev[3], acao = num(ev[4]), ate = os.clock() + 6 }
end
function TIPO.s(ev)
    if opcoes() & 1 == 0 or type(ev[3]) ~= "string" then return end
    -- os inimigos daqui tambem levantam: so ajuda se em 1,5 s ela continuar no chao
    pend_escada[#pend_escada + 1] = { cod = ev[3], acao = 11, ate = os.clock() + 6, depois = os.clock() + 1.5 }
end
function TIPO.d(ev)
    if opcoes() & 6 == 0 then return end
    local cod, ordem, id, n = ev[3], num(ev[4]), num(ev[5]), num(ev[6])
    if type(cod) ~= "string" or not ordem or not id or not n or not (num(ev[10]) and num(ev[11]) and num(ev[12])) then return end
    local k = cod .. ":" .. ordem
    local s = sorteados[k]
    local novo = { cod = cod, ordem = ordem, id = id, n = n, sobrou = n, balas = num(ev[7]), uso = com_sinal(ev[8]), efeito = com_sinal(ev[9]),
        pos = { x = ev[10], y = ev[11], z = ev[12] }, fase = num(ev[13]) or -1, t = os.clock(), dele = true }
    if s then
        -- os dois sortearam ao mesmo tempo: vale o de quem hospeda
        if s.dele or mando() or (s.id == id and s.n == n) then return end
        local c = s.local_ and contexto_caido(s.local_)
        local f = ficha(c)
        local mexido = s.id ~= 0 and (not f or num(f:get_field("Count")) ~= s.n)
        if mexido then s.dele = true; return end -- ja peguei o meu: fica assim
        if c and menu_aberto() then trocar_depois(ev); return end -- v119: posso estar com este item escolhido na maleta
        local pos = s.pos
        if c then local ok, p = pcall(function() return c:call("getPosition") end); if ok and p then pos = p end; deixar(c, 0) end
        if s.local_ then chave_do[s.local_] = nil end
        novo.rolou = true
        guardar_sorteio(novo)
        L("sorteio " .. k .. ": troquei o meu pelo de quem hospeda")
        if id ~= 0 then criar_item(k, novo, pos) else novo.nasceu = true end
        return
    end
    guardar_sorteio(novo)
    conta[cod] = math.max(conta[cod] or 0, ordem)
end
function TIPO.q(ev)
    if opcoes() & 2 == 0 then return end
    local s = sorteados[tostring(ev[3]) .. ":" .. (num(ev[4]) or 0)]
    local id, sobrou = num(ev[5]), num(ev[6])
    if not s or not sobrou or not some_para_os_dois(id) then return end
    if s.id ~= id then -- cada um tinha sorteado o seu e ele ja pegou o dele: esta queda foi de um so, a minha some
        if s.id == 0 or not some_para_os_dois(s.id) then return end
        local m = contas[s.cod .. ":" .. s.ordem]
        if m and m.id == s.id and not mando() and recebendo_em - m.t < JANELA and m.meu > m.acertado then -- v107: e eu ja tinha pego a minha
            m.acertado = m.meu
            L("cada um pegou um item da mesma queda: cada um fica com o seu")
        end
        s.sobrou = 0
        local c = s.nasceu and s.local_ and contexto_caido(s.local_)
        if c then deixar(c, 0) end
        return
    end
    if tipo_do_item(id) ~= DINHEIRO then sobrou = ele_levou(s.cod .. ":" .. s.ordem, id, sobrou, num(ev[7])) or sobrou end
    if not s.nasceu then
        local saiu = s.sobrou - sobrou
        s.sobrou = math.min(s.sobrou, sobrou)
        if saiu > 0 and tipo_do_item(id) == DINHEIRO then dar_dinheiro(saiu) end
        return
    end
    s.sobrou = math.min(s.sobrou, sobrou)
    local c = s.local_ and contexto_caido(s.local_)
    if c then tirar(c, id, sobrou, s.local_) end
end
function TIPO.p(ev)
    if opcoes() & 2 == 0 then return end
    local cod, id, sobrou = ev[3], num(ev[4]), num(ev[5])
    if type(cod) ~= "string" or not sobrou or not some_para_os_dois(id) then return end
    local c = contexto_fixo(cod)
    if not c then return "depois" end
    if not ev.contado and tipo_do_item(id) ~= DINHEIRO and ficha(c) and num(ficha(c):get_field("ItemID")) == id then
        ev.contado = true
        sobrou = ele_levou(cod, id, sobrou, num(ev[6])) or sobrou
    end
    tirar(c, id, sobrou, cod)
end
function TIPO.l(ev)
    if opcoes() & 2 == 0 then return end
    local id, n, sobrou, x, y, z = num(ev[3]), num(ev[4]), num(ev[5]), ev[6], ev[7], ev[8]
    if not some_para_os_dois(id) or not n or not sobrou or not (num(x) and num(y) and num(z)) then return end
    local melhor, quem, d0 = nil, nil, 4
    local en = gerente("DropItemManager"):get_field("_LostItemContext"):call("get_Values"):call("GetEnumerator")
    while en:call("MoveNext") do
        local itens = en:call("get_Current"):call("get_Values"):call("GetEnumerator")
        while itens:call("MoveNext") do
            local c = itens:call("get_Current")
            local f = ficha(c)
            if f and num(f:get_field("ItemID")) == id and num(f:get_field("Count")) == n then
                local p, cod = c:call("getPosition"), codigo(c)
                local d = (p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2
                if d < d0 and not chave_do[cod] and not (coop_item_dado and coop_item_dado(cod)) then melhor, quem, d0 = c, cod, d end
            end
        end
    end
    if melhor then tirar(melhor, id, sobrou, quem); return end
    -- v107: nao esta mais no chao: eu peguei o mesmo ha pouco?
    for i, m in ipairs(meus_soltos) do
        if m.id == id and m.tem == n and recebendo_em - m.t < JANELA and (m.x - x) ^ 2 + (m.y - y) ^ 2 + (m.z - z) ^ 2 < 4 then
            table.remove(meus_soltos, i)
            ele_levou(m.k, id, sobrou, n - sobrou)
            return
        end
    end
end
function TIPO.t(ev) -- so quem hospeda recebe isto
    local id, n = num(ev[3]), num(ev[4])
    if opcoes() & 2 == 0 or not mando() or not id or not n or n <= 0 or not some_para_os_dois(id) or tipo_do_item(id) == DINHEIRO then return end
end
function TIPO.z() end

local ultimo_pacote = -1
local function receber()
    if not coop_ler_remoto or not coop_remoto_seq or coop_remoto_seq == ultimo_pacote then return end
    local r = coop_ler_remoto()
    ultimo_pacote = coop_remoto_seq
    local o = r and r.ob
    if type(o) ~= "table" or not num(o.e) or type(o.a) ~= "table" then
        if r and dele and os.clock() - dele_em > 3 then dele = nil end -- voltou com uma versao antiga
        return
    end
    local e = num(o.e)
    if not dele or dele.e ~= e then
        L("parceiro em jogo" .. (dele and ": partida nova dele" or "") .. (o.h == 1 and ", hospeda" or ""))
        cortar_velhos()
        recebi = math.max(0, (num(o.m) or 1) - 1)
    end
    dele = { e = e, h = o.h == 1, o = num(o.o) or 0 }
    dele_em = os.clock()
    if num(o.a[1]) == nascido then cortar(num(o.a[2]) or 0) end
    local m = num(o.m) or 1
    if recebi < m - 1 then recebi = m - 1 end
    if type(o.l) ~= "table" then return end
    for _, ev in ipairs(o.l) do
        local n = type(ev) == "table" and num(ev[1])
        if n == recebi + 1 then
            recebi = n
            -- o sorteio dele vale na hora, mesmo no meio de uma cena: o meu jogo pode sortear no proximo quadro
            if ev[2] == "d" then tentar("evento d", TIPO.d, ev)
            elseif TIPO[ev[2]] then ev.em = os.clock(); fila_dele[#fila_dele + 1] = ev end
        end
    end
end

local vez_classe = 0
local function objetos()
    if next(pend_obj) == nil then return end
    -- o que acabou de chegar vai na hora; o que espera a area carregar, uma classe por vez, duas vezes por segundo
    local por = {}
    for cod, p in pairs(pend_obj) do
        if p.agora then p.agora = nil; por[p.classe] = por[p.classe] or {}; por[p.classe][cod] = p end
    end
    if next(por) == nil then
        if os.clock() - vez_classe < 0.5 then return end
        vez_classe = os.clock()
        local velho
        for _, p in pairs(pend_obj) do if not velho or (p.olhei or 0) < (velho.olhei or 0) then velho = p end end
        por[velho.classe] = {}
        for cod, p in pairs(pend_obj) do if p.classe == velho.classe then por[velho.classe][cod] = p; p.olhei = os.clock() end end
    end
    for classe, cods in pairs(por) do
        for cod, g in pairs(achar("chainsaw." .. CLASSES[classe], cods)) do
            local p = pend_obj[cod]
            local ok, r = pcall(abrir, g, classe, cod, os.clock() - p.t < 1.5)
            if not ok then erro("abrir", r) end
            if r or not ok then pend_obj[cod] = nil end
        end
    end
end
local escadas_em = -1
local function escadas()
    if #pend_escada == 0 then return end
    local agora, resta, cods = os.clock(), {}, {}
    if agora - escadas_em < 0.1 then return end -- procura no mapa 10 vezes por segundo, e nao em todo quadro
    escadas_em = agora
    for _, e in ipairs(pend_escada) do cods[e.cod] = true end
    local g = achar(ESCADA, cods)
    for _, e in ipairs(pend_escada) do
        local o, fica = g[e.cod], true
        if o then
            local rot, rno = num(o:get_field("_Routine")), num(o:call("get_Rno"))
            if e.acao == 11 then
                if agora >= e.depois then
                    fica = false
                    if rot == 0 then o:set_field("_Routine", 5); o:call("set_Rno", 0); L("parceiro: escada " .. e.cod .. " em pe") end
                end
            elseif e.feita then
                if agora >= e.feita + 3 then -- o jogo devia ter deitado ela sozinho
                    fica = false
                    if rot == 5 and o:call("getGmFlag") ~= true then o:set_field("_Routine", 0); o:call("set_Rno", 0); L("reserva: escada " .. e.cod .. " deitada direto") end
                end
            elseif rot == 5 and rno == 1 then
                aplicando = true
                local ok, er = pcall(function() o:call("executeFSMAction", e.acao) end)
                aplicando = false
                if not ok then erro("derrubar", er); fica = false else e.feita, e.ate = agora, agora + 5 end
                quantos.dele_objetos = quantos.dele_objetos + 1
                L("parceiro: escada " .. e.cod .. " derrubada")
            elseif rot == 0 then fica = false end -- ja esta no chao
        end
        if fica and agora < e.ate then resta[#resta + 1] = e end
    end
    pend_escada = resta
end
-- item que caiu no jogo dele e o meu jogo nao sorteou (inimigo ou caixa que nao existe aqui): nasce quando eu chego perto
local olhei_itens = 0
local function itens_dele(p)
    if os.clock() - olhei_itens < 0.5 then return end
    olhei_itens = os.clock()
    for _, k in ipairs(ordem_lista) do
        local s = sorteados[k]
        if s and s.dele and not s.nasceu and s.id ~= 0 and s.sobrou > 0 then
            local ha = os.clock() - s.t
            if ha > 600 then s.nasceu = true
            elseif ha > 4 and (not pend_obj[s.cod] or ha > 20) and (p.x - s.pos.x) ^ 2 + (p.z - s.pos.z) ^ 2 < 625 and math.abs(p.y - s.pos.y) < 6 then
                criar_item(k, s, s.pos)
                L("item do parceiro criado aqui: " .. s.id .. " x" .. s.sobrou)
                return
            end
        end
    end
end

local function trabalhar()
    if pausado then return end
    tentar("receber", receber)
    local ctx = jogador()
    if not ctx or (coop_leon_pronto and not coop_leon_pronto(ctx)) then
        if not ctx then no_jogo_desde = nil end
        return
    end
    no_jogo_desde = no_jogo_desde or os.clock()
    if em_evento() then return end
    conferir_na_mao()
    local n, adiar = 0, nil
    while #fila_dele > 0 and n < 6 do
        local ev = fila_dele[1]
        -- nao tira item do chao com a maleta aberta: pode ser justamente o que a pessoa esta pegando
        if ev[2] == "q" or ev[2] == "p" or ev[2] == "l" or ev[2] == "t" or ev[2] == "d" then
            if adiar == nil then adiar = menu_aberto() or ocupado() end
            if adiar then break end
        end
        table.remove(fila_dele, 1); n = n + 1
        recebendo_em = ev.em or os.clock()
        if tentar("evento " .. tostring(ev[2]), TIPO[ev[2]], ev) == "depois" then
            if #pend_itens < 100 then pend_itens[#pend_itens + 1] = ev end
        end
    end
    if #pend_itens > 0 and #fila_dele == 0 and os.clock() - olhei_itens > 0.4 and not menu_aberto() and not ocupado() then -- v119: este caminho nao esperava a maleta
        local ev = table.remove(pend_itens, 1)
        recebendo_em = ev.em or os.clock()
        if tentar("item guardado", TIPO.p, ev) == "depois" then pend_itens[#pend_itens + 1] = ev end
    end
    if #devolver > 0 and not menu_aberto() then tentar("maleta", acertar_maleta) end
    tentar("objetos", objetos)
    tentar("escadas", escadas)
    if sorteio_junto() then tentar("itens", itens_dele, ctx:call("get_Position")) end
end
re.on_pre_application_entry("UpdateBehavior", trabalhar)

local esquecer_em = 0
re.on_frame(function()
    if aviso and os.clock() < aviso_ate then draw.text(aviso, 20, 480, 0xFF66DD66) end
    if os.clock() - esquecer_em > 30 then
        for k, c in pairs(contas) do if os.clock() - c.visto > 900 then contas[k] = nil end end
        esquecer_em = os.clock(); if erros > 0 and not pausado then erros = erros - 1 end end end)

-- ===== save carregado: comeca de novo =====
-- O botao "Reiniciar o co-op" e a troca de personagem nao passam por aqui de verdade: a partida e a mesma, e o que foi combinado fica.
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    esperando, atual, criando = {}, nil, nil
    if coop_reset_manual then
        erros, pausado = 0, false
        for _, p in pairs(pend_obj) do p.agora = true end
        return
    end
    partida_nova()
    diario, primeiro, ultimo = {}, 1, 0
    sorteados, conta, conta_so, chave_do, ordem_lista = {}, {}, {}, {}, {}
    fila_dele, pend_obj, pend_escada, pend_itens = {}, {}, {}, {}
    contas, devolver, meus_soltos = {}, {}, {}
    na_mao, destrancadas, chaves_dela, gastei = {}, {}, {}, nil
    no_jogo_desde = os.clock()
    L("save carregado: comecei uma lista nova")
end

-- ===== menu (F10 > Jogo e F10 > Inimigos) =====
local function rodape(U)
    if pausado then U.info(TR("Parou nesta sessão por causa de um erro. Reinicie o jogo.", "Stopped for this session because of an error. Restart the game."), U.VERMELHO)
    elseif coop_versao_dele and not parceiro() then U.info(TR("Seu parceiro precisa da mesma versão do mod.", "Your partner needs the same version of the mod."), U.AMARELO) end
end
function coop_partilha_menu(U)
    U.cartao("jog_partilha", TR("Escadas, caixas e baús", "Ladders, crates and chests"), function()
        if dele and not mando() then
            U.info(dele.o & 1 ~= 0 and TR("Quem hospeda ligou.", "The host turned this on.") or TR("Quem hospeda desligou.", "The host turned this off."))
        else
            local m, v = U.chave("partilha_obj", TR("Iguais nos dois jogos", "The same in both games"),
                TR("O que um derruba, quebra ou abre acontece também no jogo do outro.", "What one of you knocks down, breaks or opens also happens in the other's game."), op.objetos)
            if m then op.objetos = v; salvar_op() end
        end
        rodape(U)
    end)
end
-- v107: junto dos modos aleatorios, desligado de fabrica. Vale a escolha de quem hospeda
function coop_partilha_menu_itens(U)
    U.cartao("ini_partilha", TR("Itens entre vocês dois", "Items between the two of you"), function()
        local on
        if dele and not mando() then
            on = dele.o & 2 ~= 0
            U.info(on and TR("Quem hospeda ligou: quem pega leva.", "The host turned this on: whoever picks an item up keeps it.")
                or TR("Quem hospeda deixou desligado: cada um pega o seu.", "The host left this off: each of you picks up your own."))
        else
            on = op.itens
            local m, v = U.chave("partilha_itens", TR("Dividir os itens", "Share items"),
                TR("Quem pega leva, e o item some para o outro. Desligado, cada um pega o seu.", "Whoever picks an item up keeps it, and it disappears for the other. When off, each of you picks up your own."), op.itens)
            if m then op.itens, on = v, v; salvar_op() end
        end
        if on then
            U.info(TR("Dividem: munição, recursos, ervas, sprays e granadas. O dinheiro vai para os dois. Armas, chaves e tesouros: cada um pega o seu.",
                "Shared: ammo, resources, herbs, sprays and grenades. Money goes to both of you. Guns, keys and treasures: each of you picks up your own."))
            U.info(TR("Se os dois pegarem o mesmo item juntos, cada um fica com o seu.", "If you both pick up the same item at once, each of you keeps yours."))
        end
        rodape(U)
    end)
end
-- para os testes e para o registro
function coop_partilha_estado()
    return { e = nascido, on = parceiro(), mando = mando(), opcoes = opcoes(), primeiro = primeiro, ultimo = ultimo, recebi = recebi,
        fila = #fila_dele, empates = empates, devolver = #devolver, erros = erros, pausado = pausado, prontos = prontos, quantos = quantos }
end
local falta = {}
for n, ok in pairs(prontos) do if not ok then falta[#falta + 1] = n end end
L("script carregado" .. (#falta > 0 and "; sem os ganchos: " .. table.concat(falta, ", ") or ""))
