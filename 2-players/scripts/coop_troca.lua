-- coop_troca.lua: troca a APARENCIA do seu personagem no meio do jogo (F10 > Voce).
-- Voce continua se mexendo como o Leon (mesmas animacoes, armas e voz); so a roupa, a cabeca e o cabelo mudam.
-- As pecas novas ficam penduradas no corpo do Leon (mesmas juntas), entao o posicao.lua ja manda
-- elas para o parceiro e o boneco dele mostra o personagem novo. O nome do personagem vai na placa (campo pc).
-- Ideia: so malha (via.render.Mesh), nunca prefab de cabeca (prefab de cabeca solto fecha o jogo).
-- v112: cada pessoa tem a lista de roupas dela (as montagens sao as do proprio jogo, lidas das tabelas de roupa dele). Peca:
-- "malha" ou "malha=material" (mesma malha com outra textura). off = grupos da malha que o jogo deixa escondidos; mat = materiais fora.
local PERS = {
    -- Leon: a cabeca (e o cabelo, se a roupa nao trouxer outro) continua a do jogo, com o rosto mexendo; so o corpo e trocado
    { id = "leon", nome = "Leon", leon = true, roupas = {
        { id = "jogo", nome = "A do jogo", en = "The game's own" },
        { id = "jaqueta", nome = "Jaqueta de couro", en = "Leather jacket", p = { "cha002_00", "cha002_01" }, off = { cha002_00 = { 3 } } },
        { id = "colete", nome = "Colete tático", en = "Tactical vest", p = { "cha000_00", "cha001_00" }, off = { cha000_00 = { 3, 4 }, cha001_00 = { 0, 1, 2 } } },
        { id = "colete_gasto", nome = "Colete (gasto)", en = "Vest (worn)", p = { "cha000_00=cha000_00e", "cha001_00=cha001_00e" }, off = { cha000_00 = { 3, 4 }, cha001_00 = { 0, 1, 2 } } },
        { id = "camiseta", nome = "Camiseta", en = "T-shirt", p = { "cha000_00" }, off = { cha000_00 = { 3, 4 } } },
        { id = "terno", nome = "Terno e chapéu", en = "Suit and hat", p = { "cha003_00", "cha003_20" } },
        { id = "uniforme", nome = "Uniforme", en = "Uniform", p = { "cha008_00" }, off = { cha008_00 = { 3 } } },
        { id = "dlc1", nome = "Extra 1", en = "Extra 1", dlc = true, p = { "cha004_00_TU1" } },
        { id = "dlc2", nome = "Extra 2", en = "Extra 2", dlc = true, p = { "cha005_00_TU1", "cha005_10_TU1", "cha005_20_TU1" } },
        { id = "dlc3", nome = "Extra 3", en = "Extra 3", dlc = true, p = { "cha006_00_TU1", "cha006_10_TU1", "cha006_20_TU1", "cha006_30_TU1" } },
        { id = "dlc4", nome = "Extra 4", en = "Extra 4", dlc = true, p = { "cha007_00_TU1", "cha007_20_TU1" } },
    } },
    { id = "ashley", nome = "Ashley", roupas = {
        { id = "casaco", nome = "Casaco", en = "Jacket", p = { "cha100_00", "cha100_01", "cha100_10", "cha100_20" } },
        { id = "casaco_gasto", nome = "Casaco (gasto)", en = "Jacket (worn)", p = { "cha100_00=cha100_00c", "cha100_01=cha100_01c", "cha100_10=cha100_10b", "cha100_20" } },
        { id = "sueter", nome = "Suéter", en = "Sweater", p = { "cha101_00", "cha101_01", "cha100_10", "cha100_20" } },
        { id = "sueter_gasto", nome = "Suéter (gasto)", en = "Sweater (worn)", p = { "cha101_00=cha101_00c", "cha101_01", "cha100_10=cha100_10d", "cha100_20" } },
        { id = "renda", nome = "Vestido de renda", en = "Lace dress", p = { "cha103_00", "cha100_10", "cha103_20" } },
        { id = "armadura", nome = "Armadura", en = "Suit of armor", p = { "cha104_00", "cha104_01", "cha100_10" } },
        { id = "dlc1", nome = "Extra 1", en = "Extra 1", dlc = true, p = { "cha102_00", "cha102_10", "cha102_20" } },
    } },
    { id = "hunnigan", nome = "Hunnigan", p = { "chb200_00", "chb200_01", "chb200_10", "chb200_20" } },
    { id = "luis", nome = "Luis", roupas = {
        { id = "jaqueta", nome = "Jaqueta", en = "Jacket", p = { "cha300_00", "cha300_10", "cha300_20" } },
        { id = "colete", nome = "Colete", en = "Waistcoat", p = { "chi101_00", "cha300_10", "cha300_20" } },
    } },
    -- v111: alguns grupos o jogo deixa escondidos (lidos dos prefabs dela): o 98 do corpo sao os arranhoes no braco, e o 1 da cabeca e a
    -- lente de contato por dentro dos olhos.
    { id = "ada", nome = "Ada", roupas = {
        { id = "tatica", nome = "Tática", en = "Tactical", p = { "cha800_00", "cha800_10", "cha800_20" }, off = { cha800_00 = { 98 }, cha800_10 = { 1 } } },
        { id = "campanha", nome = "Suéter da campanha", en = "Campaign sweater", p = { "cha200_00", "cha200_10", "cha200_20" }, off = { cha200_00 = { 1 } } },
        { id = "vestido", nome = "Vestido vermelho", en = "Red dress", p = { "cha801_00", "cha801_01", "cha800_10", "cha800_20" },
            off = { cha801_00 = { 98 }, cha801_01 = { 0, 1 }, cha800_10 = { 1 } } },
        { id = "casual", nome = "Casual", en = "Casual", p = { "cha803_00", "cha803_10", "cha800_20" }, off = { cha803_00 = { 98 }, cha803_10 = { 1 } } },
        -- esta roupa traz uma mascara com capuz no lugar do rosto e do cabelo (material Props) e o cordao dela (String). O pedido foi so a
        -- roupa: a mascara sai, e ficam o rosto e o cabelo da Ada
        { id = "saia", nome = "Blusa clara e saia", en = "Light blouse and skirt", p = { "cha804_00", "cha800_10", "cha800_20" }, off = { cha800_10 = { 1 } },
            mat = { cha804_00 = { "props_mat", "string_mat" } } },
    } },
    { id = "krauser", nome = "Krauser", roupas = {
        { id = "merc", nome = "Mercenários", en = "Mercenaries", p = { "chi200_00", "chi200_10", "chi200_21" },
            mat = { chi200_00 = { "l_arm_mat", "r_arm_mat", "body00_mat", "film2_mat", "film_mat" } } },
        { id = "campanha", nome = "Campanha", en = "Campaign", p = { "chb700_00", "chb700_10", "chb700_21" } },
    } },
    { id = "hunk", nome = "HUNK", p = { "chi300_00", "chi300_10" }, off = { chi300_00 = { 3 } } }, -- v111: o jogo esconde esse grupo
    -- v90: a roupa do Wesker no Mercenarios (prefabs chi500) usa as malhas da pasta chj0 (feitas para o Separate Ways).
    -- A cabeca tem dois oculos: o grupo 1 e o normal; o grupo 2, de lente vermelha, ficaria por cima dele.
    { id = "wesker", nome = "Wesker", roupas = {
        { id = "merc", nome = "Mercenários", en = "Mercenaries", p = { "chj000_00", "chj000_10", "chj000_20" }, off = { chj000_10 = { 2 } } },
        { id = "jaqueta", nome = "Jaqueta", en = "Jacket", p = { "chj001_00", "chj000_10", "chj000_20" }, off = { chj000_10 = { 2 } } },
        { id = "campanha", nome = "Colete da campanha", en = "Campaign vest", p = { "cha600_00", "cha600_10", "cha600_20" } },
    } },
    -- v90: Salazar humano (o do chefe e outro, chf6). E bem mais baixo que o Leon (cabeca a 1,26 m, a do Leon a 1,64 m).
    { id = "salazar", nome = "Salazar", p = { "chb600_00", "chb600_01", "chb600_10", "chb600_20" }, baixinho = true },
}
local POR_ID = {}
for _, p in ipairs(PERS) do POR_ID[p.id] = p end
-- v117: os acessorios da Ada (menu Extras do jogo, "Acessorio da Ada"). Sao os dela mesma, do Separate Ways, lidos do jogo instalado; o mod so
-- diz qual usar. O numero e o do proprio jogo (chainsaw.CostumeAccessory). m = malha, mt = material (sem o final), cab = "troca" (outra cor do
-- cabelo) ou "tira" (o chapeu cobre o cabelo). ef = o efeito que o jogo da a ele; gemeo = o acessorio do Leon com o mesmo efeito, usado
-- quando a campanha nao tem o dela na tabela. Os outros sao so aparencia no jogo tambem.
local AC = { pecas_de = {}, falhou = {}, qual = {}, lista = {
    { id = 2001, m = "ac30/ac3000/10/ac3000_10", nome = "Óculos (Retangulares)", en = "Glasses (Rectangle)" },
    { id = 2002, m = "ac30/ac3001/10/ac3001_10", nome = "Óculos (Windsor)", en = "Glasses (Windsor)" },
    { id = 2003, m = "ac30/ac3002/10/ac3002_10", nome = "Óculos (Redondos)", en = "Glasses (Round)" },
    { id = 2004, m = "ac31/ac3100/10/ac3100_10", nome = "Óculos de Sol (Windsor)", en = "Sunglasses (Windsor)" },
    { id = 2005, m = "ac31/ac3101/10/ac3101_10", nome = "Óculos de Sol (Grandes)", en = "Sunglasses (Oversized)" },
    { id = 2006, m = "ac31/ac3102/10/ac3102_10", nome = "Óculos de Sol (Browline)", en = "Sunglasses (Browline)" },
    { id = 2008, m = "ac33/ac3300/10/ac3300_10", nome = "Conjunto da Condessa", en = "Countess Set",
        por_roupa = { vestido = "ac33/ac3304/10/ac3304_10", casual = "ac33/ac3301/10/ac3301_10" } }, -- o jogo troca a malha pelo corpo
    { id = 2009, m = "ac34/ac3400/10/ac3400_10", nome = "Brinco de Urso Fofo", en = "Cute Bear Earring" },
    { id = 2011, cab = "troca", mt = "ac36/ac3600/30/ac3600_30", nome = "Cor do Cabelo (Loiro)", en = "Hair Color (Blonde)" },
    { id = 2007, cab = "troca", mt = "ac36/ac3601/30/ac3601_30", nome = "Cor do Cabelo (Verde)", en = "Hair Color (Green)" },
    { id = 2015, m = "ac38/ac3800/20/ac3800_20", nome = "Conjunto de Lobo", en = "Wolf Set", ef = "luta", gemeo = 1018 },
    { id = 2017, m = "ac40/ac4000/10/ac4000_10", cab = "tira", nome = "Chapéu de Urso", en = "Bear Hat", ef = "faca", gemeo = 1019 },
    { id = 2014, m = "ac37/ac3700/10/ac3700_10", cab = "tira", nome = "Chapéu de Galinha", en = "Chicken Hat", ef = "dano", gemeo = 1017 },
    { id = 2016, m = "ac39/ac3900/10/ac3900_10", nome = "Conjunto de Gato", en = "Cat Set", ef = "municao", gemeo = 1020 },
} }
AC.RAIZ, AC.CABELO = "_AnotherOrder/Character/ac/", "_Mercenaries/Character/ch/cha8/cha800/20/cha800_20"
-- nome da peca igual ao do Leon, para o boneco do parceiro montar do mesmo jeito
local function nome_peca(nn)
    if nn == "00" then return "body" elseif nn:sub(1, 1) == "0" then return "jacket" elseif nn:sub(1, 1) == "1" then return "head" end
    return nn:sub(1, 1) == "3" and "hair2" or "hair"
end
-- "cha100_00=cha100_00c" -> caminho da malha, caminho do material (sem o final), nome da malha, numero da peca
local function endereco_peca(peca)
    local malha, mat = peca:match("^([^=]+)=?(.*)$")
    if mat == "" then mat = malha end
    local function c(n)
        local b, nn = n:match("^(%w+)_(%d%d)")
        local raiz = (b:find("^cha8") or b:find("^ch[ij]")) and "_Mercenaries" or "_Chainsaw"
        return raiz .. "/Character/ch/" .. b:sub(1, 4) .. "/" .. b .. "/" .. nn .. "/" .. n, nn
    end
    local cm, nn = c(malha)
    return cm, (c(mat)), malha, nn
end

local roupa = {}          -- pessoa -> roupa escolhida (nil = a primeira da lista)
local ANTIGOS = { ada_vestido = { "ada", "vestido" }, ada_casual = { "ada", "casual" }, ada_saia = { "ada", "saia" } } -- ate a v111 cada roupa era uma pessoa
local function roupa_de(id)
    local p = POR_ID[id]
    if not p.roupas then return p end
    for _, r in ipairs(p.roupas) do if r.id == roupa[id] then return r end end
    return p.roupas[1]
end
local escolhido = "leon"
pcall(function()
    local c = json.load_file("coop/troca.json")
    if c and type(c.r) == "table" then for k, v in pairs(c.r) do if type(v) == "string" then roupa[k] = v end end end
    local v = c and ANTIGOS[c.id]
    if c and type(c.a) == "table" and type(c.a.ada) == "number" then AC.qual.ada = math.floor(c.a.ada) end -- v117: o acessorio dela
    if v then escolhido, roupa[v[1]] = v[1], v[2] elseif c and type(c.id) == "string" and POR_ID[c.id] then escolhido = c.id end
end)
local function sem_troca() return escolhido == "leon" and not roupa_de("leon").p end -- o Leon com a roupa que o jogo deu a ele
local function chave_escolha() return escolhido .. "/" .. tostring(roupa_de(escolhido).id) end
local frame = 0
local criadas = {}        -- { end_go, mesh, n, m, criado }
local montado_para = nil  -- id do personagem montado agora
local corpo_end, pasta_end = nil, nil
local escondidas = {}     -- endereco -> nome das pecas do Leon que este script escondeu (para mostrar de novo)
-- o que este script mudou no Leon fica tambem num arquivo: se os scripts forem reiniciados no meio,
-- a proxima vez desfaz (senao o Leon ficava invisivel e as armas fora do lugar)
local pendente = json.load_file("coop/troca_estado.json")
if type(pendente) ~= "table" or (not next(pendente.esc or {}) and not next(pendente.itens or {})) then pendente = nil end
local msg, msg_cor = nil, nil
local salvar_estado = nil
local falhou = {}         -- personagem que nao carregou neste jogo
local troca_v = nil       -- v84: andamento da troca (ver conferir)
local cache_res = {}

local function L(m) log.info("[coop_troca] " .. m) end
-- o acessorio que vale agora (so com a Ada), ou nil
function AC.atual()
    local a = escolhido == "ada" and AC.qual.ada
    if not a or AC.falhou[a] then return nil end
    for _, x in ipairs(AC.lista) do if x.id == a then return x end end
end
function AC.arquivos(x) -- malha e material, sem o final
    if x.cab == "troca" then return AC.CABELO, AC.RAIZ .. x.mt end
    return AC.RAIZ .. (x.por_roupa and x.por_roupa[roupa_de("ada").id] or x.m), AC.RAIZ .. x.m
end
function AC.salvar() pcall(json.dump_file, "coop/troca.json", { id = escolhido, r = roupa, a = AC.qual }) end

-- quem guarda e devolve os arquivos e o coop_0_pecas.lua; aqui fica so o que ja foi pedido (cache_res = {} pede tudo de novo)
local renovada = {}
local function recurso(caminho, tipo)
    local h = coop_arquivo(caminho, tipo, not cache_res[caminho])
    if h then cache_res[caminho] = true; return h end
    return nil
end
-- v119: o arquivo voltou para o jogo: a roupa que o usa e montada como da primeira vez quando for escolhida de novo
coop_ao_soltar_arquivo[#coop_ao_soltar_arquivo + 1] = function(caminho) if cache_res[caminho] then cache_res[caminho] = nil; renovada = {} end end

local mk_fld = sdk.find_type_definition("via.GameObject"):get_method("create(System.String, via.Folder)")

-- So mexe em objetos que estao vivos agora: sempre percorre os filhos do corpo do Leon,
-- nunca guarda objeto velho para mexer depois (o jogo pode ter apagado ao trocar de area).
local BASES = {}
local PASTA_LEON = "/Character/ch/cha0/"
do
    local ja = {}
    for _, p in ipairs(PERS) do
        for _, r in ipairs(p.roupas or { p }) do
            for _, x in ipairs(r.p or {}) do
                local b = "/" .. x:match("^(%w+_)")
                if not p.leon and not ja[b] then ja[b] = true; BASES[#BASES + 1] = b end
            end
        end
    end
end
local volta = nil -- v118 desempenho: na conferencia de cada 10 quadros, os filhos do Leon e a malha de cada um sao lidos uma vez so
local function caminho_malha(go)
    local v, a = volta, volta and go:get_address()
    if v and v.malha[a] ~= nil then return v.malha[a] or nil end
    local m = go:call("getComponent(System.Type)", sdk.typeof("via.render.Mesh"))
    if not m then return nil end
    local p = nil
    pcall(function() p = m:call("getMesh"):call("get_ResourcePath") end)
    if v and p then v.malha[a] = p end
    return p
end
local function e_de_troca(p)
    for _, b in ipairs(BASES) do if p:find(b, 1, true) then return true end end
    return false
end
-- v112: o corpo de uma roupa do Leon e uma malha da pasta dele, igual as pecas de verdade. A diferenca: o nosso fica solto (sem copiar as
-- juntas do corpo), e as do jogo copiam. Sem isso o mod apagaria a roupa de verdade.
local function peca_nossa(go, p)
    if not p then return false end
    if e_de_troca(p) then return true end
    if not p:find(PASTA_LEON, 1, true) or go:call("get_Name") ~= "body" then return false end
    return go:call("get_Transform"):call("get_SameJointsConstraint") == false
end
local ref_go = nil -- malha escondida do Leon, para medir a altura do quadril (calcular_escala)
local function enderecos_criadas()
    local s = {}
    for _, c in ipairs(criadas) do s[c.end_go] = true end
    if ref_go then s[ref_go:get_address()] = true end
    return s
end
-- v111: o que nao esta aqui some sozinho (coop_0_pecas.lua)
if coop_pecas_dono then coop_pecas_dono.eu = enderecos_criadas end
local function cada_filho(tr, fn)
    local v = volta
    if v and v.tr == tr then
        if not v.filhos then
            local l, f = {}, tr:call("get_Child")
            while f do
                l[#l + 1] = f:call("get_GameObject")
                f = f:call("get_Next")
            end
            v.filhos = l
        end
        for _, go in ipairs(v.filhos) do fn(go) end
        return
    end
    local f = tr:call("get_Child")
    while f do
        local go = f:call("get_GameObject")
        local prox = f:call("get_Next")
        if go then fn(go) end
        f = prox
    end
end

-- esconde as pecas de outro personagem que nao sao as de agora (ex.: sobra de antes de trocar de area)
local function limpar_extras(tr)
    local minhas = enderecos_criadas()
    cada_filho(tr, function(go)
        if not minhas[go:get_address()] and go:call("get_DrawSelf") then
            local p = caminho_malha(go)
            if peca_nossa(go, p) then
                go:call("set_DrawSelf", false)
                pcall(function() go:call("set_Name", "coop_apagado") end)
                cada_filho(go:call("get_Transform"), function(f) f:call("set_DrawSelf", false) end)
            end
        end
    end)
end

-- acessorio do Leon (oculos, chapeu...): malha "ac" + numero
function e_acessorio(p) return (p:match("([^/]+)$") or ""):match("^ac%d") ~= nil end
-- esconde as pecas de roupa do Leon (malhas da pasta ch/cha0) e os acessorios dele que estao no corpo
local function esconder_leon(tr)
    local minhas, do_leon, tem_cabeca, tem_cabelo = enderecos_criadas(), escolhido == "leon", false, false
    if do_leon then for _, c in ipairs(criadas) do if c.n == "head" then tem_cabeca = true elseif c.n == "hair" then tem_cabelo = true end end end
    cada_filho(tr, function(go)
        if go:call("get_DrawSelf") and not minhas[go:get_address()] then
            local p = caminho_malha(go)
            if do_leon and p and p:find(PASTA_LEON, 1, true) then
                -- v112: outra roupa do Leon: o rosto e o cabelo de verdade ficam (o rosto dele se mexe), a nao ser que a roupa traga os dela
                local nn = p:match("_(%d)%d[%w_]*%.mesh$")
                if (nn == "1" and not tem_cabeca) or (nn == "2" and not tem_cabelo) then return end
            end
            -- v73: so esconde acessorio VESTIDO (oculos etc., preso com as mesmas juntas do corpo).
            -- Acessorio segurado numa junta (lanterna ac0000 na mao esquerda, lanterna da Ashley ac03xx) fica:
            -- antes a lanterna sumia com os outros personagens e a luz dela apagava junto (partes escuras).
            if p and (p:find("/Character/ch/cha0/", 1, true)
                or (not do_leon and e_acessorio(p) and go:call("get_Transform"):call("get_SameJointsConstraint"))) then
                go:call("set_DrawSelf", false)
                escondidas[go:get_address()] = go:call("get_Name") or ""
                if salvar_estado then salvar_estado() end
            end
        end
    end)
end

-- mostra de novo so as pecas do Leon que este script escondeu
local function mostrar_leon(tr)
    if not next(escondidas) then return end
    cada_filho(tr, function(go)
        if escondidas[go:get_address()] and not go:call("get_DrawSelf") then go:call("set_DrawSelf", true) end
    end)
    escondidas = {}
    if salvar_estado then salvar_estado() end
end

-- segurança: se o Leon escolhido nao tem nenhuma peca de roupa aparecendo, mostra as dele que estao escondidas
local conferido_leon = nil
local function garantir_leon_visivel(tr, ce)
    if conferido_leon == ce then return end
    conferido_leon = ce
    local visiveis, escondidas_agora = 0, {}
    cada_filho(tr, function(go)
        local p = caminho_malha(go)
        if p and p:find("/Character/ch/cha0/", 1, true) then
            if go:call("get_DrawSelf") then visiveis = visiveis + 1 else escondidas_agora[#escondidas_agora + 1] = go end
        end
    end)
    if visiveis == 0 and #escondidas_agora > 0 then
        for _, go in ipairs(escondidas_agora) do go:call("set_DrawSelf", true) end
        L("Leon estava invisivel: mostrei " .. #escondidas_agora .. " pecas")
    end
end

-- v72: a troca so vale quando voce esta com o Leon. Na parte em que se controla a Ashley, o corpo do jogador e
-- outro (ch0a1z0, KindID 110000) e as pecas de verdade dela usam a mesma malha cha100 da troca: o limpar_extras
-- achava que eram sobra da troca e escondia todas (Ashley invisivel, so a lanterna e a sombra).
local LEON_KIND = 100000
local NOME_DO_JOGADOR = { [110000] = "Ashley" }
local jogador_leon, jogador_nome = true, nil
local devolvidas_log = nil
-- corpo que nao e o Leon: mostra de novo as pecas de verdade que versoes antigas esconderam (filhos diretos com
-- as mesmas juntas do corpo) e esconde o que sobrou da troca montada em cima dele (corpo solto, sem as mesmas juntas)
local function devolver_pecas_do_jogo(tr)
    local mostradas, tiradas = 0, 0
    cada_filho(tr, function(go)
        local p = caminho_malha(go)
        if not peca_nossa(go, p) then return end
        local t = go:call("get_Transform")
        if t:call("get_SameJointsConstraint") then
            if go:call("get_Name") == "coop_apagado" and not go:call("get_DrawSelf") then
                go:call("set_DrawSelf", true)
                cada_filho(t, function(f) f:call("set_DrawSelf", true) end)
                pcall(function() go:call("set_Name", nome_peca(p:match("_(%d%d)%.mesh$") or "00")) end)
                mostradas = mostradas + 1
            end
        elseif go:call("get_DrawSelf") then
            go:call("set_DrawSelf", false)
            pcall(function() go:call("set_Name", "coop_apagado") end)
            cada_filho(t, function(f) f:call("set_DrawSelf", false) end)
            tiradas = tiradas + 1
        end
    end)
    if mostradas + tiradas > 0 then
        devolvidas_log = mostradas .. " pecas do personagem mostradas de novo, " .. tiradas .. " sobras da troca tiradas"
        L(devolvidas_log)
    end
end

local function ler_malha(m)
    local r = {}
    for _, n in ipairs({ "get_MeshReady", "get_HasJoint", "get_LodCount", "get_ReadyToDraw", "get_MaterialReady", "get_Enabled" }) do
        local ok, v = pcall(function() return m:call(n) end)
        r[#r + 1] = n:gsub("get_", "") .. "=" .. (ok and tostring(v) or "erro")
    end
    local okd, d = pcall(function() return m:call("get_GameObject"):call("get_DrawSelf") end)
    r[#r + 1] = "DrawSelf=" .. (okd and tostring(d) or "erro")
    return table.concat(r, " ")
end
-- partes da malha que nao queremos (ex.: braco mutante do Krauser): esconde os materiais com estes nomes
local MATERIAIS_FORA = { "mut", "blade", "claw", "tentacle", "plaga", "parasite", "monster", "arm_b", "deform" }
local function limpar_materiais(m, base, fora)
    local nomes = {}
    local exatos = {}
    for _, f in ipairs(fora or {}) do exatos[f] = true end
    pcall(function()
        local n = m:call("get_MaterialNum") or 0
        for i = 0, n - 1 do
            local nome = tostring(m:call("getMaterialName", i))
            nomes[#nomes + 1] = i .. ":" .. nome
            local baixo = nome:lower()
            local tirar = exatos[baixo]
            for _, f in ipairs(MATERIAIS_FORA) do if baixo:find(f, 1, true) then tirar = true end end
            if tirar then m:call("setMaterialsEnable", i, false); nomes[#nomes] = nomes[#nomes] .. "(fora)" end
        end
    end)
    local partes = nil
    pcall(function() partes = m:call("getPartsEnableCount") end)
    L("materiais " .. base .. " partes=" .. tostring(partes) .. " : " .. table.concat(nomes, ", "))
end

-- v90: esconde grupos inteiros da malha (setPartsEnable usa o numero do grupo) e volta "110..." para o parceiro fazer igual
local function tirar_partes(m, lista)
    if not lista then return nil end
    local t, maior = {}, 0
    for _, i in ipairs(lista) do
        t[i] = true
        if i > maior then maior = i end
        pcall(function() m:call("setPartsEnable", i, false) end)
    end
    local s = {}
    for i = 0, maior do s[#s + 1] = t[i] and "0" or "1" end
    return table.concat(s)
end

local erro_maos = false
local corpo_novo = nil   -- { tr, end_go } do corpo do personagem novo (a pose dele e copiada do Leon)
local function montar(pers, corpo, pasta)
    local tr = corpo:call("get_Transform")
    corpo_novo = nil
    local tr_corpo_novo = nil
    local r = roupa_de(pers.id)
    local sem_cabelo = pers.id == "ada" and AC.atual() and AC.atual().cab ~= nil -- o chapeu cobre, ou vem outra cor
    for _, peca in ipairs(r.p or {}) do
        local base, base_mat, malha, nn = endereco_peca(peca)
        local h = not (sem_cabelo and nn:sub(1, 1) == "2") and recurso(base .. ".mesh", "via.render.MeshResource")
        if h then
            local ok, e = pcall(function()
                local nome = nome_peca(nn)
                if nome == "body" and tr_corpo_novo then nome = "jacket" end -- colete: outra malha 00 por cima do corpo
                local go = mk_fld:call(nil, nome, pasta):add_ref()
                if coop_peca_nova then coop_peca_nova(go, "eu") end
                go:call(".ctor")
                local m = go:call("createComponent(System.Type)", sdk.typeof("via.render.Mesh")):add_ref()
                m:call(".ctor()")
                m:call("setMesh", h)
                local mt = recurso(base_mat .. ".mdf2", "via.render.MeshMaterialResource")
                if mt then m:call("set_Material", mt) end
                coop_peca_usa(go, base .. ".mesh"); coop_peca_usa(go, base_mat .. ".mdf2")
                local t = go:call("get_Transform")
                if nome == "body" then
                    -- corpo novo: filho do Leon, sem copiar o tamanho dos ossos dele (senao fica esticado)
                    t:call("set_Parent", tr)
                    t:call("set_SameJointsConstraint", false)
                    t:call("set_LocalPosition", Vector3f.new(0, 0, 0))
                    -- sem giro proprio: ao pendurar, o jogo guardava o giro do Leon naquela hora (corpo ficava virado)
                    local lr = t:call("get_LocalRotation")
                    lr.x, lr.y, lr.z, lr.w = 0, 0, 0, 1
                    t:call("set_LocalRotation", lr)
                    tr_corpo_novo = t
                    corpo_novo = { tr = t, end_go = go:get_address(), pares = nil, criado = frame, mesh = m }
                else
                    -- cabeca e cabelo seguem o corpo NOVO (que ja tem o tamanho certo)
                    t:call("set_Parent", tr_corpo_novo or tr)
                    t:call("set_SameJointsConstraint", true)
                end
                criadas[#criadas + 1] = { end_go = go:get_address(), mesh = m, n = nome, m = base, mt = mt and (base_mat .. ".mdf2"), criado = frame,
                    fora = r.mat and r.mat[malha], off = r.off and r.off[malha], dlc = r.dlc }
                L("peca " .. nome .. " material=" .. tostring(mt ~= nil) .. " " .. ler_malha(m))
                limpar_materiais(m, base, criadas[#criadas].fora)
                criadas[#criadas].pe = tirar_partes(m, criadas[#criadas].off)
            end)
            if not ok then L("peca " .. base .. " falhou: " .. tostring(e)) end
        end
    end
    -- v117: o acessorio da Ada fica preso nas juntas do corpo novo, como o cabelo. Se um arquivo nao existe, ela aparece sem ele
    local x = AC.atual()
    if x and pers.id == "ada" and tr_corpo_novo then
        local ok, e = pcall(function()
            local cm, cmt = AC.arquivos(x)
            local h, mt = recurso(cm .. ".mesh", "via.render.MeshResource"), recurso(cmt .. ".mdf2", "via.render.MeshMaterialResource")
            if not h or not mt then AC.sem_arquivo = true; return end
            local nome = x.cab == "troca" and "hair_ac" or "ac_ada"
            local go = mk_fld:call(nil, nome, pasta):add_ref()
            if coop_peca_nova then coop_peca_nova(go, "eu") end
            go:call(".ctor")
            local m = go:call("createComponent(System.Type)", sdk.typeof("via.render.Mesh")):add_ref()
            m:call(".ctor()")
            m:call("setMesh", h)
            m:call("set_Material", mt)
            coop_peca_usa(go, cm .. ".mesh"); coop_peca_usa(go, cmt .. ".mdf2")
            local t = go:call("get_Transform")
            t:call("set_Parent", tr_corpo_novo)
            t:call("set_SameJointsConstraint", true)
            criadas[#criadas + 1] = { end_go = go:get_address(), mesh = m, n = nome, m = cm, mt = cmt .. ".mdf2", criado = frame, ac = x.id }
            L("acessorio " .. x.id .. " " .. ler_malha(m))
        end)
        if not ok then AC.sem_arquivo = true; L("acessorio falhou: " .. tostring(e)) end
    end
    montado_para = pers.id
    L("montado " .. pers.id .. " (" .. #criadas .. " pecas)")
end

-- liga as juntas do Leon as do corpo novo pelo nome; guarda a posicao "de fabrica" de cada junta do corpo novo
local leon_quadril_ref = nil
-- v77: juntas do braco e da mao (ombro ate a ponta dos dedos)
local function e_do_braco(n)
    if type(n) ~= "string" or not n:find("^[LR]_") then return false end
    for _, k in ipairs({ "Shoulder", "UpperArm", "Forearm", "Hand", "Wep", "Thumb", "IndexF", "MiddleF", "RingF", "PinkyF", "Palm" }) do
        if n:find(k, 3, true) then return true end
    end
    return false
end
-- opcoes da v77 (ficam em coop/troca_opcoes.json): braco igual ao do Leon e quanto abrir os bracos por personagem
local troca_op = { braco_leon = true, abrir = { krauser = 8 } }
pcall(function()
    local a = json.load_file("coop/troca_opcoes.json")
    if type(a) == "table" then
        if a.braco_leon ~= nil then troca_op.braco_leon = a.braco_leon and true or false end
        if type(a.abrir) == "table" then troca_op.abrir = a.abrir end
        if a.apoio ~= nil then troca_op.apoio = a.apoio and true or false end
    end
end)
local function salvar_troca_op() pcall(json.dump_file, "coop/troca_opcoes.json", troca_op) end
-- quaternion {x,y,z,w}: a * b
local function qm(a, b)
    return { a[4] * b[1] + a[1] * b[4] + a[2] * b[3] - a[3] * b[2],
        a[4] * b[2] - a[1] * b[3] + a[2] * b[4] + a[3] * b[1],
        a[4] * b[3] + a[1] * b[2] - a[2] * b[1] + a[3] * b[4],
        a[4] * b[4] - a[1] * b[1] - a[2] * b[2] - a[3] * b[3] }
end
local function qc(a) return { -a[1], -a[2], -a[3], a[4] } end
-- rotacao de cada junta em relacao ao corpo inteiro (sobe pelos pais), na pose em que esta agora
local function modelo(juntas)
    local loc, pai = {}, {}
    for _, j in ipairs(juntas) do
        local n = j:call("get_Name")
        local q = j:call("get_LocalRotation")
        loc[n] = { q.x, q.y, q.z, q.w }
        local pj = j:call("get_Parent")
        pai[n] = pj and pj:call("get_Name") or nil
    end
    local mod = {}
    local function m(n, d)
        if mod[n] then return mod[n] end
        local pn = pai[n]
        local r = (pn and loc[pn] and d < 80) and qm(m(pn, d + 1), loc[n]) or loc[n]
        mod[n] = r
        return r
    end
    for n in pairs(loc) do m(n, 0) end
    return mod, pai
end

local function achar_quadril_ref(tr_leon)
    if leon_quadril_ref then return end
    pcall(function()
        cada_filho(tr_leon, function(go)
            if go:call("get_Name") == "body" and not leon_quadril_ref then
                local p = caminho_malha(go)
                if p and p:find("/ch/cha0/", 1, true) and not peca_nossa(go, p) then leon_quadril_ref = p end
            end
        end)
    end)
end
local function mapear(tr_leon)
    if not corpo_novo or corpo_novo.pares then return end
    local fj = tr_leon:call("get_Joints"); local dj = corpo_novo.tr:call("get_Joints")
    if not fj or not dj then return end
    local dn = {}
    for _, j in ipairs(dj:get_elements()) do dn[j:call("get_Name")] = j end
    if not next(dn) then return end
    local pares, por_indice, por_nome = {}, {}, {}
    for i, j in ipairs(fj:get_elements()) do
        local n = j:call("get_Name")
        local d = dn[n]
        if d then
            local p = d:call("get_LocalPosition")
            local q = d:call("get_LocalRotation")
            local par = { j, d, n == "Hip", { p.x, p.y, p.z }, { q.x, q.y, q.z, q.w }, n }
            pares[#pares + 1] = par
            por_indice[i] = par
            por_nome[n] = par
        end
    end
    corpo_novo.pares, corpo_novo.por_indice, corpo_novo.por_nome = pares, por_indice, por_nome
    -- pose de fabrica do corpo novo (ainda parado), para comparar com a do Leon
    local okm, e = pcall(function() corpo_novo.mod_novo, corpo_novo.pai_novo = modelo(dj:get_elements()) end)
    if not okm then L("modelo do corpo novo falhou: " .. tostring(e)) end
    -- altura do quadril do Leon parado: a malha do corpo do Leon na pose de fabrica
    achar_quadril_ref(tr_leon)
    L("juntas ligadas: " .. #pares)
end

-- escala do quadril: corpo novo / Leon (os dois na pose de fabrica)
local escala = nil
local function calcular_escala(pasta, tr_leon)
    if escala or not corpo_novo or not corpo_novo.pares then return end
    local hip_novo = nil
    for _, p in ipairs(corpo_novo.pares) do if p[3] then hip_novo = p[4] end end
    if not hip_novo then escala = 1; return end
    -- v94: logo depois de carregar, o corpo do Leon as vezes ainda nao tem malha: a conta falhava e o personagem ficava sem o
    -- ajuste dos bracos e da altura ate trocar de novo. Agora procura de novo por ate uns 10 s
    if not ref_go and not leon_quadril_ref then
        achar_quadril_ref(tr_leon)
        corpo_novo.sem_ref = (corpo_novo.sem_ref or 0) + 1
        if not leon_quadril_ref and corpo_novo.sem_ref < 60 then return end
    end
    if not ref_go and leon_quadril_ref then
        pcall(function()
            local go = mk_fld:call(nil, "coop_troca_ref", pasta):add_ref()
            if coop_peca_nova then coop_peca_nova(go, "eu") end
            go:call(".ctor")
            go:call("set_DrawSelf", false)
            local m = go:call("createComponent(System.Type)", sdk.typeof("via.render.Mesh")):add_ref()
            m:call(".ctor()")
            m:call("setMesh", recurso(leon_quadril_ref, "via.render.MeshResource"))
            coop_peca_usa(go, leon_quadril_ref)
            ref_go = go
        end)
        return
    end
    local y = nil
    local mod_leon = nil
    local okm, e = pcall(function()
        local js = ref_go:call("get_Transform"):call("get_Joints"):get_elements()
        for _, j in ipairs(js) do
            if j:call("get_Name") == "Hip" then y = j:call("get_LocalPosition").y end
        end
        mod_leon = modelo(js)
    end)
    if not okm then L("modelo do Leon falhou: " .. tostring(e)) end
    -- diferenca de giro de fabrica em cada junta: O = Leon^-1 * novo (no espaco do corpo)
    -- no jogo: novo_local = O_pai^-1 * leon_local * O  (assim a mao do personagem novo aponta como a do Leon)
    local mn, pai = corpo_novo.mod_novo, corpo_novo.pai_novo
    local n_bind, maior, maior_n = 0, 0, "-"
    if mod_leon and mn then
        local O = {}
        for n, a in pairs(mn) do if mod_leon[n] then O[n] = qm(qc(mod_leon[n]), a) end end
        for _, p in ipairs(corpo_novo.pares) do
            local o = O[p[6]]
            if o then
                p[7] = o
                p[8] = (pai[p[6]] and O[pai[p[6]]]) or { 0, 0, 0, 1 }
                -- v77: braco e mao copiam o giro do Leon direto (sem a pose de fabrica do personagem), senao a
                -- mao fica virada diferente da do Leon e a arma nao encaixa; e o Krauser fica de bracos colados
                p[9] = e_do_braco(p[6])
                p[10] = pai[p[6]] and e_do_braco(pai[p[6]]) or false
                n_bind = n_bind + 1
                local ang = 2 * math.deg(math.acos(math.min(1, math.abs(o[4]))))
                if ang > maior then maior, maior_n = ang, p[6] end
            end
        end
    end
    L(string.format("juntas com giro convertido: %d (maior diferenca %.0f graus em %s)", n_bind, maior, maior_n))
    if y and y > 0.1 then escala = hip_novo[2] / y else escala = 1 end
    L(string.format("escala do quadril %.3f (novo %.3f / Leon %s)", escala, hip_novo[2], tostring(y)))
end

-- gira o vetor v pelo inverso do quaternion q (passa do mundo para o espaco da junta)
local function girar_inverso(q, vx, vy, vz)
    local qx, qy, qz, qw = -q.x, -q.y, -q.z, q.w
    local tx, ty, tz = 2 * (qy * vz - qz * vy), 2 * (qz * vx - qx * vz), 2 * (qx * vy - qy * vx)
    return vx + qw * tx + (qy * tz - qz * ty), vy + qw * ty + (qz * tx - qx * tz), vz + qw * tz + (qx * ty - qy * tx)
end

-- armas, granadas e acessorios do Leon ficam presos nas juntas DELE (mais altas/largas).
-- Aqui cada um anda a diferenca entre a junta do Leon e a mesma junta do corpo novo.
local itens_base = {}   -- endereco do item -> { x, y, z } posicao local original (que o jogo usa)
local estado_sujo = false
salvar_estado = function() estado_sujo = true end
local function gravar_estado()
    estado_sujo = false
    local esc, it = {}, {}
    for _, n in pairs(escondidas) do esc[#esc + 1] = n end
    for _, b in pairs(itens_base) do
        if b.nome and b.visto then it[b.nome] = { b.x, b.y, b.z, b.r and b.r[1], b.r and b.r[2], b.r and b.r[3], b.r and b.r[4] } end
    end
    pcall(json.dump_file, "coop/troca_estado.json", { esc = esc, itens = it })
end
-- desfaz o que ficou de antes de reiniciar os scripts (pelo nome, so no corpo do Leon de agora)
local function restaurar_pendente(tr)
    local esc = {}
    for _, n in ipairs(pendente.esc or {}) do esc[n] = true end
    local it = pendente.itens or {}
    local n_esc, n_it = 0, 0
    cada_filho(tr, function(go)
        local nome = go:call("get_Name") or ""
        if esc[nome] and not go:call("get_DrawSelf") then
            local p = caminho_malha(go)
            if p and (p:find("/Character/ch/cha0/", 1, true) or e_acessorio(p)) then go:call("set_DrawSelf", true); n_esc = n_esc + 1 end
        end
        local b = it[nome]
        if b then
            local t = go:call("get_Transform")
            local lp = t:call("get_LocalPosition")
            lp.x, lp.y, lp.z = b[1], b[2], b[3]
            t:call("set_LocalPosition", lp)
            if b[7] then
                local lr = t:call("get_LocalRotation")
                lr.x, lr.y, lr.z, lr.w = b[4], b[5], b[6], b[7]
                t:call("set_LocalRotation", lr)
            end
            n_it = n_it + 1
        end
    end)
    L("desfeito o que ficou de antes: " .. n_esc .. " pecas do Leon, " .. n_it .. " itens")
    pendente = nil
    escondidas, itens_base = {}, {}
    salvar_estado()
end
MAO_DO_ENCAIXE = { R_Wep = "R_Hand", L_Wep = "L_Hand" }
-- v77: ajuste fino da arma na mao, por personagem (em cm, nos eixos da mao). A mao de cada um tem outro
-- tamanho que a do Leon, entao a arma pode ficar um pouco fora do cabo. Fica em coop/troca_ajuste.json.
local ajuste_mao = {}
pcall(function() local a = json.load_file("coop/troca_ajuste.json"); if type(a) == "table" then ajuste_mao = a end end)
local function ajuste_de(id)
    local a = ajuste_mao[id] or (POR_ID[id] and POR_ID[id].pc and ajuste_mao[POR_ID[id].pc:lower()])
    if type(a) ~= "table" then return 0, 0, 0 end
    return (tonumber(a[1]) or 0) / 100, (tonumber(a[2]) or 0) / 100, (tonumber(a[3]) or 0) / 100
end
-- v82: quanto a arma da mao direita foi tirada do lugar do jogo no ultimo quadro (nos eixos do R_Wep do Leon)
local andou = { 0, 0, 0 }
-- v83: encaixe certo da arma, lido da tabela do proprio jogo (chainsaw.EquipmentManager). Antes o lugar original era
-- lido da arma na primeira vez que ela aparecia; se ela ja estava deslocada por nos (arma escondida e mostrada de
-- novo, scripts reiniciados, exe novo), o deslocamento entrava duas vezes e a arma ficava ate 9 cm acima da mao.
local function encaixe_do_jogo(go, pj)
    local ok, x, y, z = pcall(function()
        local id = tonumber((go:call("get_Name") or ""):match("^wp(%d%d%d%d)$"))
        local em = id and sdk.get_managed_singleton("chainsaw.EquipmentManager")
        if not em then return nil end
        -- peca instalada na arma (coronha, por exemplo) pode ter encaixe proprio
        local okc, c = pcall(function()
            local arma = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.Gun"))
            return arma and sdk.get_managed_singleton("chainsaw.WeaponCustomManager"):call("getEquipParam", arma)
        end)
        if okc and c and c:get_field("ParentJointName") == pj then
            local v = c:get_field("LocalPosition")
            return v.x, v.y, v.z
        end
        for _, m in ipairs({ "getWeaponEquipParam", "getWeaponStorageParam" }) do -- na mao; guardada no corpo
            local okp, p = pcall(em.call, em, m, id, LEON_KIND)
            if okp and p and p:get_field("ParentJointName") == pj then
                local v = p:get_field("LocalPosition")
                return v.x, v.y, v.z
            end
        end
    end)
    if ok and x then return x, y, z end
end
-- v83: o valor que apareceu na arma e um que NOS pusemos ha pouco (o jogo so devolveu uma copia)? Entao nao e o original
local function foi_nosso(b, lp)
    for _, v in ipairs(b.postos or {}) do
        if math.abs(v[1] - lp.x) + math.abs(v[2] - lp.y) + math.abs(v[3] - lp.z) < 0.0003 then return true end
    end
    return false
end
-- v118 desempenho: a roupa do Leon (presa nas mesmas juntas do corpo) nunca e item. Quem e roupa fica guardado por 30 quadros; arma (wp), nunca
local e_roupa, roupa_em = {}, 0
local function cada_item(tr, fn)
    if frame - roupa_em > 30 or frame < roupa_em then e_roupa, roupa_em = {}, frame end
    local f = tr:call("get_Child")
    while f do
        local prox = f:call("get_Next")
        local a = f:get_address()
        if not e_roupa[a] then
            local go = f:call("get_GameObject")
            if go then
                if e_roupa[a] == nil then
                    e_roupa[a] = f:call("get_SameJointsConstraint") == true and not (go:call("get_Name") or ""):find("^wp") and f or false
                end
                if not e_roupa[a] then fn(go, f) end
            end
        end
        f = prox
    end
end
-- v121: o laser. Em quatro armas (SG-09 R, Punisher, Killer7 e Sentinel Nine) o comeco do laser nao fica preso na arma: em todo quadro o jogo
-- o poe na MAO DO LEON (LaserSightController.updateLaser: junta R_Hand + 6 cm para cima e 7 para a frente). Com a Ashley, a Ada e a Hunnigan
-- a arma desce ate a mao delas e o laser ficava no ar, la em cima. Aqui ele anda o mesmo que a arma andou e volta a apontar para o mesmo
-- ponto. As outras armas tem o laser preso nelas: o comeco ja anda junto. O tiro nao muda.
local LASER = { cfg = {}, sem = {}, erros = 0 }
function LASER.config(c, nome) -- a tabela do jogo para esta arma: junta do Leon e distancia ate ela. false = o laser e preso na arma
    local x = LASER.cfg[nome]
    if x and (x.junta or frame - x.em < 300 and frame >= x.em) then return x.junta and x end
    if LASER.campo == nil then
        LASER.campo = false
        for _, f in ipairs(sdk.find_type_definition("chainsaw.LaserSightController"):get_fields()) do
            if not f:is_static() and f:get_type():get_full_name():find("PlayerLaserSightControllerUserData.WeaponSettings", 1, true) then LASER.campo = f end
        end
        if not LASER.campo then L("laser: a tabela das armas nao foi achada") end
    end
    x = { em = frame }; LASER.cfg[nome] = x
    local s = LASER.campo and LASER.campo:get_data(c)
    if not s then return false end
    local o = s:call("get_OffsetFromPLRoot")
    x.junta, x.x, x.y, x.z = s:call("get_FollowJoint"), o.x, o.y, o.z
    return x.junta and x
end
-- a = endereco da arma; dx, dy, dz = quanto ela andou, no mundo
function LASER.seguir(go, t, a, nome, dx, dy, dz)
    if LASER.erros >= 3 then return end
    local q = LASER.sem[a]
    if q and frame - q < 60 and frame >= q then return end
    local f, g = t:call("get_Child"), nil
    while f do
        g = f:call("get_GameObject")
        if g and g:call("get_Name") == "LaserSight" then break end
        f = f:call("get_Next")
    end
    LASER.tipo = LASER.tipo or sdk.typeof("chainsaw.LaserSightController")
    local c = f and g:call("getComponent(System.Type)", LASER.tipo)
    local x = c and LASER.config(c, nome)
    if not c then
        if q == nil then LASER.n = (LASER.n or 0) + 1; if LASER.n > 200 then LASER.sem, LASER.n = {}, 1 end end
        LASER.sem[a] = frame
        return
    end
    if not g:call("get_DrawSelf") then return end
    local par = x and corpo_novo.por_nome[x.junta]
    local arma = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.Gun"))
    if x and not par or not arma then return end
    local era, fim = f:call("get_Position"), arma:call("get_LaserSightTipPosition")
    local linha, luz = c:call("get_Line"), c:call("get_Light")
    local tl = linha and linha:call("get_Transform")
    local r, px, py, pz
    if x then
        local p = par[1]:call("get_Position")
        r = par[1]:call("get_Rotation")
        local ox, oy, oz = girar_inverso({ x = -r.x, y = -r.y, z = -r.z, w = r.w }, x.x, x.y, x.z)
        px, py, pz = p.x + ox + dx, p.y + oy + dy, p.z + oz + dz
    else -- laser preso na arma: o comeco ja esta certo. So se a linha andou junto com a arma e saiu do ponto mirado, aponta de novo
        local e = tl and tl:call("get_Position")
        if not e or math.abs(e.x - fim.x) + math.abs(e.y - fim.y) + math.abs(e.z - fim.z) < 0.005 then return end
        r, px, py, pz = f:call("get_Rotation"), era.x, era.y, era.z
    end
    local vx, vy, vz = fim.x - px, fim.y - py, fim.z - pz
    local d = math.sqrt(vx * vx + vy * vy + vz * vz)
    if not (d > 0.05 and d < 1000) then return end
    local d0 = math.sqrt((fim.x - era.x) ^ 2 + (fim.y - era.y) ^ 2 + (fim.z - era.z) ^ 2)
    f:call("set_Position", Vector3f.new(px, py, pz))
    -- o giro, pela mesma conta do jogo: para os lados e depois para cima
    local giro, cima = math.atan(vx, vz) / 2, -math.asin(math.max(-1, math.min(1, vy / d))) / 2
    local sg, cg, sc, cc = math.sin(giro), math.cos(giro), math.sin(cima), math.cos(cima)
    r.x, r.y, r.z, r.w = cg * sc, sg * cc, -sg * sc, cg * cc
    f:call("set_Rotation", r)
    -- a linha e o ponto ficam onde o laser bate; a linha vem de la ate a arma
    if tl then
        tl:call("set_Position", Vector3f.new(fim.x, fim.y, fim.z))
        if d0 > 0.05 then
            local s = tl:call("get_LocalScale")
            s.z = s.z * d / d0
            tl:call("set_LocalScale", s)
        end
    end
    local tp = luz and luz:call("get_Transform")
    if tp then tp:call("set_Position", Vector3f.new(fim.x, fim.y, fim.z)) end
end
local function ajustar_itens(tr_leon, na_luneta)
    local agora = { 0, 0, 0 }
    local minhas = enderecos_criadas()
    local vistos = {}
    -- v77: olhando pela luneta (camera colada na mao do Leon) a arma fica EXATAMENTE onde o jogo pos,
    -- senao o tubo da luneta sai do centro e tampa a visao
    -- v81: quem mede e a copiar_pose (as maos usam a mesma resposta, no mesmo quadro)
    cada_item(tr_leon, function(go, t)
        local a = go:get_address()
        if minhas[a] then return end
        if not go:call("get_DrawSelf") then
            -- v83: escondida: continua lembrando o lugar original (esquecer fazia ler o lugar ja deslocado depois)
            local g = itens_base[a]
            if g then vistos[a] = true; g.visto = false end
            return
        end
        if t:call("get_SameJointsConstraint") then return end
        local pj = t:call("get_ParentJoint")
        local par = pj and pj ~= "" and corpo_novo.por_nome[pj]
        if not par then return end
        -- arma na mao: o encaixe (R_Wep) de cada personagem nao serve de guia; a MAO sim
        local ref = (MAO_DO_ENCAIXE[pj] and corpo_novo.por_nome[MAO_DO_ENCAIXE[pj]]) or par
        -- v111: em alguns movimentos o jogo pendura a arma na junta root e leva ela junto da mao. Vale a mao tambem
        if pj == "root" and (go:call("get_Name") or ""):find("^wp") then
            local m = corpo_novo.por_nome.R_Hand
            local a1, a2 = t:call("get_Position"), m and m[1]:call("get_Position")
            if a2 and (a1.x - a2.x) ^ 2 + (a1.y - a2.y) ^ 2 + (a1.z - a2.z) ^ 2 < 0.36 then ref = m end
        end
        vistos[a] = true
        local lp = t:call("get_LocalPosition")
        local lr = t:call("get_LocalRotation")
        local b = itens_base[a]
        -- primeira vez, ou o proprio jogo mexeu no item (valor diferente do que pusemos): guarda de novo
        -- v75: posicao e giro conferidos SEPARADOS. Ao mirar com luneta o jogo mexe so no giro da arma; antes
        -- isso fazia guardar tambem a posicao que nos tinhamos deslocado, e a cada mira a arma (e a visao da
        -- luneta) descia mais um pouco, ate trocar de arma.
        if not b or b.pj ~= pj then
            b = { x = lp.x, y = lp.y, z = lp.z, r = { lr.x, lr.y, lr.z, lr.w }, nome = go:call("get_Name"), pj = pj }
            local x, y, z = encaixe_do_jogo(go, pj)
            if x then b.x, b.y, b.z = x, y, z end
            itens_base[a] = b
            salvar_estado()
        else
            local mudou = false
            if math.abs(lp.x - b.px) + math.abs(lp.y - b.py) + math.abs(lp.z - b.pz) > 0.0005 and not (MAO_DO_ENCAIXE[pj] and foi_nosso(b, lp)) then
                b.x, b.y, b.z = lp.x, lp.y, lp.z; mudou = true
            end
            if math.abs(lr.x - b.prx) + math.abs(lr.y - b.pry) + math.abs(lr.z - b.prz) + math.abs(lr.w - b.prw) > 0.0005 then
                b.r = { lr.x, lr.y, lr.z, lr.w }; mudou = true
            end
            if mudou or not b.visto then salvar_estado() end
        end
        b.visto = true
        -- o item fica na junta NOVA do mesmo jeito que estava na do Leon (a mao/encaixe de cada personagem
        -- aponta um pouco diferente, entao o item gira junto com ela)
        -- a malha da mao nova esta virada igual a do Leon (o giro ja foi convertido), entao o item
        -- mantem o giro e so anda a distancia entre a mao do Leon e a mao nova
        local lw = par[1]:call("get_Rotation")
        local pl, pn = ref[1]:call("get_Position"), ref[2]:call("get_Position")
        local dx, dy, dz = girar_inverso(lw, pn.x - pl.x, pn.y - pl.y, pn.z - pl.z)
        lp.x, lp.y, lp.z = b.x + dx, b.y + dy, b.z + dz
        if na_luneta and MAO_DO_ENCAIXE[pj] then
            lp.x, lp.y, lp.z = b.x, b.y, b.z
        elseif MAO_DO_ENCAIXE[pj] and montado_para then
            local ax, ay, az = ajuste_de(montado_para)
            lp.x, lp.y, lp.z = lp.x + ax, lp.y + ay, lp.z + az
        end
        t:call("set_LocalPosition", lp)
        if pj == "R_Wep" then agora = { lp.x - b.x, lp.y - b.y, lp.z - b.z } end
        lr.x, lr.y, lr.z, lr.w = b.r[1], b.r[2], b.r[3], b.r[4]
        t:call("set_LocalRotation", lr)
        if ref ~= par and b.nome and b.nome:find("^wp") then -- v121: a arma esta na mao
            local mx, my, mz = girar_inverso({ x = -lw.x, y = -lw.y, z = -lw.z, w = lw.w }, lp.x - b.x, lp.y - b.y, lp.z - b.z)
            local ok, e = pcall(LASER.seguir, go, t, a, b.nome, mx, my, mz)
            if not ok then LASER.erros = LASER.erros + 1; L("laser: " .. tostring(e)) end
        end
        b.px, b.py, b.pz = lp.x, lp.y, lp.z
        if MAO_DO_ENCAIXE[pj] then -- os ultimos 3000 quadros
            b.postos = b.postos or {}
            b.vez = (b.vez or 0) % 3000 + 1
            b.postos[b.vez] = { lp.x, lp.y, lp.z }
        end
        b.prx, b.pry, b.prz, b.prw = lr.x, lr.y, lr.z, lr.w
    end)
    for a in pairs(itens_base) do if not vistos[a] then itens_base[a] = nil end end
    andou = agora
end
-- devolve os itens para o lugar original (quando volta para o Leon)
local function soltar_itens(tr_leon)
    if not next(itens_base) then return end
    cada_filho(tr_leon, function(go)
        local b = itens_base[go:get_address()]
        if b then
            local t = go:call("get_Transform")
            local lp = t:call("get_LocalPosition")
            lp.x, lp.y, lp.z = b.x, b.y, b.z
            t:call("set_LocalPosition", lp)
            if b.r then
                local lr = t:call("get_LocalRotation")
                lr.x, lr.y, lr.z, lr.w = b.r[1], b.r[2], b.r[3], b.r[4]
                t:call("set_LocalRotation", lr)
            end
        end
    end)
    itens_base = {}
    andou = { 0, 0, 0 }
    salvar_estado()
end

-- quaternions como 4 numeros: a * b
local function qmul(ax, ay, az, aw, bx, by, bz, bw)
    return aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz
end
-- passa o giro do Leon para o esqueleto novo: novo = O_pai^-1 * leon_agora * O (O = diferenca de fabrica)
-- (assim, se os ossos dos dois personagens apontam para lados diferentes na pose de fabrica, nao entorta)
local Q_ID = { 0, 0, 0, 1 }
-- v112: quanto do movimento de agora foi feito para o proprio personagem (coop_movimentos): esse vai direto, sem conversao de esqueleto
local nativo = 0
local function rot_novo(p, q)
    local o, op = p[7], p[8]
    if not o or nativo >= 1 then return q.x, q.y, q.z, q.w end
    if troca_op.braco_leon then
        if p[9] then o = Q_ID end
        if p[10] then op = Q_ID end
    end
    local ax, ay, az, aw = qmul(-op[1], -op[2], -op[3], op[4], q.x, q.y, q.z, q.w)
    ax, ay, az, aw = qmul(ax, ay, az, aw, o[1], o[2], o[3], o[4])
    if nativo <= 0 then return ax, ay, az, aw end
    -- no meio da passagem de um movimento do Leon para um dele (ou de volta)
    local m, n = 1 - nativo, nativo
    if ax * q.x + ay * q.y + az * q.z + aw * q.w < 0 then n = -n end
    ax, ay, az, aw = ax * m + q.x * n, ay * m + q.y * n, az * m + q.z * n, aw * m + q.w * n
    local t = math.sqrt(ax * ax + ay * ay + az * az + aw * aw)
    return ax / t, ay / t, az / t, aw / t
end
local function escala_agora() local k = escala or 1; return k + (1 - k) * nativo end

-- v77: abre os bracos para os lados (o Krauser e mais largo que o Leon e os bracos entravam no corpo).
-- Gira o braco em volta do eixo da frente do corpo, no sentido que leva o braco caido para fora.
local function rodar_v(q, x, y, z)
    local tx, ty, tz = 2 * (q[2] * z - q[3] * y), 2 * (q[3] * x - q[1] * z), 2 * (q[1] * y - q[2] * x)
    return x + q[4] * tx + (q[2] * tz - q[3] * ty), y + q[4] * ty + (q[3] * tx - q[1] * tz), z + q[4] * tz + (q[1] * ty - q[2] * tx)
end
local function abrir_bracos(graus, tr_leon)
    local pn = corpo_novo.por_nome
    local pr, pl = pn["R_UpperArm"], pn["L_UpperArm"]
    if not pr or not pl then return end
    local a = tr_leon:call("get_Rotation")
    local fx, fy, fz = rodar_v({ a.x, a.y, a.z, a.w }, 0, 0, 1)
    local cx, cy, cz = fz, 0, -fx -- frente x baixo: para onde o "baixo" anda ao girar em volta da frente
    local ppr, ppl = pr[1]:call("get_Position"), pl[1]:call("get_Position")
    for lado, p in ipairs({ pr, pl }) do
        local sx, sy, sz = ppr.x - ppl.x, ppr.y - ppl.y, ppr.z - ppl.z
        if lado == 2 then sx, sy, sz = -sx, -sy, -sz end
        local ang = math.rad(graus)
        if cx * sx + cy * sy + cz * sz < 0 then ang = -ang end
        local s, c = math.sin(ang / 2), math.cos(ang / 2)
        local R = { fx * s, fy * s, fz * s, c }
        local lw = p[1]:call("get_Rotation")
        local W = { lw.x, lw.y, lw.z, lw.w }
        if not (troca_op.braco_leon and p[9]) and p[7] then W = qm(W, p[7]) end
        local D = qm(qm(qc(W), R), W)
        p[11], p.mexida = D, true
        local q = p[2]:call("get_LocalRotation")
        q.x, q.y, q.z, q.w = qmul(q.x, q.y, q.z, q.w, D[1], D[2], D[3], D[4])
        p[2]:call("set_LocalRotation", q)
    end
end

-- v78: contas de vetor e giro para dobrar os bracos (IK de 2 ossos). O braco de cada personagem tem outro tamanho
-- que o do Leon, entao copiando so o giro a mao fica fora da arma.
local function q_de(v) return { v.x, v.y, v.z, v.w } end
local function vsub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function vadd(a, b) return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
local function vlen(a) return math.sqrt(a[1] * a[1] + a[2] * a[2] + a[3] * a[3]) end
local function vnorm(a) local l = vlen(a); if l < 1e-6 then return { 0, 0, 0 }, 0 end return { a[1] / l, a[2] / l, a[3] / l }, l end
local function vdot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function vcross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function rv(q, v) local x, y, z = rodar_v(q, v[1], v[2], v[3]); return { x, y, z } end
local function eixo_ang(e, ang) local s = math.sin(ang / 2); return { e[1] * s, e[2] * s, e[3] * s, math.cos(ang / 2) } end
local function cl1(x) if x > 1 then return 1 elseif x < -1 then return -1 end return x end
-- v81: as duas maos. Antes (v78) so a mao de apoio era levada para a arma, contando que a mao direita do
-- personagem estava com ela. Mirando de perto (mira de ferro ou luneta, camera colada na arma) a arma fica no lugar
-- exato do jogo, que e a mao do LEON; as maos do Krauser ficavam uns 8 cm para o lado (bracos abertos 8 graus e corpo
-- maior) e a mao de apoio passava por baixo da arma e aparecia aberta do outro lado. Agora:
--  * mirando de perto: as DUAS maos vao para onde estao as maos do Leon, na arma;
--  * no resto: a mao direita fica virada igual a do Leon (abrir os bracos entortava o pulso em relacao a arma) e a
--    de apoio vai para a arma, contando o ajuste fino X/Y/Z do menu.
local JUNTAS_BRACO = { R = { "R_Shoulder", "R_UpperArm", "R_Forearm", "R_Hand" }, L = { "L_Shoulder", "L_UpperArm", "L_Forearm", "L_Hand" } }
local function limpar_apoio()
    local pn = corpo_novo and corpo_novo.por_nome
    if not pn then return end
    for _, l in pairs(JUNTAS_BRACO) do for _, n in ipairs(l) do if pn[n] then pn[n][12] = nil end end end
end
-- v118: os metodos da junta ficam guardados, como na copia da pose. Se um deles falhar uma vez, volta para o jeito pelo nome
local JJ = nil
pcall(function()
    local tj = sdk.find_type_definition("via.Joint")
    local l = { p = tj:get_method("get_Position"), g = tj:get_method("get_Rotation"), l = tj:get_method("get_LocalRotation"), s = tj:get_method("set_LocalRotation") }
    if l.p and l.g and l.l and l.s then JJ = l end
end)
local function pelo_metodo(m, j, q) if q then return m:call(j, q) end return m:call(j) end
local function le(j, qual, nome)
    if JJ then
        local ok, v = pcall(pelo_metodo, JJ[qual], j)
        if ok and v then return v end
        JJ = nil
    end
    return j:call(nome)
end
local function jpos(j) local v = le(j, "p", "get_Position"); return { v.x, v.y, v.z } end
local function jgiro(j) return q_de(le(j, "g", "get_Rotation")) end
local function por_giro(p, q4)
    local q = p.qv or le(p[2], "l", "get_LocalRotation")
    p.qv = q -- so um lugar para por os quatro numeros
    q.x, q.y, q.z, q.w = q4[1], q4[2], q4[3], q4[4]
    if not (JJ and pcall(pelo_metodo, JJ.s, p[2], q)) then p[2]:call("set_LocalRotation", q) end
    p[12] = q4 -- vai tambem para o parceiro (jr_novo)
    p.mexida = true
end
-- gira a junta no mundo por R (em volta dela mesma)
local function girar_mundo(p, R)
    local W = jgiro(p[2])
    por_giro(p, qm(q_de(le(p[2], "l", "get_LocalRotation")), qm(qm(qc(W), R), W)))
end
-- giro que a mao do personagem tem que ter para ficar igual a do Leon
local function giro_da_mao(p)
    local W = jgiro(p[1])
    if not troca_op.braco_leon and p[7] then W = qm(W, p[7]) end
    return W
end
local function virar_mao(p, pai, W) por_giro(p, qm(qc(jgiro(pai[2])), W)) end
-- leva a mao ate T (mundo) dobrando ombro/cotovelo; W = giro final da mao no mundo
local function levar_mao(lado, T, W)
    local pn, l = corpo_novo.por_nome, JUNTAS_BRACO[lado]
    local ps, pu, pf, ph = pn[l[1]], pn[l[2]], pn[l[3]], pn[l[4]]
    local A, B, C = jpos(pu[2]), jpos(pf[2]), jpos(ph[2])
    local lab, lcb = vlen(vsub(B, A)), vlen(vsub(C, B))
    if lab < 0.01 or lcb < 0.01 then return end
    -- braco curto demais para chegar (Ada, Ashley): o ombro vai um pouco para frente, ate 20 graus
    local falta = vlen(vsub(T, A)) - (lab + lcb - 0.005)
    if falta > 0 then
        local Sx = jpos(ps[2])
        local u, lu = vnorm(vsub(A, Sx))
        local v = vnorm(vsub(T, Sx))
        local ex, lx = vnorm(vcross(u, v))
        if lx > 1e-5 and lu > 0.02 then
            girar_mundo(ps, eixo_ang(ex, math.min(math.acos(cl1(vdot(u, v))), math.rad(20), falta / lu)))
            A, B, C = jpos(pu[2]), jpos(pf[2]), jpos(ph[2])
        end
    end
    local lat = math.max(0.02, math.min(vlen(vsub(T, A)), lab + lcb - 0.002))
    local nca, nba = vnorm(vsub(C, A)), vnorm(vsub(B, A))
    local e0, l0 = vnorm(vcross(vsub(C, A), vsub(B, A)))
    if l0 >= 1e-5 then -- (braco esticado reto nao tem plano para dobrar: so aponta)
        local nab, ncb = vnorm(vsub(A, B)), vnorm(vsub(C, B))
        local a0, b0 = math.acos(cl1(vdot(nca, nba))), math.acos(cl1(vdot(nab, ncb)))
        local a1 = math.acos(cl1((lcb * lcb - lab * lab - lat * lat) / (-2 * lab * lat)))
        local b1 = math.acos(cl1((lat * lat - lab * lab - lcb * lcb) / (-2 * lab * lcb)))
        girar_mundo(pf, eixo_ang(e0, b1 - b0)) -- o cotovelo primeiro: o eixo e0 e do braco como esta agora
        girar_mundo(pu, eixo_ang(e0, a1 - a0))
    end
    -- aponta o braco dobrado para o alvo
    A, C = jpos(pu[2]), jpos(ph[2])
    local n1, n2 = vnorm(vsub(C, A)), vnorm(vsub(T, A))
    local e1, l1 = vnorm(vcross(n1, n2))
    if l1 > 1e-6 then girar_mundo(pu, eixo_ang(e1, math.acos(cl1(vdot(n1, n2))))) end
    virar_mao(ph, pf, W)
end
local perto = false   -- camera colada na arma (mira de ferro ou luneta)
-- v112: metralhadora fixa do mapa: o jogo prende as maos do Leon nos punhos dela e esconde pedacos dele para a camera ver. O personagem
-- trocado nao sabia disso: as maos iam procurar uma arma que nao existe e a cabeca tampava a mira. Agora as duas maos vao para os
-- punhos, a arma guardada fica onde o jogo pos, e a cabeca some so enquanto a camera estiver colada nela.
local metralha_em = -10
pcall(function()
    sdk.hook(sdk.find_type_definition("chainsaw.GmInstalledMachineGun"):get_method("updatePlayerTurretPose"), function() metralha_em = os.clock() end, function(r) return r end)
end)
local function na_metralha() return os.clock() - metralha_em < 0.3 end
function coop_na_metralhadora() return na_metralha() end
local function camera_perto()
    local ok = pcall(function()
        local mao = corpo_novo.por_nome["R_Hand"]
        local cp = sdk.get_primary_camera():call("get_GameObject"):call("get_Transform"):call("get_Position")
        local hp = mao[1]:call("get_Position")
        local dx, dy, dz = cp.x - hp.x, cp.y - hp.y, cp.z - hp.z
        local lim = perto and 0.52 or 0.45 -- folga para nao ficar trocando no limite
        perto = dx * dx + dy * dy + dz * dz < lim * lim
    end)
    if not ok then perto = false end
    return perto
end
-- v82: quanto a mao esquerda do Leon esta PRESA na arma agora (0 a 1). Mirando, o proprio jogo leva a mao esquerda
-- dele ate a arma (chainsaw.PlayerBodyWeaponArmFitDriver). Como a arma ja estava deslocada para a mao do personagem
-- novo, a mao do Leon vinha junto, e somar o deslocamento de novo deixava a mao de apoio uns 7 cm fora da arma.
local TIPO_CORPO = nil
local function preso_na_arma(corpo)
    local ok, w = pcall(function()
        TIPO_CORPO = TIPO_CORPO or sdk.typeof("chainsaw.PlayerBodyUpdater")
        local dr = corpo:call("getComponent(System.Type)", TIPO_CORPO):call("get_WeaponArmFitDriver")
        local tipo, taxa = dr:get_field("correctionType"), dr:call("get_correctionRate")
        local v = 0
        if tipo == 0 or tipo == 1 then v = taxa       -- indo para a arma (0) ou encostando no cenario (1)
        elseif tipo == 2 then v = 1 - taxa end         -- voltando para a animacao
        return math.max(0, math.min(1, v * dr:call("get_armFit"):call("get_CurrentBlendRate")))
    end)
    return ok and w or 0
end
-- v90: personagem bem mais baixo (Salazar). Mirando de perto (mira de ferro ou luneta) a arma fica na altura do Leon e os
-- bracos dele nao chegam la. So na sua tela, e so enquanto mira de perto: o corpo sobe o minimo para as duas maos
-- alcancarem a arma, e a cabeca e o cabelo somem para nao tampar a camera. O parceiro continua vendo ele no chao.
local function subir_ate_a_arma(corpo)
    local pn, d, lados = corpo_novo.por_nome, { 0, 0, 0 }, {}
    for _, l in pairs(JUNTAS_BRACO) do
        local A, B, C = jpos(pn[l[2]][2]), jpos(pn[l[3]][2]), jpos(pn[l[4]][2])
        lados[#lados + 1] = { A = A, T = jpos(pn[l[4]][1]), r = vlen(vsub(B, A)) + vlen(vsub(C, B)) - 0.006 }
    end
    for _ = 1, 40 do
        local mexeu = false
        for _, x in ipairs(lados) do
            local v = vsub(x.T, vadd(x.A, d))
            local n = vlen(v)
            if n > x.r + 0.0005 then
                local f = 1 - x.r / n
                d = { d[1] + v[1] * f, d[2] + v[2] * f, d[3] + v[3] * f }
                mexeu = true
            end
        end
        if not mexeu then break end
    end
    if vlen(d) < 0.001 or vlen(d) > 0.8 then return end
    local x, y, z = girar_inverso(corpo:call("get_Transform"):call("get_Rotation"), d[1], d[2], d[3])
    local lp = corpo_novo.tr:call("get_LocalPosition") -- a copiar_pose zera de novo no comeco de cada quadro
    lp.x, lp.y, lp.z = x, y, z
    corpo_novo.tr:call("set_LocalPosition", lp)
end
local function esconder_cabeca(sim)
    for _, c in ipairs(criadas) do
        if (c.n == "head" or c.n == "hair" or c.ac) and (c.oculta or false) ~= sim then
            if pcall(function() c.mesh:call("get_GameObject"):call("set_DrawSelf", not sim) end) then c.oculta = sim end
        end
    end
end
local function maos_na_arma(abriu, corpo)
    local pn = corpo_novo.por_nome
    limpar_apoio()
    local baixinho = montado_para and POR_ID[montado_para].baixinho
    local gm = na_metralha()
    if gm or corpo_novo.sem_cabeca then
        local tampa = false
        if gm then pcall(function()
            local cp = sdk.get_primary_camera():call("get_GameObject"):call("get_Transform"):call("get_Position")
            local h = pn["Head"] and pn["Head"][2]:call("get_Position")
            tampa = h ~= nil and (cp.x - h.x) ^ 2 + (cp.y - h.y) ^ 2 + (cp.z - h.z) ^ 2 < (corpo_novo.sem_cabeca and 0.36 or 0.25)
        end) end
        if tampa ~= (corpo_novo.sem_cabeca or false) then corpo_novo.sem_cabeca = tampa; esconder_cabeca(tampa) end
    elseif baixinho then esconder_cabeca(perto and not (coop_caido and coop_caido()) and troca_v.ok) end
    if coop_caido and coop_caido() then return end
    for _, l in pairs(JUNTAS_BRACO) do for _, n in ipairs(l) do if not pn[n] then return end end end
    local rh, lh = pn["R_Hand"], pn["L_Hand"]
    if gm then
        levar_mao("R", jpos(rh[1]), giro_da_mao(rh))
        levar_mao("L", jpos(lh[1]), giro_da_mao(lh))
        return
    end
    if perto then
        if baixinho then subir_ate_a_arma(corpo) end
        levar_mao("R", jpos(rh[1]), giro_da_mao(rh))
    elseif abriu then
        virar_mao(rh, pn["R_Forearm"], giro_da_mao(rh))
    end
    if troca_op.apoio == false then return end
    -- a de apoio, so quando o Leon esta com as duas maos juntas (segurando a arma com as duas)
    local ll, lr = jpos(lh[1]), jpos(rh[1])
    local dist = vlen(vsub(ll, lr))
    local preso = preso_na_arma(corpo)
    corpo_novo.preso_v = preso -- v118: a segunda copia do quadro compara com este
    local peso = math.max(preso, math.min(1, (0.7 - dist) / 0.2))
    if peso <= 0 then return end
    local T = vadd(ll, vsub(jpos(rh[2]), lr)) -- a arma andou o mesmo que a mao direita
    if not perto and coop_troca_mover_itens ~= false and pn["R_Wep"] and montado_para then
        local ax, ay, az = ajuste_de(montado_para)
        if ax ~= 0 or ay ~= 0 or az ~= 0 then T = vadd(T, rv(jgiro(pn["R_Wep"][1]), { ax, ay, az })) end
    end
    -- v82: o jogo ja levou a mao do Leon junto com a arma deslocada: desconta
    if preso > 0 and pn["R_Wep"] then T = vsub(T, rv(jgiro(pn["R_Wep"][1]), { andou[1] * preso, andou[2] * preso, andou[3] * preso })) end
    local C = jpos(lh[2])
    T = { C[1] + (T[1] - C[1]) * peso, C[2] + (T[2] - C[2]) * peso, C[3] + (T[3] - C[3]) * peso }
    levar_mao("L", T, giro_da_mao(lh))
end

-- v112: metodos da junta guardados. Pelo nome, o REFramework procura o metodo em cada chamada, e aqui sao centenas por quadro
local J_giro, J_por_giro = nil, nil
pcall(function()
    local tj = sdk.find_type_definition("via.Joint")
    local a, b = tj:get_method("get_LocalRotation"), tj:get_method("set_LocalRotation")
    if a and b then J_giro, J_por_giro = a, b end
end)
-- v118 desempenho: a pose entra no corpo novo duas vezes por quadro (antes do LateUpdate e antes do desenho). Na segunda quase todas as juntas
-- do Leon estao iguais as da primeira. Continua lendo todas as do Leon nas duas vezes, mas na segunda so escreve as que mudaram. Antes
-- disso confere que a primeira escrita continua la (3 voltas por todas as juntas), e segue conferindo 3 por quadro. Uma diferenca: escreve tudo.
local U = { certas = 0, vez = 0, sim = false, saiu = 0, desde = -100, pares = nil, primeira = false }
coop_pose_info = coop_pose_info or {}; coop_pose_info.eu = U -- so para o medidor ler
local function ficou_la(pares, k) -- a primeira escrita deste quadro ainda esta no corpo novo?
    local n = #pares
    if U.pares ~= pares then U.pares, U.certas, U.sim = pares, 0, false end
    if U.saiu >= 3 or os.clock() - U.desde < 10 then return false end
    for _ = 1, math.min(n, U.sim and 3 or 8) do
        U.vez = U.vez % n + 1
        local p = pares[U.vez]
        if not p.x then return false end
        if not p.mexida then
            local q = J_giro:call(p[2])
            local d = q.x * p.x + q.y * p.y + q.z * p.z + q.w * p.w
            if d * d < 0.999999 * (q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w) * (p.x * p.x + p.y * p.y + p.z * p.z + p.w * p.w) then
                if U.sim then U.saiu = U.saiu + 1; L("a pose nao ficou ate o desenho: volta a escrever as duas vezes (" .. U.saiu .. ")") end
                U.certas, U.sim, U.desde = 0, false, os.clock()
                return false
            end
        end
        if p[3] and p.hx then -- o quadril tambem anda: o lugar dele tem de estar la
            local v = p[2]:call("get_LocalPosition")
            if math.abs(v.x - p.hx * k) + math.abs(v.y - p.hy * k) + math.abs(v.z - p.hz * k) > 0.0005 then
                if U.sim then U.saiu = U.saiu + 1 end
                U.certas, U.sim, U.desde = 0, false, os.clock()
                return false
            end
        end
        U.certas = U.certas + 1
    end
    if not U.sim and U.certas >= n * 3 then U.sim = true; L("pose do corpo novo: a segunda copia so escreve o que mudou") end
    return U.sim
end
-- a segunda copia: devolve false se algo mudou (entao as maos sao refeitas), true se esta tudo como a primeira deixou
local function so_o_que_mudou(pares, k)
    local mudaram, n, tudo = U.mudaram or {}, 0, true
    U.mudaram = mudaram
    for _, p in ipairs(pares) do
        local q = J_giro:call(p[1])
        if q.x ~= p.lx or q.y ~= p.ly or q.z ~= p.lz or q.w ~= p.lw then n = n + 1; mudaram[n] = p; p.novo = q; tudo = false end
        if p[3] then
            local v = p[1]:call("get_LocalPosition")
            if v.x ~= p.hx or v.y ~= p.hy or v.z ~= p.hz then
                tudo = false
                v.x, v.y, v.z = v.x * k, v.y * k, v.z * k
                p[2]:call("set_LocalPosition", v)
            end
        end
    end
    if tudo then return true end
    for _, p in ipairs(pares) do
        local q = p.novo
        if q or p.mexida then -- a que foi levada pelas maos volta para a pose, como antes, e as maos sao refeitas em cima
            q = q or J_giro:call(p[1])
            p.novo = nil
            q.x, q.y, q.z, q.w = rot_novo(p, q)
            J_por_giro:call(p[2], q)
            p.mexida = nil
        end
    end
    for i = 1, n do mudaram[i] = nil end
    return false
end
local function girar_juntas(pares, k, rapido)
    for _, p in ipairs(pares) do
        local q
        if rapido then q = J_giro:call(p[1]) else q = p[1]:call("get_LocalRotation") end
        p.lx, p.ly, p.lz, p.lw = q.x, q.y, q.z, q.w
        local x, y, z, w = rot_novo(p, q)
        q.x, q.y, q.z, q.w = x, y, z, w
        p.x, p.y, p.z, p.w, p.mexida = x, y, z, w, nil
        if rapido then J_por_giro:call(p[2], q) else p[2]:call("set_LocalRotation", q) end
        if p[3] then
            local v = p[1]:call("get_LocalPosition")
            p.hx, p.hy, p.hz = v.x, v.y, v.z
            v.x, v.y, v.z = v.x * k, v.y * k, v.z * k
            p[2]:call("set_LocalPosition", v)
        end
    end
end
-- todo quadro, depois da animacao: o corpo novo copia so a ROTACAO das juntas do Leon
local function copiar_pose(com_itens)
    if not corpo_novo or not corpo_novo.pares then return end
    pcall(function()
        -- confere que o Leon ainda e o mesmo (nunca mexe em objeto que pode ter sido apagado)
        local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
        local corpo = cm:call("getPlayerContextRef"):call("get_BodyGameObject")
        if not corpo or corpo:get_address() ~= corpo_end then return end
        -- v98: o corpo novo ja foi embora (a area ou a cena trocou): nao mexe nele. So vale depois de ter visto ele vivo
        local vivo = corpo_novo.tr:read_qword(0x10) ~= 0
        if corpo_novo.viu_vivo and not vivo then return end
        corpo_novo.viu_vivo = vivo
        nativo = coop_mov_nativo and coop_mov_nativo() or 0
        local k = escala_agora()
        -- o corpo novo fica sempre alinhado com o corpo do Leon (sem giro nem deslocamento proprio)
        local tn = corpo_novo.tr
        local lr = tn:call("get_LocalRotation")
        if math.abs(lr.w) < 0.99999 then
            lr.x, lr.y, lr.z, lr.w = 0, 0, 0, 1
            tn:call("set_LocalRotation", lr)
        end
        local lp0 = tn:call("get_LocalPosition")
        if math.abs(lp0.x) + math.abs(lp0.y) + math.abs(lp0.z) > 0.0001 then
            lp0.x, lp0.y, lp0.z = 0, 0, 0
            tn:call("set_LocalPosition", lp0)
        end
        -- v118: segunda copia do quadro, com o mesmo jeito da primeira (mesmo tamanho, sem pescoco, sem metralhadora)?
        local leve, igual = false, false
        local era = U.primeira
        U.primeira = false
        if com_itens and era and J_giro and era.k == k and era.nativo == nativo and era.para == montado_para and not coop_pescoco and not na_metralha() then
            local okf, la = pcall(ficou_la, corpo_novo.pares, k)
            if not okf then U.saiu = 3 end
            if okf and la then
                local okm, r = pcall(so_o_que_mudou, corpo_novo.pares, k)
                if okm then leve, igual = true, r else U.saiu = 3 end
            end
        end
        if not leve and not (J_giro and pcall(girar_juntas, corpo_novo.pares, k, true)) then
            J_giro = nil -- falhou uma vez: fica no jeito antigo
            girar_juntas(corpo_novo.pares, k, false)
        end
        local ab = montado_para and tonumber(troca_op.abrir[montado_para]) or 0
        local abriu = math.abs(ab) > 0.05
        camera_perto()
        if igual and perto == era.perto and not (perto and montado_para and POR_ID[montado_para].baixinho)
            and (not corpo_novo.preso_v or math.abs(preso_na_arma(corpo) - corpo_novo.preso_v) < 0.0005) then
            -- nada mudou desde a primeira copia: os bracos e as maos ja estao no lugar certo. So faltam as armas
            if coop_troca_mover_itens ~= false then ajustar_itens(corpo:call("get_Transform"), perto) end
            return
        end
        if igual then for _, p in ipairs(corpo_novo.pares) do if p.mexida then -- a camera ou a arma mudou: as maos partem da pose
            local q = J_giro:call(p[1])
            q.x, q.y, q.z, q.w = rot_novo(p, q)
            J_por_giro:call(p[2], q)
            p.mexida = nil
        end end end
        if not com_itens and U.saiu < 3 and not coop_pescoco then U.primeira = { k = k, nativo = nativo, para = montado_para, perto = perto } end
        corpo_novo.preso_v = nil
        if abriu then
            pcall(abrir_bracos, ab, corpo:call("get_Transform"))
        else
            local pn = corpo_novo.por_nome
            if pn["R_UpperArm"] then pn["R_UpperArm"][11] = nil end
            if pn["L_UpperArm"] then pn["L_UpperArm"][11] = nil end
        end
        local okm, em = true, nil
        if coop_pescoco and montado_para == "hunk" and coop_pescoco.w > 0.3 then limpar_apoio() -- as maos estao no inimigo (coop_pescoco.lua)
        else okm, em = pcall(maos_na_arma, abriu, corpo) end
        if not okm then
            limpar_apoio()
            if not erro_maos then erro_maos = true; L("maos na arma falhou: " .. tostring(em)) end
        end
        -- armas so no fim do quadro, quando as juntas do corpo novo ja estao no lugar (senao ficam atrasadas)
        if com_itens and coop_troca_mover_itens ~= false then ajustar_itens(corpo:call("get_Transform"), perto or na_metralha()) end
    end)
end
re.on_pre_application_entry("LateUpdateBehavior", function() copiar_pose(false) end)
re.on_pre_application_entry("PrepareRendering", function() copiar_pose(true) end)

-- para o parceiro: troca as posicoes das juntas do pacote pelas do corpo novo (mesma ordem das juntas do Leon)
-- v121: menos o encaixe da arma (R_Wep e L_Wep). O da Ashley, da Ada e da Hunnigan fica 8,5 cm fora do lugar do do Leon (o dos homens e igual),
-- e a arma que vai no pacote tem o lugar dela em relacao ao encaixe do LEON: no boneco ela aparecia 8,5 cm fora da mao. Vai o dele, tambem com o
-- movimento que o jogo der a ele. Na sua tela ja era assim (MAO_DO_ENCAIXE: a arma segue a mao).
local function r3(v) return math.floor(v * 1000 + 0.5) / 1000 end
local function jp_novo()
    local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
    local tr = cm:call("getPlayerContextRef"):call("get_BodyGameObject"):call("get_Transform")
    local jp = {}
    local k = escala_agora()
    local lidas = coop_minhas_juntas and coop_minhas_juntas.jp -- lidas agora mesmo pelo posicao.lua, para este pacote
    if lidas then
        for i = 1, #lidas // 3 do
            local par, b = corpo_novo and corpo_novo.por_indice and corpo_novo.por_indice[i], i * 3 - 3
            local x, y, z = lidas[b + 1], lidas[b + 2], lidas[b + 3]
            if par and MAO_DO_ENCAIXE[par[6]] then -- v121: fica o do Leon
            elseif par and not par[3] then x, y, z = par[4][1], par[4][2], par[4][3] elseif par then x, y, z = x * k, y * k, z * k end
            jp[b + 1], jp[b + 2], jp[b + 3] = r3(x), r3(y), r3(z)
        end
        return jp
    end
    for i, j in ipairs(tr:call("get_Joints"):get_elements()) do
        local par = corpo_novo and corpo_novo.por_indice and corpo_novo.por_indice[i]
        local x, y, z
        if par and not par[3] and not MAO_DO_ENCAIXE[par[6]] then
            x, y, z = par[4][1], par[4][2], par[4][3]
        else
            local v = j:call("get_LocalPosition")
            x, y, z = v.x, v.y, v.z
            if par and par[3] then x, y, z = x * k, y * k, z * k end
        end
        jp[#jp + 1] = r3(x); jp[#jp + 1] = r3(y); jp[#jp + 1] = r3(z)
    end
    return jp
end

local indices = {}
local function lidas_i(n) -- 1, 2, ..., n
    if #indices ~= n then indices = {}; for i = 1, n do indices[i] = i end end
    return indices
end
local function jr_novo()
    local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
    local tr = cm:call("getPlayerContextRef"):call("get_BodyGameObject"):call("get_Transform")
    local jr = {}
    local lidas, qt4 = coop_minhas_juntas and coop_minhas_juntas.jr, {}
    for i, j in ipairs(lidas and lidas_i(#lidas // 4) or tr:call("get_Joints"):get_elements()) do
        local par = corpo_novo and corpo_novo.por_indice and corpo_novo.por_indice[i]
        local q = qt4
        if lidas then q.x, q.y, q.z, q.w = lidas[i * 4 - 3], lidas[i * 4 - 2], lidas[i * 4 - 1], lidas[i * 4]
        else q = j:call("get_LocalRotation") end
        local x, y, z, w = q.x, q.y, q.z, q.w
        if par then
            x, y, z, w = rot_novo(par, q)
            local D = par[11]
            if D then x, y, z, w = qmul(x, y, z, w, D[1], D[2], D[3], D[4]) end
            local F = par[12] -- v78/v81: bracos dobrados para as maos irem para a arma
            if F then x, y, z, w = F[1], F[2], F[3], F[4] end
        end
        jr[#jr + 1] = r3(x); jr[#jr + 1] = r3(y); jr[#jr + 1] = r3(z); jr[#jr + 1] = r3(w)
    end
    return jr
end

-- a lista de pecas que vai para o parceiro: cabeca e cabelo novos ficam dentro do corpo novo,
-- entao entram aqui a mais (o posicao.lua so olha os filhos diretos do Leon)
local pv_original, meu_pv = nil, nil
meu_pv = function(tr)
    local l = pv_original(tr)
    if montado_para and not troca_v.ok then
        -- v84: enquanto o personagem novo carrega, o parceiro continua vendo o Leon (e nao uma peca que ainda nao existe)
        for i = #l, 1, -1 do if l[i].m and (e_de_troca(l[i].m) or (l[i].n == "body" and l[i].s == false and l[i].m:find(PASTA_LEON, 1, true))) then table.remove(l, i) end end
    elseif montado_para then
        -- o parceiro monta as armas nas juntas do boneco (que ja tem o tamanho certo): manda a posicao original
        local base_por_nome = {}
        for _, b in pairs(itens_base) do if b.nome and b.visto then base_por_nome[b.nome] = b end end
        for _, p in ipairs(l) do
            local b = not p.pai and not p.s and base_por_nome[p.n]
            if b and p.lp then
                p.lp = { b.x, b.y, b.z }
                if MAO_DO_ENCAIXE[b.pj] then -- v121: o ajuste fino X/Y/Z do F10 vale no boneco tambem (a mao de apoio ja ia com ele)
                    local ax, ay, az = ajuste_de(montado_para)
                    p.lp[1], p.lp[2], p.lp[3] = b.x + ax, b.y + ay, b.z + az
                end
            end
        end
        for _, c in ipairs(criadas) do
            if c.n ~= "body" then
                l[#l + 1] = { n = c.n, m = c.m .. ".mesh", mt = c.mt, pe = c.pe, s = true, pj = "", lp = { 0, 0, 0 }, lr = { 0, 0, 0, 1 } }
            end
        end
    end
    return l
end

-- 1 s depois de montar, confere se a malha do corpo entrou de verdade; se nao, volta para o Leon.
-- So conta como falha o sinal de arquivo que nao existe (sem juntas e sem nivel de detalhe).
-- teste (so escreve no log): 2 s depois de montar, compara o giro de cada junta do Leon com a do corpo novo
local function ang_q(a, b)
    local d = math.abs(a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4])
    return 2 * math.deg(math.acos(math.min(1, d)))
end
local function qt(q) return { q.x, q.y, q.z, q.w } end
function diagnostico(tr_leon)
    if not corpo_novo or not corpo_novo.pares or not escala or corpo_novo.diag_feito then return end
    corpo_novo.diag_t = (corpo_novo.diag_t or 0) + 1
    if corpo_novo.diag_t < 12 then return end
    corpo_novo.diag_feito = true
    pcall(function()
        -- 1) jeito que o jogo junta os giros: mundo = pai * local (e1) ou local * pai (e2)?
        local e1, e2, n = 0, 0, 0
        local js = tr_leon:call("get_Joints"):get_elements()
        for _, j in ipairs(js) do
            local pj = j:call("get_Parent")
            if pj then
                local w, wp, l = qt(j:call("get_Rotation")), qt(pj:call("get_Rotation")), qt(j:call("get_LocalRotation"))
                e1 = e1 + ang_q(w, qm(wp, l)); e2 = e2 + ang_q(w, qm(l, wp)); n = n + 1
            end
        end
        L(string.format("diag ordem: %d juntas com pai, erro medio pai*local=%.1f local*pai=%.1f", n, n > 0 and e1 / n or -1, n > 0 and e2 / n or -1))
        -- 2) corpo novo segue o Leon? erro = giro mundo novo vs giro mundo Leon * O
        local lista = {}
        for _, p in ipairs(corpo_novo.pares) do
            local lw, nw = qt(p[1]:call("get_Rotation")), qt(p[2]:call("get_Rotation"))
            local o = p[7] or { 0, 0, 0, 1 }
            local lpos, npos = p[1]:call("get_Position"), p[2]:call("get_Position")
            local dist = math.sqrt((lpos.x - npos.x) ^ 2 + (lpos.y - npos.y) ^ 2 + (lpos.z - npos.z) ^ 2)
            lista[#lista + 1] = { p[6], ang_q(nw, qm(lw, o)), ang_q(nw, lw), dist, ang_q(o, { 0, 0, 0, 1 }) }
        end
        table.sort(lista, function(a, b) return a[2] > b[2] end)
        local t = {}
        for i = 1, math.min(10, #lista) do
            local x = lista[i]
            t[#t + 1] = string.format("%s err=%.0f semO=%.0f dist=%.3f O=%.0f", x[1], x[2], x[3], x[4], x[5])
        end
        L("diag juntas (" .. tostring(montado_para) .. "): " .. table.concat(t, " | "))
        -- 3) o que esta pendurado no Leon (para achar oculos e acessorios)
        local it = {}
        local minhas = enderecos_criadas()
        cada_filho(tr_leon, function(go)
            if minhas[go:get_address()] then return end
            local tt = go:call("get_Transform")
            local pm = caminho_malha(go) or "-"
            it[#it + 1] = string.format("%s[%s]{%s}%s%s", tostring(go:call("get_Name")), tostring(tt:call("get_ParentJoint")),
                pm:match("([^/]+)$") or pm, go:call("get_DrawSelf") and "" or "(oculto)", tt:call("get_SameJointsConstraint") and "(sj)" or "")
        end)
        L("diag itens: " .. table.concat(it, " | "))
    end)
end

-- v84: por que o personagem ficava invisivel na troca: na primeira vez o jogo ainda esta lendo o arquivo da malha. A peca
-- montada nessa hora fica presa: o nivel de detalhe aparece (LodCount 4), mas as juntas e a malha nunca (HasJoint e
-- MeshReady falsos). A v75 aceitava so o nivel de detalhe, escondia o Leon e nao sobrava ninguem na tela. Montar de novo
-- com o arquivo ja lido funciona na hora (era o que o Reset scripts fazia). Agora isso e automatico: monta de novo ate
-- TODAS as pecas ficarem prontas, e o Leon so some depois disso.
troca_v = { ok = false, tent = 0, em = 0, falta = 0, quedas = 0, queda_em = -1000, refazer = false }
local function malha_pronta(c)
    local okm, pronta = pcall(function() return c.mesh:call("get_MeshReady") end)
    local okj, tem_junta = pcall(function() return c.mesh:call("get_HasJoint") end)
    return okm and okj and pronta == true and tem_junta == true
end
local function corpo_pronto()
    for _, c in ipairs(criadas) do if c.n == "body" then return malha_pronta(c) end end
    return false
end
function AC.pronto(c) -- v117: material que nao existe neste jogo fica com 0 materiais
    local ok, n = pcall(function() return c.mesh:call("get_MaterialNum") end)
    return malha_pronta(c) and (not ok or type(n) ~= "number" or n > 0)
end
local function todas_prontas()
    if not corpo_pronto() or AC.sem_arquivo and AC.atual() then return false end
    for _, c in ipairs(criadas) do if not malha_pronta(c) or c.ac and not AC.pronto(c) then return false end end
    return true
end
local function remontar(tr, corpo, pasta)
    volta = nil -- v118: vao nascer pecas novas
    soltar_itens(tr)
    criadas, montado_para, corpo_novo, escala = {}, nil, nil, nil
    AC.sem_arquivo = nil
    limpar_extras(tr) -- some com as pecas de antes (como o Reset scripts)
    montar(POR_ID[escolhido], corpo, pasta)
    -- v75: de um personagem para outro, o Leon aparece enquanto o novo carrega (nunca fica invisivel)
    mostrar_leon(tr)
    troca_v.ok, troca_v.em, troca_v.falta, troca_v.refazer = false, os.clock(), 0, false
end
-- v114: o corpo novo aparecia uns 0,1 s antes de a pose e o tamanho dele estarem calculados, torto. Agora aparece ja certo
local function mostrar_novo(sim)
    if not corpo_novo or corpo_novo.a_vista == sim then return end
    corpo_novo.a_vista = sim
    for _, c in ipairs(criadas) do pcall(function() c.mesh:call("get_GameObject"):call("set_DrawSelf", sim) end) end
end
local function desistir_da_troca()
    local r, p = roupa_de(escolhido), POR_ID[escolhido]
    falhou[chave_escolha()] = true
    local base = p.roupas and p.roupas[1]
    if base and r ~= base then
        -- v112: a roupa nao carregou: volta para a primeira roupa da mesma pessoa
        roupa[escolhido] = nil
        msg = r.dlc and (coop_tr and coop_tr("Essa roupa é de um DLC que não está neste jogo.", "That outfit comes from a DLC this game doesn't have.") or "")
            or (coop_tr and coop_tr("Essa roupa não carregou neste jogo.", "That outfit didn't load in this game.") or "")
        msg_cor = 0xFF5A5AE6
        troca_v.refazer, troca_v.tent, troca_v.quedas = true, 0, 0
        conferido_leon = nil
        return
    end
    msg, msg_cor = p.nome .. (coop_tr and coop_tr(" não carregou neste jogo. Voltei para o Leon.", " didn't load in this game. Switched back to Leon.") or ""), 0xFF5A5AE6
    escolhido, roupa.leon = "leon", nil
    conferido_leon = nil
end
-- v105: escolheu um personagem: desfaz tudo da troca de antes, como o Reset scripts do REFramework fazia, e so entao monta o novo
local troca_do_zero = false
local function zerar_troca(tr)
    troca_do_zero = false
    criadas = {}
    limpar_extras(tr)
    mostrar_leon(tr)
    soltar_itens(tr)
    falhou, montado_para, corpo_novo, escala = {}, nil, nil, nil
    if ref_go and not pcall(function() if ref_go:read_qword(0x10) == 0 then error("foi embora") end end) then ref_go = nil end
end
-- v110: a textura marrom. A malha fica pronta antes das texturas: a peca montada nessa hora guarda a textura provisoria (marrom) e
-- nunca pega a de verdade. O Reset scripts resolvia porque montava tudo de novo, com os arquivos ja lidos (log de 25/12: Ada montada
-- 17:09:29 marrom, Reset scripts 17:09:49, certa). Agora o mod faz isso sozinho: monta de novo 2, 6 e 15 s depois de o personagem
-- aparecer, com os arquivos pedidos outra vez, como no Reset scripts. Cada vez custa uns 3 ms e nada pisca.
-- v114: uma vez so, 4 s depois (a segunda so quando o disco demorou a ler). Roupa que ja foi renovada nesta sessao nao precisa outra vez.
local RENOVAR = { 4, 15 }
function AC.chave() local x = AC.atual(); return chave_escolha() .. (x and "/" .. x.id or "") end
local function apareceu()
    if not todas_prontas() then return false end
    -- v112: a malha chega antes dos materiais; quem foi montado nessa hora ficava uns 2 s com as pecas que deviam sumir (mascara, braco mutante)
    for _, c in ipairs(criadas) do if c.fora or c.off then limpar_materiais(c.mesh, c.m, c.fora); c.pe = tirar_partes(c.mesh, c.off) end end
    troca_v.ok = true
    if not troca_v.nasceu then troca_v.nasceu, troca_v.passo, troca_v.lento = os.clock(), renovada[AC.chave()] and 9 or 1, troca_v.tent >= 4 end
    for _, c in ipairs(criadas) do L("conferir " .. c.n .. " " .. tostring(c.m) .. " -> " .. ler_malha(c.mesh)) end
    L(montado_para .. " apareceu, tentativa " .. (troca_v.tent + 1))
    return true
end
local function renovar(tr, corpo, pasta)
    local q = troca_v.nasceu and RENOVAR[troca_v.passo or 9]
    if not q or os.clock() - troca_v.nasceu < q then return false end
    local ok, cena = pcall(function() return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true end)
    if ok and cena then return false end -- no meio de uma cutscene espera ela acabar
    troca_v.passo = troca_v.lento and troca_v.passo + 1 or #RENOVAR + 1
    if troca_v.passo > #RENOVAR then renovada[AC.chave()] = true end
    local antes = cache_res
    cache_res = {} -- pede os arquivos de novo; os de antes ficam vivos ate o fim desta conta
    cache_res[leon_quadril_ref or ""] = antes[leon_quadril_ref or ""]
    local okr, er = pcall(function() remontar(tr, corpo, pasta); apareceu() end)
    if #criadas == 0 then for k, h in pairs(antes) do cache_res[k] = h end; troca_v.passo = #RENOVAR + 1; troca_v.refazer = true end
    L("texturas de " .. chave_escolha() .. " renovadas" .. (okr and "" or ": " .. tostring(er)) .. (troca_v.ok and "" or ", esperando ficar pronta"))
    antes = nil
    return true
end
-- roda a cada 10 quadros com o personagem montado; volta true quando ele esta aparecendo (o Leon pode sumir)
local function conferir(tr, corpo, pasta)
    if troca_v.ok and renovar(tr, corpo, pasta) then return troca_v.ok end
    if troca_v.ok then
        -- depois da troca continua olhando: se o corpo novo sumir, o Leon volta e monta de novo
        local vivo = false
        cada_filho(tr, function(go) if corpo_novo and go:get_address() == corpo_novo.end_go then vivo = true end end)
        if vivo and pcall(function() if corpo_novo.mesh:call("get_HasJoint") == false then error("sem juntas") end end) then troca_v.falta = 0; return true end
        troca_v.falta = troca_v.falta + 1
        if troca_v.falta < 3 then return true end
        troca_v.quedas = os.clock() - troca_v.queda_em < 60 and troca_v.quedas + 1 or 1
        troca_v.queda_em = os.clock()
        L("o corpo de " .. tostring(montado_para) .. " sumiu (" .. troca_v.quedas .. "): montando de novo")
        if troca_v.quedas > 3 then desistir_da_troca(); return false end
        troca_v.tent = 0
        remontar(tr, corpo, pasta)
        return apareceu()
    end
    if apareceu() then return true end
    if os.clock() - troca_v.em < math.min((troca_v.tent + 1) / 3, 1) then return false end -- v95: pelo relogio (a 144 fps desistia em 4 s)
    if AC.atual() and (AC.sem_arquivo or troca_v.tent >= 5) and corpo_pronto() then -- v117: so falta o acessorio: aparece sem ele
        local so_ele = true
        for _, c in ipairs(criadas) do if not c.ac and not malha_pronta(c) then so_ele = false end end
        if so_ele then AC.desistir(); troca_v.tent = 0; remontar(tr, corpo, pasta); return apareceu() end
    end
    if troca_v.tent < 10 then
        troca_v.tent = troca_v.tent + 1
        remontar(tr, corpo, pasta)
        return apareceu()
    end
    -- uns 9 s e 11 tentativas: com o corpo pronto, aceita sem a peca que faltou; sem o corpo, volta para o Leon
    for _, c in ipairs(criadas) do L("nao ficou pronta: " .. c.n .. " " .. tostring(c.m) .. " -> " .. ler_malha(c.mesh)) end
    if corpo_pronto() then troca_v.ok = true; return true end
    desistir_da_troca()
    return false
end

-- ===== v117: o efeito do acessorio =====
-- E o proprio jogo que da o efeito: StatusEffectManager.onAccessoryChecnged(quem, o de antes, o novo) tira os efeitos de um e poe os do outro,
-- sem mexer nos do acessorio que o Leon ja usa. Vale so com a Ada na tela com o acessorio posto; em qualquer outra hora sai.
-- O jogo guarda os efeitos no save: na hora de salvar o efeito sai e volta logo depois, para o save nunca ficar com ele.
-- Se esse cuidado nao puder ser posto nesta versao do jogo, o efeito nao entra (a aparencia sim).
do
    local posto, sujo, guarda, conferido = nil, false, nil, 0 -- posto = { id do acessorio no jogo, quem, de }
    local function gerente() return sdk.get_managed_singleton("chainsaw.StatusEffectManager") end
    local MUDA = "onAccessoryChecnged(chainsaw.ContextID, chainsaw.CostumeAccessory, chainsaw.CostumeAccessory)"
    local function mudar(quem, de, para) local g = gerente(); if not g then return false end; g:call(MUDA, quem, de, para); return true end
    local function por_guarda()
        if guarda ~= nil then return guarda end
        guarda = pcall(function()
            local T = sdk.find_type_definition("chainsaw.StatusEffectManager")
            local salva, le = T:get_method("saveGameSaveData"), T:get_method("loadGameSaveData")
            assert(salva and le and T:get_method(MUDA), "faltam funcoes")
            local tirei = nil
            sdk.hook(salva, function()
                tirei = nil
                if posto and pcall(mudar, posto.quem, posto.id, 0) then tirei = posto end
            end, function(r)
                local p = tirei; tirei = nil
                if p and p == posto then pcall(mudar, p.quem, 0, p.id) end
                return r
            end)
            sdk.hook(le, function() end, function(r) sujo = true; return r end) -- save carregado: os efeitos de antes foram embora
        end)
        if not guarda then L("efeito: nao deu para proteger o save, fica so a aparencia") end
        return guarda
    end
    function AC.tirar_efeito()
        local p = posto
        if not p then return end
        posto = nil
        pcall(mudar, p.quem, p.id, 0)
        L("efeito do acessorio " .. p.de .. " tirado")
    end
    local QUAL = { dano = 1000000, luta = 1000100, faca = 1000200, municao = 1100000 } -- chainsaw.StatusEffectID
    local function valor(g, quem, ef)
        if ef == "municao" then return g:call("isInfiniteAmmo(chainsaw.ContextID)", quem) == true end
        return g:call("getCurrStatusEffectValue(chainsaw.ContextID, chainsaw.StatusEffectID)", quem, QUAL[ef])
    end
    function AC.cuidar_efeito(ctx) -- ctx = o meu Leon, ou nil quando nao e hora
        local x = ctx and montado_para == "ada" and troca_v.ok and AC.atual()
        if x and not x.ef then x = nil end
        if x then
            local tem = false
            for _, c in ipairs(criadas) do if c.ac == x.id then tem = true end end
            if not tem then x = nil end
        end
        if not x then AC.tirar_efeito(); return end
        local quem = ctx:call("get_ContextID")
        if not quem then return end
        if posto and posto.de == x.id and posto.quem:get_address() == quem:get_address() then
            -- o jogo refez a lista (save, area nova): poe de novo, sem somar
            if sujo or os.clock() - conferido > 10 then sujo, conferido = false, os.clock(); mudar(quem, posto.id, posto.id) end
            return
        end
        AC.tirar_efeito()
        local g = gerente()
        if not g or not por_guarda() then return end
        local id = x.id
        local l = g:call("getAccessoryEffects(chainsaw.CostumeAccessory)", id)
        if not l or l:call("get_Count") == 0 then
            id = x.gemeo
            l = g:call("getAccessoryEffects(chainsaw.CostumeAccessory)", id)
            if not l or l:call("get_Count") == 0 then AC.sem_efeito = x.id; return end
            if AC.dele ~= nil and AC.dele.a == quem:get_address() and AC.dele.id == id then AC.sem_efeito = nil; return end
            -- o Leon ja usa o gemeo? Tira e ve se o valor muda; se mudou, o efeito ja valia: poe de volta e deixa com ele
            local v = valor(g, quem, x.ef)
            mudar(quem, id, 0)
            if valor(g, quem, x.ef) ~= v then mudar(quem, 0, id); AC.dele = { a = quem:get_address(), id = id }; AC.sem_efeito = nil; return end
        end
        AC.sem_efeito = nil
        posto = { id = id, quem = quem:add_ref(), de = x.id }
        sujo, conferido = false, os.clock()
        mudar(quem, id, id)
        L("efeito do acessorio " .. x.id .. " (" .. id .. ") valendo")
    end
    function AC.efeito_agora() return posto end -- para teste
end
-- escolher no popup: pede os arquivos primeiro e so troca quando ja deu tempo de ler, para a Ada nao sumir da tela
function AC.escolher(id)
    AC.qual.ada = id ~= 0 and id or nil
    if id ~= 0 then AC.falhou[id] = nil end
    AC.sem_arquivo, AC.msg = nil, nil
    AC.salvar()
    if escolhido ~= "ada" then return end
    local x = AC.atual()
    if x then local cm, cmt = AC.arquivos(x); recurso(cm .. ".mesh", "via.render.MeshResource"); recurso(cmt .. ".mdf2", "via.render.MeshMaterialResource") end
    AC.trocar_em = os.clock() + (x and 0.5 or 0)
end
function AC.desistir()
    local x = AC.atual()
    if not x then return end
    AC.falhou[x.id] = true
    AC.qual.ada = nil
    AC.salvar()
    AC.sem_arquivo = nil
    AC.msg = coop_tr and coop_tr("Esse acessório não carregou. Ele é do Separate Ways, que precisa estar instalado.", "That accessory didn't load. It comes from Separate Ways, which has to be installed.") or ""
    L("acessorio " .. x.id .. " nao existe neste jogo: tirado")
end
function coop_troca_escolher(id, qual)
    if not POR_ID[id] then return end
    escolhido = id
    if qual then roupa[id] = qual end
    msg = nil
    falhou[chave_escolha()] = nil -- v75: clicar de novo tenta de novo (antes ficava marcado com (x) ate dar Reset scripts)
    -- v84: toda escolha zera a troca e monta do zero, mesmo clicando no mesmo personagem
    troca_v.refazer, troca_v.tent, troca_v.quedas, troca_v.nasceu, troca_v.passo = true, 0, 0, nil, 1
    conferido_leon = nil
    AC.falhou, AC.trocar_em = {}, nil
    AC.salvar()
    troca_do_zero = true
    if coop_reset_pela_troca then coop_reset_pela_troca() end
end
-- v105: o personagem escolhido ja esta na tela (ou desistiu e voltou para o Leon)?
function coop_troca_pronta()
    if not jogador_leon then return true end
    if troca_do_zero then return false end
    if sem_troca() or falhou[chave_escolha()] then return montado_para == nil end
    return montado_para == escolhido and troca_v.ok == true and not troca_v.refazer
end
local function nome_pessoa() return POR_ID[escolhido].nome end -- a pessoa, sem a roupa (placa e voz)
function coop_troca_atual() return nome_pessoa() end

local pc_dele = nil
-- o parceiro recebe o nome do personagem para a placa
coop_extras = coop_extras or {}
-- v121: jogando com outro personagem do proprio jogo: quem e, pela malha do corpo
AC.DO_JOGO = { cha0 = "Leon", cha1 = "Ashley", cha2 = "Ada", cha3 = "Luis", cha6 = "Wesker", cha8 = "Ada", chb7 = "Krauser", chi1 = "Luis", chi2 = "Krauser", chi3 = "HUNK", chi5 = "Wesker", chj0 = "Wesker" }
function AC.do_jogo()
    for _, p in ipairs(coop_meu_visual or {}) do if p.n == "body" then return AC.DO_JOGO[p.m:match("/(ch%w%d)%d+_%d%d[%w_]*%.mesh$") or ""] or "Leon" end end
    return "Leon"
end
coop_extras.pc = function()
    if not jogador_leon and jogador_nome then return jogador_nome end -- v72: na parte da Ashley a placa diz Ashley
    if not jogador_leon then return AC.do_jogo() end -- v121: dizia Leon em cima da Ada do proprio jogo
    return nome_pessoa()
end
-- v114: trocando de personagem ou de roupa agora (o novo ainda nao esta inteiro na tela)
coop_extras.tm = function()
    if not jogador_leon then return nil end
    -- v121: de volta ao Leon do jogo nao ha o que montar: o aviso ficava ligado para sempre, e o amigo via o personagem de antes parado por 4 s
    if troca_do_zero or troca_v.refazer and not sem_troca() and not falhou[chave_escolha()] then return 1 end
    if montado_para and not (troca_v.ok and corpo_novo and corpo_novo.pares and escala) then return 1 end
end
coop_extras.pci = function() if jogador_leon and POR_ID[escolhido].roupas then return chave_escolha() end end -- v111: qual roupa, quando ha mais de uma

local sem_corpo = nil
re.on_frame(function()
    frame = frame + 1
    if estado_sujo and frame % 30 == 0 then gravar_estado() end
    if frame % 10 ~= 0 then return end
    local com_ada = nil -- v117: chegou ate o fim com um personagem montado (o efeito do acessorio so vale assim)
    local ok, e = pcall(function()
        -- placa: personagem do parceiro
        if frame % 30 == 0 then
            local r = coop_ler_remoto and coop_ler_remoto()
            -- v105: o parceiro trocou de personagem: o boneco dele esquece as pecas que nao tinham carregado
            local dele = r and (r.pci or r.pc)
            if type(dele) == "string" and dele ~= pc_dele then
                if pc_dele and coop_boneco_trocou then coop_boneco_trocou() end
                pc_dele = dele
            end
            if r and type(r.pc) == "string" and #r.pc > 0 then coop_placa_personagem = r.pc:sub(1, 12) else coop_placa_personagem = "Leon" end
        end
        local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
        local ctx = cm and cm:call("getPlayerContextRef")
        local corpo = ctx and ctx:call("get_BodyGameObject")
        if not corpo then
            -- v111: tela inicial ou jogo carregando: esquece as pecas, e o coop_0_pecas.lua some com elas
            sem_corpo = sem_corpo or os.clock()
            if #criadas > 0 and os.clock() - sem_corpo > 1 then criadas, montado_para, corpo_novo, ref_go, escala = {}, nil, nil, nil, nil end
            return
        end
        sem_corpo = nil
        local pasta = corpo:call("get_Folder")
        local tr = corpo:call("get_Transform")
        local ce, pe = corpo:get_address(), pasta and pasta:get_address()
        -- v72: outro personagem do jogo (parte da Ashley): a troca fica parada e nao mexe nas pecas dele
        local kind = nil
        pcall(function() kind = ctx:call("get_KindID") end)
        jogador_leon = (kind == nil or kind == LEON_KIND)
        jogador_nome = NOME_DO_JOGADOR[kind]
        if not jogador_leon then
            if ce ~= corpo_end or pe ~= pasta_end then
                criadas, montado_para, corpo_novo, ref_go, escala = {}, nil, nil, nil, nil
                corpo_end, pasta_end = ce, pe
            end
            coop_extras.jp, coop_extras.jr = nil, nil
            devolver_pecas_do_jogo(tr)
            return
        end
        if pendente then
            limpar_extras(tr)
            restaurar_pendente(tr)
        end
        if troca_do_zero then zerar_troca(tr) end
        if ce ~= corpo_end then escondidas, itens_base = {}, {}; salvar_estado() end
        if ce ~= corpo_end or pe ~= pasta_end then
            -- corpo novo ou area nova: esquece o que foi criado (sem mexer) e monta de novo
            criadas, montado_para, corpo_novo, ref_go, escala = {}, nil, nil, nil, nil
            corpo_end, pasta_end = ce, pe
        end
        -- liga a lista de pecas a mais e as juntas do corpo novo no pacote do parceiro
        if pecas_visiveis and pecas_visiveis ~= meu_pv then pv_original = pecas_visiveis; pecas_visiveis = meu_pv end
        local pronto = montado_para and troca_v.ok and corpo_novo and corpo_novo.pares and escala
        coop_extras.jp = pronto and jp_novo or nil
        coop_extras.jr = pronto and jr_novo or nil
        if sem_troca() or falhou[chave_escolha()] then
            criadas, montado_para, corpo_novo = {}, nil, nil
            limpar_extras(tr)
            mostrar_leon(tr)
            soltar_itens(tr)
            if sem_troca() then garantir_leon_visivel(tr, ce) end
            return
        end
        if AC.trocar_em and os.clock() >= AC.trocar_em then AC.trocar_em = nil; if montado_para == "ada" then troca_v.refazer = true end end
        if montado_para ~= escolhido or troca_v.refazer then
            troca_v.tent, troca_v.nasceu = 0, nil
            remontar(tr, corpo, pasta)
        end
        volta = troca_v.ok and { tr = tr, malha = {} } or nil
        limpar_extras(tr)
        local aparecendo = conferir(tr, corpo, pasta)
        if coop_troca_mover_itens == false then soltar_itens(tr) end
        mapear(tr)
        calcular_escala(pasta, tr)
        local certo = corpo_novo and corpo_novo.pares and escala
        if aparecendo and corpo_novo and not certo then
            corpo_novo.torto = corpo_novo.torto or os.clock()
            certo = os.clock() - corpo_novo.torto > 1.5
        end
        -- v75: o Leon so some quando o corpo novo ja apareceu (antes sumia na hora e ficava invisivel enquanto carregava)
        if aparecendo and (certo or not corpo_novo) then mostrar_novo(true); esconder_leon(tr) else mostrar_novo(false) end
        com_ada = ctx
    end)
    volta = nil
    if not ok then L("erro: " .. tostring(e)) end
    local oke, ee = pcall(AC.cuidar_efeito, com_ada)
    if not oke and not AC.erro then AC.erro = true; L("efeito: " .. tostring(ee)) end
end)

-- desenhado dentro do F10 > Voce (o coop_menu.lua chama e passa as pecas do menu em U)
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local ajustes_abertos = false
-- v117: janelinha dos acessorios, no jeito da das roupas. So a Ada tem
local EFEITO_T = {
    luta = { "+50% de dano nos golpes corpo a corpo", "+50% melee damage" }, faca = { "+50% de dano com a faca", "+50% knife damage" },
    dano = { "-30% de dano recebido", "30% less damage taken" }, municao = { "Munição infinita", "Infinite ammo" },
}
function AC.rotulo() local x = AC.atual(); return TR("Acessório", "Accessory") .. ": " .. (x and TR(x.nome, x.en) or TR("Nenhum", "None")) end
local janela_roupas
function AC.janela(U)
    if not U.popup then return end
    U.popup(TR("Acessórios da Ada", "Ada's accessories"), function()
        local com, sem, atual = {}, { { 0, TR("Nenhum", "None"), AC.qual.ada == nil and "marcado" or nil } }, AC.atual()
        for _, x in ipairs(AC.lista) do
            local t = x.ef and com or sem
            t[#t + 1] = { x.id, TR(x.nome, x.en) .. (x.ef and ": " .. TR(EFEITO_T[x.ef][1], EFEITO_T[x.ef][2]) or "") .. (AC.falhou[x.id] and " (x)" or ""), atual == x and "marcado" or nil }
        end
        local c = U.botoes(sem, 2, 36)
        U.info(TR("Com o efeito deles (vale na campanha):", "With their effect (it works in the campaign):"))
        c = U.botoes(com, 1, 34) or c
        if c then AC.escolher(c) end
        if AC.msg then U.info(AC.msg, U.VERMELHO) end
        if atual and AC.sem_efeito == atual.id then U.info(TR("Neste jogo o efeito dele não existe: fica só a aparência.", "This game doesn't have its effect: looks only."), U.AMARELO) end
        local b = U.botoes({ { "ac_roupas", TR("Escolher a roupa", "Choose the outfit") }, { "ac_ok", TR("Pronto", "Done") } }, 2, 34)
        if b == "ac_roupas" then janela_roupas(U, "ada") elseif b then U.popup(nil) end
    end)
end
-- v112: janelinha por cima do menu com as roupas da pessoa
function janela_roupas(U, id)
    if not U.popup then return end
    local p = POR_ID[id]
    U.popup(TR("Roupas: ", "Outfits: ") .. TR(p.nome, p.en or p.nome), function()
        local l, d = {}, {}
        for _, r in ipairs(p.roupas) do
            local t = r.dlc and d or l
            t[#t + 1] = { r.id, TR(r.nome, r.en) .. (falhou[id .. "/" .. r.id] and " (x)" or ""), escolhido == id and roupa_de(id) == r and "marcado" or nil }
        end
        local c = U.botoes(l, 2, 40)
        if #d > 0 then
            U.info(TR("Roupas de DLC (só aparecem se o DLC estiver instalado):", "DLC outfits (they need the DLC installed):"))
            c = U.botoes(d, 2, 36) or c
        end
        if c then coop_troca_escolher(id, c) end
        if msg then U.info(msg, U.VERMELHO) end
        if id == "ada" and U.botoes({ { "abrir_ac2", AC.rotulo() } }, 1, 36) then AC.janela(U); return end -- v117
        if U.botoes({ { "roupa_ok", TR("Pronto", "Done") } }, 1, 34) then U.popup(nil) end
    end)
end
function coop_troca_montado() return corpo_novo and troca_v.ok == true and montado_para or nil end -- v112: quem esta na tela (coop_movimentos)
function coop_troca_menu(U)
    U.cartao("troca", TR("Seu personagem", "Your character"), function()
        if not jogador_leon then
            U.info(TR("Você não está com o Leon agora. A troca volta sozinha quando o Leon voltar.",
                "You are not playing as Leon right now. The swap comes back with Leon."), U.AMARELO)
        end
        local l = {}
        for i, p in ipairs(PERS) do l[i] = { p.id, TR(p.nome, p.en or p.nome) .. (falhou[p.id .. "/" .. tostring(roupa_de(p.id).id)] and " (x)" or ""), escolhido == p.id and "marcado" or nil } end
        local c = U.botoes(l, 3, 38)
        if c then
            coop_troca_escolher(c)
            if POR_ID[c].roupas then janela_roupas(U, c) end -- v112: quem tem mais de uma roupa abre a janela para escolher
        end
        if POR_ID[escolhido].roupas then
            local r = roupa_de(escolhido)
            if U.botoes({ { "abrir_roupas", TR("Escolher a roupa", "Choose the outfit") .. ": " .. TR(r.nome, r.en), "cheio" } }, 1, 36) then janela_roupas(U, escolhido) end
        end
        if escolhido == "ada" and U.botoes({ { "abrir_ac", AC.rotulo(), "cheio" } }, 1, 36) then AC.janela(U) end -- v117: so ela tem
        if escolhido == "ada" and AC.msg then U.info(AC.msg, U.VERMELHO) end
        if montado_para and coop_mov_menu then coop_mov_menu(U) end
        U.info(TR("Seu parceiro vê o mesmo personagem e a mesma roupa.", "Your partner sees the same character and outfit."))
        if msg then U.info(msg, U.VERMELHO) end
        if not montado_para then return end
        if U.botoes({ { "abrir_aj", ajustes_abertos and TR("Esconder os ajustes da arma", "Hide weapon adjustments") or TR("Ajustar a arma e os braços", "Adjust weapon and arms") } }, 1, 30) then
            ajustes_abertos = not ajustes_abertos
        end
    end)
    if not (montado_para and ajustes_abertos) then return end
    U.cartao("troca_aj", TR("Arma e braços: ", "Weapon and arms: ") .. POR_ID[montado_para].nome, function()
        local m, v = U.chave("apoio", TR("Mão de apoio segura a arma", "Support hand holds the weapon"), TR("Nas armas de duas mãos.", "On two-handed weapons."), troca_op.apoio ~= false)
        if m then troca_op.apoio = v; salvar_troca_op() end
        m, v = U.chave("bracoleon", TR("Braços na pose do Leon", "Arms in Leon's pose"), TR("Deixa a arma encaixar na mão.", "Makes the weapon fit the hand."), troca_op.braco_leon)
        if m then troca_op.braco_leon = v; salvar_troca_op() end
        m, v = U.chave("mover", TR("Mover as armas para o corpo novo", "Move weapons to the new body"), nil, coop_troca_mover_itens ~= false)
        if m then coop_troca_mover_itens = v end
        m, v = U.barra("abrir", TR("Abrir os braços", "Open the arms"), tonumber(troca_op.abrir[montado_para]) or 0, 0, 25, 1, "°")
        if m then troca_op.abrir[montado_para] = v; salvar_troca_op() end
        if coop_troca_mover_itens ~= false then
            U.info(TR("Se a arma ficar fora da mão, mexa aqui até o cabo entrar na palma.", "If the weapon sits outside the hand, move it here until the grip is in the palm."))
            local a = ajuste_mao[montado_para] or { ajuste_de(montado_para) }
            if not ajuste_mao[montado_para] then for i = 1, 3 do a[i] = a[i] * 100 end end
            local mudou = false
            for i, eixo in ipairs({ TR("Para os lados (X)", "Sideways (X)"), TR("Altura (Y)", "Height (Y)"), TR("Frente e trás (Z)", "Forward and back (Z)") }) do
                m, v = U.barra("ajmao" .. i, eixo, tonumber(a[i]) or 0, -10, 10, 0.1, " cm")
                if m then a[i] = math.floor(v * 10 + 0.5) / 10; mudou = true end
            end
            if U.botoes({ { "ajmao0", TR("Zerar", "Reset") } }, 3, 30) then a = { 0, 0, 0 }; mudou = true end
            if mudou then
                ajuste_mao[montado_para] = a
                pcall(json.dump_file, "coop/troca_ajuste.json", ajuste_mao)
            end
        end
    end)
end

-- v117: textos dos acessorios nos outros idiomas (os nomes sao os do proprio jogo)
AC.IDI = {
    ["Glasses (Rectangle)"] = { "Gafas (rectangulares)", "Lunettes rectangulaires", "Brille (viereckige Gläser)", "Occhiali rettangolari", "Очки (прямоугольные)" },
    ["Glasses (Windsor)"] = { "Gafas (Windsor)", "Lunettes Windsor", "Brille (Windsor)", "Occhiali Windsor", "Очки (Виндзор)" },
    ["Glasses (Round)"] = { "Gafas (redondas)", "Lunettes rondes", "Brille (runde Gläser)", "Occhiali rotondi", "Очки (круглые)" },
    ["Sunglasses (Windsor)"] = { "Gafas de sol (Windsor)", "Lunettes de soleil Windsor", "Sonnenbrille (Windsor)", "Occhiali da sole Windsor", "Тёмные очки (Виндзор)" },
    ["Sunglasses (Oversized)"] = { "Gafas de sol (grandes)", "Lunettes de soleil Oversize", "Sonnenbrille (Oversize)", "Occhiali da sole oversize", "Тёмные очки (крупные)" },
    ["Sunglasses (Browline)"] = { "Gafas de sol (ajustadas)", "Lunettes de soleil Browline", "Sonnenbrille (Browline)", "Occhiali da sole Browline", "Тёмные очки (Броулайн)" },
    ["Countess Set"] = { "Set de condesa", "Parure de comtesse", "Schmuck-Set", "Set da contessa", "Набор «Графиня»" },
    ["Cute Bear Earring"] = { "Pendiente de osito", "Boucle d'oreille ourson", "Niedlicher Bären-Ohrring", "Orecchino con orsetto", "Серёжка с медвежонком" },
    ["Hair Color (Blonde)"] = { "Color de pelo (Rubia)", "Coloration blonde", "Haarfarbe (blond)", "Capelli biondi", "Цвет волос (светлый)" },
    ["Hair Color (Green)"] = { "Color de pelo (Verde)", "Coloration verte", "Haarfarbe (grün)", "Capelli verdi", "Цвет волос (зелёный)" },
    ["Wolf Set"] = { "Set de loba", "Set de loup", "Wolfs-Set", "Set da lupo", "Набор «Волчица»" },
    ["Bear Hat"] = { "Sombrero de oso", "Chapeau d'ours", "Bärenmütze", "Cappello da orso", "Шапка с медведем" },
    ["Chicken Hat"] = { "Sombrero de pollo", "Chapeau de coq", "Hühnerkopf", "Cappello da gallo", "Шапка с курицей" },
    ["Cat Set"] = { "Set de gata", "Set de chat", "Katzen-Set", "Set da gatto", "Набор «Кошка»" },
    -- a janela das roupas nao tinha traducao para estes
    ["Outfits: "] = { "Ropa: ", "Tenues : ", "Outfits: ", "Abiti: ", "Наряды: " },
    ["Choose the outfit"] = { "Elegir la ropa", "Choisir la tenue", "Outfit wählen", "Scegli l'abito", "Выбрать наряд" },
    ["That outfit didn't load in this game."] = { "Esa ropa no se cargó en este juego.", "Cette tenue n'a pas chargé dans ce jeu.", "Dieses Outfit wurde in diesem Spiel nicht geladen.",
        "Quell'abito non si è caricato in questo gioco.", "Этот наряд не загрузился в этой игре." },
    ["That outfit comes from a DLC this game doesn't have."] = { "Esa ropa es de un DLC que este juego no tiene.", "Cette tenue vient d'un DLC que ce jeu n'a pas.",
        "Dieses Outfit gehört zu einem DLC, den dieses Spiel nicht hat.", "Quell'abito è di un DLC che questo gioco non ha.", "Этот наряд из DLC, которого нет в этой игре." },
    ["DLC outfits (they need the DLC installed):"] = { "Ropa de DLC (necesita el DLC instalado):", "Tenues de DLC (le DLC doit être installé) :", "DLC-Outfits (der DLC muss installiert sein):",
        "Abiti dei DLC (serve il DLC installato):", "Наряды из DLC (нужно установленное DLC):" },
    ["Your partner sees the same character and outfit."] = { "Tu compañero ve el mismo personaje y la misma ropa.", "Ton partenaire voit le même personnage et la même tenue.",
        "Dein Partner sieht dieselbe Figur und dasselbe Outfit.", "Il tuo compagno vede lo stesso personaggio e lo stesso abito.", "Напарник видит того же персонажа и тот же наряд." },
    ["None"] = { "Ninguno", "Aucun", "Keines", "Nessuno", "Нет" },
    ["Accessory"] = { "Accesorio", "Accessoire", "Accessoire", "Accessorio", "Аксессуар" },
    ["Ada's accessories"] = { "Accesorios de Ada", "Accessoires d'Ada", "Adas Accessoires", "Accessori di Ada", "Аксессуары Ады" },
    ["+50% melee damage"] = { "+50% de daño cuerpo a cuerpo", "+50 % de dégâts au corps à corps", "+50 % Nahkampfschaden", "+50% di danni corpo a corpo", "+50% урона в ближнем бою" },
    ["+50% knife damage"] = { "+50% de daño con cuchillo", "+50 % de dégâts au couteau", "+50 % Messerschaden", "+50% di danni con il coltello", "+50% урона ножом" },
    ["30% less damage taken"] = { "-30% de daño recibido", "-30 % de dégâts subis", "-30 % erlittener Schaden", "-30% di danni subiti", "-30% получаемого урона" },
    ["Infinite ammo"] = { "Munición infinita", "Munitions infinies", "Unendlich Munition", "Munizioni infinite", "Бесконечные патроны" },
    ["With their effect (it works in the campaign):"] = { "Con su efecto (vale en la campaña):", "Avec leur effet (il marche dans la campagne) :", "Mit ihrem Effekt (gilt in der Kampagne):",
        "Con il loro effetto (vale nella campagna):", "С их эффектом (действует в кампании):" },
    ["That accessory didn't load. It comes from Separate Ways, which has to be installed."] = { "Ese accesorio no se cargó. Es de Separate Ways, que tiene que estar instalado.",
        "Cet accessoire n'a pas chargé. Il vient de Separate Ways, qui doit être installé.", "Dieses Accessoire wurde nicht geladen. Es gehört zu Separate Ways, das installiert sein muss.",
        "Quell'accessorio non si è caricato. È di Separate Ways, che deve essere installato.", "Этот аксессуар не загрузился. Он из Separate Ways, которое должно быть установлено." },
    ["This game doesn't have its effect: looks only."] = { "Este juego no tiene su efecto: solo la apariencia.", "Ce jeu n'a pas son effet : apparence seulement.",
        "Dieses Spiel hat seinen Effekt nicht: nur das Aussehen.", "Questo gioco non ha il suo effetto: solo l'aspetto.", "В этой игре нет его эффекта: только внешний вид." },
}
re.on_frame(function()
    if not AC.IDI or type(coop_idiomas_txt) ~= "table" then return end
    for k, v in pairs(AC.IDI) do if not coop_idiomas_txt[k] then coop_idiomas_txt[k] = v end end
    AC.IDI = nil
end)
-- ao reiniciar os scripts: tira o personagem novo e devolve o Leon como era
re.on_script_reset(function()
    pcall(AC.tirar_efeito)
    pcall(function()
        local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
        local corpo = cm:call("getPlayerContextRef"):call("get_BodyGameObject")
        if not corpo or corpo:get_address() ~= corpo_end then return end
        if not jogador_leon then return end -- v72: corpo da Ashley: nada da troca para desfazer
        local tr = corpo:call("get_Transform")
        criadas = {}
        limpar_extras(tr)
        mostrar_leon(tr)
        soltar_itens(tr)
    end)
    pcall(gravar_estado)
end)
