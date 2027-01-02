-- RE4 Coop 4P: boneco de UM jogador, com as pecas (roupa, cabelo, arma) e a pose que ele manda.
-- O RE4Coop-4P.exe grava este arquivo 4 vezes (coop_clone_j1.lua ate coop_clone_j4.lua), trocando o numero abaixo pelo numero
-- do jogador (host = 1). O boneco se chama "coop_j<numero>" e as pecas "coop_j<numero>_<peca>". O do seu proprio numero nunca aparece.
local SLOT = tonumber("__SLOT__") or 2
local clone_dt = 0
local NOME = "coop_j" .. SLOT
local ultimo_t_clone, visto_clone, clone_oculto = nil, nil, false
local status = "clone: aguardando"
local raiz_go, raiz_tr, pares = nil, nil, {}
local tr_fonte, pasta = nil, nil
local alvo, suave, pose_remota, visual_remoto = nil, nil, nil, nil
local sinc_ja = false -- chegou lista de pecas neste quadro: confere ja, para a roupa e a pose entrarem juntas
local assinatura, frame, ultimo_monte = nil, 0, -1000
local cache_res = {}
-- v74: previsao do movimento (velocidade do parceiro) e relogios da suavizacao por tempo
local seq_clone, alvo_t, alvo_chegou, vel, ping_ms, relogio_clone, relogio_pose = nil, nil, nil, nil, 0, nil, nil

local function L(m) log.info("[coop_clone] " .. m) end
local function objeto_vivo(o) local ok, v = pcall(function() return o:read_qword(0x10) ~= 0 end); return ok and v end
local raiz_viva = false -- ja vi este boneco vivo
local function tenta(o, n, ...) local a = {...}; local ok, r = pcall(function() return o:call(n, table.unpack(a)) end); if not ok then L(n .. " falhou: " .. tostring(r)) return nil end; return r end

local function nlerp(q, x, y, z, w, t)
    if q.x * x + q.y * y + q.z * z + q.w * w < 0 then x, y, z, w = -x, -y, -z, -w end
    local a, b = q.x + (x - q.x) * t, q.y + (y - q.y) * t
    local c, d = q.z + (z - q.z) * t, q.w + (w - q.w) * t
    local n = math.sqrt(a * a + b * b + c * c + d * d)
    if n < 1e-6 then return q end
    q.x, q.y, q.z, q.w = a / n, b / n, c / n, d / n
    return q
end

-- carrega um arquivo do jogo (mesh ou material) pelo caminho. Quem guarda e devolve os arquivos e o coop_0_pecas.lua; aqui fica so o que
-- este boneco ja pediu (renovar = esquecer daqui, para pedir de novo)
local function recurso(caminho, tipo)
    local h = coop_arquivo(caminho, tipo, caminho and not cache_res[caminho])
    if h then cache_res[caminho] = true; return h end
    if caminho then L("nao carregou " .. tostring(caminho)) end
    return nil
end

local mk_fld = sdk.find_type_definition("via.GameObject"):get_method("create(System.String, via.Folder)")
local function criar(nome)
    local go = mk_fld:call(nil, nome, pasta)
    if not go then return nil end
    go = go:add_ref(); go:call(".ctor")
    if coop_peca_nova then coop_peca_nova(go, NOME) end
    return go
end

-- v57: peca do parceiro que nao carrega no seu jogo fica marcada aqui; no lugar dela entra a sua peca do mesmo tipo
local falhou = {}
-- v110: roupa do parceiro que aparece pela primeira vez aqui: a malha chega antes das texturas e o boneco fica marrom. Monta o boneco
-- de novo 2, 6 e 15 s depois, com os arquivos pedidos outra vez (o que o Reset scripts fazia).
-- v114: uma renovacao so por roupa (a segunda so quando o disco demorou), e sem ninguem ver: o novo e montado escondido (veja "antiga")
local RENOVAR, estreias, estreou = { 4, 15 }, {}, {}
local lento = {} -- arquivo que demorou a ser lido neste PC
local antiga = nil -- o boneco de antes, na tela ate o novo estar inteiro: { go, tr, c, criadas, pares, pose, desde }
local function id_peca(p) return p.m .. "|" .. (p.mt or "") end -- a mesma malha com outra textura e outra roupa
-- v117 desempenho: os nomes compridos de cada peca sao colados uma vez por lista recebida, e nao em toda conferencia
local coladas = setmetatable({}, { __mode = "k" })
local function chaves_da_peca(p)
    local k = coladas[p]
    if not k or k.n ~= p.n or k.m ~= p.m or k.mt ~= p.mt then
        k = { n = p.n, m = p.m, mt = p.mt, falha = p.n .. "|" .. p.m, id = p.n .. "|" .. id_peca(p) }
        coladas[p] = k
    end
    return k
end
local function e_ac(p) return p.m:match("([^/]+)$"):find("^ac%d") ~= nil end
-- v119: o arquivo desta roupa voltou para o jogo: se ela aparecer de novo, e como a primeira vez (monta outra vez quando a textura chegar)
coop_ao_soltar_arquivo[#coop_ao_soltar_arquivo + 1] = function(caminho)
    cache_res[caminho] = nil
    for k in pairs(estreou) do if k:find(caminho, 1, true) then estreou[k] = nil end end
end
local remapear_ate = -1
local function por_mesh(go, p)
    local m = tenta(go, "createComponent(System.Type)", sdk.typeof("via.render.Mesh"))
    if not m then return false end
    m = m:add_ref(); m:call(".ctor()")
    local h = recurso(p.m, "via.render.MeshResource")
    if not h then falhou[p.n .. "|" .. p.m] = true; pcall(function() go:call("set_DrawSelf", false) end); return false end
    tenta(m, "setMesh", h)
    local cmt = p.mt or p.m:gsub("%.mesh$", ".mdf2")
    local mt = recurso(cmt, "via.render.MeshMaterialResource")
    if mt then tenta(m, "set_Material", mt) end
    coop_peca_usa(go, p.m); coop_peca_usa(go, cmt)
    if p.n and not p.pai and not p.n:find("^wp") and not e_ac(p) and not estreou[id_peca(p)] then
        estreou[id_peca(p)] = true
        estreias[#estreias + 1] = { m = id_peca(p), a = p.m, em = os.clock(), i = 1 }
    end
    return m
end

-- v57: liga/desliga as partes da malha igual ao parceiro (qual mira, qual acessorio).
-- Repete algumas vezes logo depois de criar, porque a malha pode ainda estar carregando.
local function aplicar_bits(c, p)
    if not c.mesh then return end
    local pe, me = p.pe or "", p.me or ""
    if c.pe == pe and c.me == me then
        if (c.bits_vezes or 0) >= 10 or os.clock() - (c.bits_em or 0) < 0.33 then return end -- v95: pelo relogio, ate 3,3 s
    else
        c.bits_vezes = 0
    end
    local velho_pe, velho_me = c.pe or "", c.me or ""
    pcall(function()
        local n = math.max(#pe, #velho_pe)
        for i = 1, n do c.mesh:call("setPartsEnable", i - 1, pe:sub(i, i) ~= "0") end
        n = math.max(#me, #velho_me)
        for i = 1, n do c.mesh:call("setMaterialsEnable", i - 1, me:sub(i, i) ~= "0") end
    end)
    c.pe, c.me, c.bits_em, c.bits_vezes = pe, me, os.clock(), (c.bits_vezes or 0) + 1
end

-- v111: os grupos de numero alto (laser das pistolas, arranhoes) e as pecas de dentro da arma (pente da Red9, ferrolho, carregador)
local function chave_lista(l) local s = {}; for _, v in ipairs(l) do s[#s + 1] = type(v) == "table" and table.concat(v, ",") or tostring(v) end return table.concat(s, "|") end
local function aplicar_arma(c, p)
    if not c.mesh or not c.tr or not (p.px or p.jo or c.px_k or c.jo_k) then return end
    local px, jo = p.px or {}, p.jo or {}
    if c.lido_p ~= p or c.lido_px ~= p.px or c.lido_jo ~= p.jo then -- v117: a mesma lista de antes: as chaves tambem sao as mesmas
        c.lido_p, c.lido_px, c.lido_jo, c.kx, c.kj = p, p.px, p.jo, chave_lista(px), chave_lista(jo)
    end
    local kx, kj = c.kx, c.kj
    local novo = c.criado_t and os.clock() - c.criado_t < 4 -- a malha pode ainda estar carregando
    if c.px_k ~= kx or (novo and frame % 30 == 0) then
        local era = c.px or {}
        c.px_k, c.px = kx, px
        pcall(function()
            for _, i in ipairs(era) do c.mesh:call("setPartsEnable", i, true) end
            for _, i in ipairs(px) do c.mesh:call("setPartsEnable", i, false) end
        end)
    end
    if c.jo_k == kj and not (novo and frame % 10 == 0) and frame - (c.jo_em or 0) < 60 then return end
    c.jo_k, c.jo_em = kj, frame
    pcall(function()
        local lj = c.jn_l -- v118: juntas da arma e os nomes delas, guardados por 10 s
        if novo or not lj or os.clock() - c.jn_em > 10 then
            local js = c.tr:call("get_Joints")
            if not js then return end
            lj = {}
            for i, j in ipairs(js:get_elements()) do lj[i] = { j, j:call("get_Name") } end
            c.jn_l, c.jn_em = #lj > 0 and lj or nil, os.clock()
        end
        local quer, mexidas = {}, {}
        for _, e in ipairs(jo) do if type(e[1]) == "string" and #e >= 9 then quer[e[1]] = e end end
        for _, x in ipairs(lj) do
            local j, nome = x[1], x[2]
            local e = quer[nome]
            if e or (c.mexidas and c.mexidas[nome]) then
                local lp, lr, ls = j:call("get_LocalPosition"), j:call("get_LocalRotation"), j:call("get_LocalScale")
                if e then
                    mexidas[nome] = true
                    lp.x, lp.y, lp.z = e[2], e[3], e[4]
                    lr.x, lr.y, lr.z, lr.w = e[5], e[6], e[7], e[8]
                    ls.x, ls.y, ls.z = e[9], e[9], e[9]
                else lp, lr, ls = j:call("get_BaseLocalPosition"), j:call("get_BaseLocalRotation"), j:call("get_BaseLocalScale") end
                j:call("set_LocalPosition", lp); j:call("set_LocalRotation", lr); j:call("set_LocalScale", ls)
            end
        end
        c.mexidas = mexidas
    end)
end

-- troca as pecas do parceiro que nao carregaram pelas suas do mesmo tipo (ou tira, se voce nao tem)
local function trocar_falhas(v)
    if next(falhou) == nil then return v end -- v117
    local tem = false
    for _, p in ipairs(v) do if falhou[p.n .. "|" .. p.m] then tem = true; break end end
    if not tem then return v end
    local meus = {}
    for _, p in ipairs(coop_meu_visual or {}) do meus[p.n] = p end
    local r = {}
    for _, p in ipairs(v) do
        if falhou[p.n .. "|" .. p.m] then
            local q = meus[p.n]
            -- v120: malha de um mod que so ele tem: entra a do proprio jogo com o mesmo material (o rosto normal do personagem dele), nao a sua
            local do_jogo = p.mt and p.mt:gsub("%.mdf2$", ".mesh")
            if not p.pai and do_jogo and do_jogo ~= p.m and do_jogo ~= p.mt and not falhou[p.n .. "|" .. do_jogo] then
                q = { n = p.n, m = do_jogo, mt = p.mt, s = p.s, pj = p.pj, lp = p.lp, lr = p.lr }
            end
            -- v117: acessorio da Ada que este jogo nao tem (falta o Separate Ways): ela fica com o cabelo dela, e o resto some
            if p.n == "hair_ac" or p.n == "ac_ada" and (p.m:find("ac3700", 1, true) or p.m:find("ac4000", 1, true)) then
                local cab = "_Mercenaries/Character/ch/cha8/cha800/20/cha800_20"
                q = { n = "hair_ada", m = cab .. ".mesh", mt = cab .. ".mdf2", s = p.s, pj = p.pj, lp = p.lp, lr = p.lr }
            elseif p.n == "ac_ada" then q = nil end
            -- v58: arma que voce nao tem (DLC): usa a arma comum da mesma familia (ex.: wp4004 -> wp4000)
            local fam = p.n:match("^(wp%d%d)%d%d$")
            if not q and fam and not p.pai then
                local base_n = fam .. "00"
                local m2 = p.m:gsub(p.n, base_n)
                if base_n ~= p.n and not falhou[p.n .. "|" .. m2] then
                    q = { n = p.n, m = m2, mt = m2:gsub("%.mesh$", ".mdf2"), s = p.s, pj = p.pj, lp = p.lp, lr = p.lr }
                end
            end
            if q and not falhou[q.n .. "|" .. q.m] then r[#r + 1] = q end
        else
            r[#r + 1] = p
        end
    end
    return r
end

local function apagar_velhos()
    local cena = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
    for _ = 1, 20 do
        local velho = cena and cena:call("findGameObject(System.String)", NOME)
        if not velho then break end
        pcall(function() velho:call("set_DrawSelf", false) end)
        -- v94: esconder o corpo nao esconde as pecas penduradas nele: some com elas tambem (senao fica uma copia parada)
        pcall(function()
            local f, n = velho:call("get_Transform"):call("get_Child"), 0
            while f and n < 60 do
                n = n + 1
                f:call("get_GameObject"):call("set_DrawSelf", false)
                local g, m = f:call("get_Child"), 0 -- pecas dentro da arma
                while g and m < 30 do m = m + 1; g:call("get_GameObject"):call("set_DrawSelf", false); g = g:call("get_Next") end
                f = f:call("get_Next")
            end
        end)
        pcall(function() velho:call("set_Name", "coop_apagado") end)
    end
end

-- v94: nomes das juntas do corpo do parceiro (chave jk -> { nome -> posicao na lista dele }) e a chave usada no mapa atual
local nomes_dele, jk_mapa = {}, nil
local function guardar_nomes(jk, jn)
    if nomes_dele[jk] then return end
    local t, i = {}, 0
    for nome in (jn .. "|"):gmatch("([^|]*)|") do i = i + 1; if not t[nome] then t[nome] = i end end
    nomes_dele[jk] = t
end
local function mapear()
    local fj = tr_fonte:call("get_Joints"); local dj = raiz_tr:call("get_Joints")
    if not fj or not dj then return end
    local jk = pose_remota and pose_remota.jk
    local dele = jk and jk ~= coop_meu_jk and nomes_dele[jk] or nil
    if jk and jk ~= coop_meu_jk and not dele then return end -- corpo diferente do seu: espera os nomes (chegam em ate 1 s)
    local por_nome = {}
    for i, j in ipairs(fj:get_elements()) do por_nome[j:call("get_Name")] = { j, i } end
    pares = {}
    for _, j in ipairs(dj:get_elements()) do
        local nome = j:call("get_Name")
        local s = por_nome[nome]
        if dele then
            if dele[nome] then table.insert(pares, { s and s[1] or nil, j, dele[nome] }) end
        elseif s then table.insert(pares, { s[1], j, s[2] }) end
    end
    jk_mapa = jk
end

-- monta o segundo Leon aos poucos: o esqueleto fica, so as pecas que mudaram sao trocadas
local criadas = {}      -- criadas[chave] = { go, tr, visto }
local raiz_c = nil
local base_atual = nil
local pasta_montagem = nil
local estado = {} -- a pose suavizada (veja la embaixo)

-- v111: o que nao esta aqui some sozinho (coop_0_pecas.lua)
if coop_pecas_dono then coop_pecas_dono[NOME] = function()
    local s = {}
    if raiz_go then s[raiz_go:get_address()] = true end
    for _, c in pairs(criadas) do if c.go then s[c.go:get_address()] = true end end
    if antiga then
        s[antiga.go:get_address()] = true
        for _, c in pairs(antiga.criadas) do if c.go then s[c.go:get_address()] = true end end
    end
    return s
end end
local function apagar(go)
    pcall(function() go:call("set_DrawSelf", false) end)
end

local function posicionar(tr, p, c)
    if p.s then return end
    -- v70: a peca so e reposicionada quando a junta, a posicao ou a rotacao mudaram desde a ultima vez
    -- (antes eram 5 chamadas ao jogo por peca a cada 2 quadros, mesmo com tudo igual)
    if c then
        local lp, lr = p.lp or {}, p.lr or {}
        -- v117: a mesma lista de antes: o lugar pedido tambem e o mesmo
        if c.pos_chave and c.pos_lp == p.lp and c.pos_lr == p.lr and c.pos_pj == p.pj and p.lp and p.lr and frame - (c.pos_em or 0) < 60 then return end
        c.pos_lp, c.pos_lr, c.pos_pj = p.lp, p.lr, p.pj
        local k = string.format("%s|%s,%s,%s|%s,%s,%s,%s", tostring(p.pj), tostring(lp[1]), tostring(lp[2]), tostring(lp[3]),
            tostring(lr[1]), tostring(lr[2]), tostring(lr[3]), tostring(lr[4]))
        if c.pos_chave == k and frame - (c.pos_em or 0) < 60 then return end
        c.pos_chave, c.pos_em = k, frame
    end
    if p.pj and p.pj ~= "" then
        local atual = tr:call("get_ParentJoint")
        if atual ~= p.pj then tenta(tr, "set_ParentJoint", p.pj) end
    end
    local lp, lr = tr:call("get_LocalPosition"), tr:call("get_LocalRotation")
    if p.lp then lp.x, lp.y, lp.z = p.lp[1], p.lp[2], p.lp[3]; tr:call("set_LocalPosition", lp) end
    if p.lr then lr.x, lr.y, lr.z, lr.w = p.lr[1], p.lr[2], p.lr[3], p.lr[4]; tr:call("set_LocalRotation", lr) end
end

local function apagar_antiga()
    local a = antiga
    antiga = nil
    if not a then return end
    for _, c in pairs(a.criadas) do apagar(c.go) end
    apagar(a.go)
    pcall(function() a.go:call("set_Name", "coop_apagado") end)
end
-- troca de roupa ou renovacao: o que esta na tela fica ate o novo estar pronto. mesma = a mesma roupa outra vez (a pose continua ao vivo)
local function guardar_antiga(mesma, outra)
    if antiga then -- o novo ainda nem tinha aparecido: joga ele fora e continua com o da tela
        for _, c in pairs(criadas) do apagar(c.go) end
        if raiz_go then apagar(raiz_go); pcall(function() raiz_go:call("set_Name", "coop_apagado") end) end
        if not mesma and not antiga.pose then antiga.pose, estado = estado, {} end
        if outra then antiga.desde = os.clock() end -- escolheu outra enquanto carregava: a espera e a dela
        return
    end
    if not (raiz_go and raiz_tr and raiz_viva and objeto_vivo(raiz_go) and not clone_oculto and #pares > 0) then
        for _, c in pairs(criadas) do apagar(c.go) end
        return
    end
    antiga = { go = raiz_go, tr = raiz_tr, c = raiz_c, criadas = criadas, pares = pares, desde = os.clock() }
    if not mesma then antiga.pose, estado = estado, {} end
    pcall(function() raiz_go:call("set_Name", NOME .. "_antes") end)
end
local function montar_raiz(base, mesma)
    local giro = nil
    if raiz_go and raiz_viva and objeto_vivo(raiz_go) then pcall(function() giro = raiz_tr:call("get_Rotation") end) end
    guardar_antiga(mesma, id_peca(base) ~= base_atual)
    apagar_velhos()
    criadas, pares = {}, {}
    raiz_go, raiz_viva = criar(NOME), false
    raiz_tr = raiz_go:call("get_Transform")
    raiz_c = { go = raiz_go, mesh = por_mesh(raiz_go, base) or nil, criado_t = os.clock(), n = base.n, m = base.m }
    local mot = tenta(raiz_go, "createComponent(System.Type)", sdk.typeof("via.motion.Motion"))
    if mot then
        mot = mot:add_ref(); mot:call(".ctor()")
        local layer = sdk.create_instance("via.motion.TreeLayer")
        if layer then layer = layer:add_ref(); layer:call(".ctor"); tenta(mot, "setLayerCount", 1); tenta(mot, "setLayer", 0, layer) end
    end
    if suave then raiz_tr:call("set_Position", Vector3f.new(suave.x, suave.y, suave.z)) end
    if giro then pcall(function() raiz_tr:call("set_Rotation", giro) end) end
    if antiga then pcall(function() raiz_go:call("set_DrawSelf", false) end) end
    remapear_ate = os.clock() + 1
    base_atual = id_peca(base)
    pasta_montagem = pasta and pasta:get_address()
end

-- o novo esta inteiro? Entao ele aparece e o velho some, no mesmo quadro
local function trocar_na_tela()
    if not antiga then return end
    local agora, pronto = os.clock(), #pares > 0 and next(estado) ~= nil and raiz_c ~= nil and os.clock() - raiz_c.criado_t > 0.03
    local function ok(c) local o, r = pcall(function() return c.mesh:call("get_MeshReady") end); return not o or r ~= false end
    if pronto and raiz_c.mesh and not ok(raiz_c) then pronto = false end
    if pronto then
        for _, c in pairs(criadas) do
            if frame - (c.visto or 0) <= 30 and c.mesh and not falhou[c.n .. "|" .. c.m] and not ok(c) then pronto = false; break end
        end
    end
    if not pronto and agora - antiga.desde < 6 then return end
    if not pronto then L("o boneco novo demorou mais de 6 s: entra como esta") end
    pcall(function() raiz_go:call("set_DrawSelf", true) end)
    for _, c in pairs(criadas) do
        if frame - (c.visto or 0) <= 30 and not falhou[c.n .. "|" .. c.m] then pcall(function() c.go:call("set_DrawSelf", true) end); c.escondida = false end
    end
    apagar_antiga()
end

-- v84: peca montada antes de o jogo ler o arquivo fica presa e nunca aparece (o parceiro trocava de personagem e ficava
-- invisivel aqui). Montar de novo com o arquivo ja lido funciona na hora: tenta ate 6 vezes, a cada 15 quadros.
-- v94: tudo isto conta por tempo. Contava por quadros (a 144 FPS desistia em 1 s), e num disco lento a roupa do parceiro
-- virava a sua. Peca que demorou demais tambem ganha outras chances depois (reconferir_falhas).
local tentativas = {}
local ESPERA_PECA = 3
local function presa(c)
    if c.pronta or not c.mesh or not c.criado_t then return false end
    local ok, v = pcall(function() return c.mesh:call("get_MeshReady") end)
    local k, agora = c.n .. "|" .. c.m, os.clock()
    if not ok or v ~= false then c.pronta = true; tentativas[k] = nil; return false end
    local t = tentativas[k]
    if not t then t = { n = 0, desde = c.criado_t }; tentativas[k] = t end
    if agora - c.criado_t < 0.25 * (1 + t.n / 3) or agora - t.desde > ESPERA_PECA then return false end
    t.n = t.n + 1
    if agora - t.desde > 1.5 then lento[c.m] = true end
    L("peca ainda nao estava pronta, montando de novo: " .. c.n .. " (" .. t.n .. ")")
    return true
end
-- v57: 3 s depois de criar, confere se a malha realmente entrou; se nao, marca como falha (entra a sua no lugar)
local reconferir = {} -- chave -> { p = peca, n = vezes, em = proxima hora }
local function conferir_carregou(c, p)
    if c.conferido or not c.criado_t then return end
    local k, agora = c.n .. "|" .. c.m, os.clock()
    if agora - (tentativas[k] and tentativas[k].desde or c.criado_t) < ESPERA_PECA or agora - c.criado_t < 0.25 then return end
    c.conferido = true
    tentativas[k] = nil
    -- v59: arquivo que nao existe no seu jogo (ex.: arma de DLC que voce nao tem) fica com 0 materiais
    -- e nunca fica pronto; um arquivo que existe fica pronto em menos de meio segundo (diag 20/12)
    -- v120: a malha tambem tem de estar pronta. Um amigo com um mod de rosto manda uma malha que so ele tem, com o material normal do jogo: o
    -- material carregava, a malha nunca, e a peca era montada de novo 2 a 4 vezes por segundo a partida toda (registro de 30/12: 6157 vezes)
    local ok, mm = pcall(function()
        return c.mesh and c.mesh:call("get_MeshReady") ~= false and ((c.mesh:call("get_MaterialNum") or 0) > 0 or c.mesh:call("get_MaterialReady") == true)
    end)
    if not (ok and mm) and c.n and c.m then
        falhou[k] = true
        if p and not reconferir[k] then reconferir[k] = { p = p, n = 0, em = agora + 10 } end
        pcall(function() c.go:call("set_DrawSelf", false) end)
        L("peca nao apareceu, usando a sua no lugar: " .. c.n)
    end
end

-- v114: enquanto o personagem novo dele carrega, o jogo dele mostra o Leon por uma fracao de segundo. Aqui isso virava mais uma troca (o
-- boneco virava Leon e depois o novo). O pacote avisa (tm = 1) e o boneco fica com a roupa e a pose de antes ate vir a lista nova.
local segura = nil -- desde quando
local function so_armas(v, roupa) -- a roupa de antes com o que ele tem na mao agora
    local r = {}
    for _, p in ipairs(roupa) do if p.s and not p.pai then r[#r + 1] = p end end
    for _, p in ipairs(v) do if not p.s or p.pai then r[#r + 1] = p end end
    return r
end
-- v94: peca que nao ficou pronta a tempo: olha de novo 10, 30 e 70 s depois. Se o arquivo ja foi lido, ela volta a ser usada
local function reconferir_falhas()
    local agora = os.clock()
    for k, r in pairs(reconferir) do
        if agora >= r.em then
            if not falhou[k] then reconferir[k] = nil; return end
            r.n = r.n + 1
            r.em = agora + 10 * 2 ^ r.n
            local go = criar("coop_apagado")
            local m = go and por_mesh(go, r.p)
            if go then apagar(go) end
            local ok, pronta = pcall(function() return m:call("get_MeshReady") == true and (m:call("get_MaterialNum") or 0) > 0 end)
            if ok and pronta then
                falhou[k], reconferir[k] = nil, nil
                for ch, c in pairs(criadas) do if c.n .. "|" .. c.m == k then criadas[ch] = nil end end
                L("peca ficou pronta depois: " .. r.p.n)
            elseif r.n >= 3 then reconferir[k] = nil end
            return -- uma por vez
        end
    end
end
-- v110: chegou a hora de montar de novo alguma roupa que estreou ha pouco?
local function hora_de_renovar(v)
    if #estreias == 0 then return false end
    local agora, usa, sim = os.clock(), {}, false
    for _, p in ipairs(v) do usa[id_peca(p)] = true end
    for i = #estreias, 1, -1 do
        local e = estreias[i]
        if agora - e.em >= RENOVAR[e.i] - 0.5 and not sim or agora - e.em >= RENOVAR[e.i] - 1.5 and sim then
            if usa[e.m] then sim = true end
            e.i = e.i + 1
            if e.i > #RENOVAR or not lento[e.a] then table.remove(estreias, i) end
        end
    end
    return sim
end
local GUARDA, GUARDADAS = 90, 10
local function largar_peca(x) -- com o que esta pendurado nela (mira, laser). Se algum pedaco ainda esta na tela, espera
    for _, c in pairs(criadas) do if c.pai_tr == x.tr and not c.sumiu_em then x.sumiu_em = os.clock(); return end end
    for k, c in pairs(criadas) do if c == x or c.pai_tr == x.tr then criadas[k] = nil end end
end
local renovando = false
local sem_pose_desde, refeitos, sem_pose_go, sem_pose_raiz = nil, 0, nil, nil -- v121: corpo na tela sem nenhuma junta ligada a pose dele
local function sincronizar(v)
    if coop_montou_q and coop_montou_q == coop_quadro then sinc_ja = true; return end -- v121: outro boneco foi montado neste quadro: este espera o seguinte
    v = trocar_falhas(v)
    if base_atual and not antiga and hora_de_renovar(v) then
        cache_res, renovando = {}, true
        L("texturas do boneco renovadas")
    end
    local base = nil
    for _, p in ipairs(v) do if p.n == "body" then base = p end end
    -- v121: sem "body" na lista, o corpo e a malha de numero 00 (ou 0 e alguma coisa). Nunca a cabeca nem o cabelo: montado em cima deles, o boneco
    -- ficava de bracos abertos, com a cabeca e a arma no chao
    if not base then for _, p in ipairs(v) do if p.s and p.m:find("/ch%w+_00[%w_]*%.mesh$") then base = p; break end end end
    if not base and not (raiz_go and raiz_tr) then for _, p in ipairs(v) do if p.s and not p.m:find("/ch%w+_[1-9]%d[%w_]*%.mesh$") and not e_ac(p) then base = p; break end end end
    if not base then status = "clone: sem corpo na lista"; return end
    if raiz_c and base_atual and not antiga and sem_pose_desde and os.clock() - sem_pose_desde > 3 and os.clock() - raiz_c.criado_t > 3 and refeitos < 3 then
        refeitos, renovando = refeitos + 1, true -- v121: o corpo esta pronto e continua sem pose: monta de novo sozinho, como o Reset scripts fazia
        L("o boneco estava sem pose ha 3 s: montando de novo (" .. refeitos .. ")")
    end
    -- (teste do corpo de verdade desligado: o jogo deixa esse corpo congelado numa pasta inativa)
    if renovando or id_peca(base) ~= base_atual or not raiz_tr or (raiz_c and presa(raiz_c)) then
        coop_montou_q = coop_quadro -- v121: depois de uma troca de area os 3 eram criados no mesmo quadro
        montar_raiz(base, id_peca(base) == base_atual and not (antiga and antiga.pose))
        renovando = false
    end
    if raiz_c then raiz_c.tr = raiz_tr; aplicar_bits(raiz_c, base); aplicar_arma(raiz_c, base); conferir_carregou(raiz_c, base) end
    local por_n = {}
    for _, p in ipairs(v) do
        local ks = p ~= base and chaves_da_peca(p)
        if ks and not falhou[ks.falha] then
            local chave = ks.id
            local c = criadas[chave]
            if c and (c.sumiu_em and not coop_peca_viva(c.go) or presa(c)) then apagar(c.go); criadas[chave] = nil; c = nil end
            -- acessorio (lanterna, oculos) que estreou: so ele e montado de novo, uma vez, com a textura ja lida
            local velha = nil
            if c and c.renovar_em and not antiga and os.clock() >= c.renovar_em then
                velha, c = c, nil
                cache_res[p.m], cache_res[p.mt or p.m:gsub("%.mesh$", ".mdf2")] = nil, nil
            end
            if not c then
                local go = criar(NOME .. "_" .. p.n)
                local mesh = go and por_mesh(go, p)
                if mesh then
                    local tr = go:call("get_Transform")
                    tenta(tr, "set_Parent", raiz_tr)
                    if p.s then tenta(tr, "set_SameJointsConstraint", true) end
                    c = { go = go, tr = tr, mesh = mesh, criado_t = os.clock(), n = p.n, m = p.m }
                    criadas[chave] = c
                    if antiga then pcall(function() go:call("set_DrawSelf", false) end) end -- aparece junto com o corpo novo
                    if e_ac(p) and not p.pai and not estreou[id_peca(p)] then estreou[id_peca(p)] = true; c.renovar_em = os.clock() + 4 end
                    if velha then
                        local okm, r = pcall(function() return mesh:call("get_MeshReady") end)
                        if okm and r == false then
                            apagar(go); c = velha; criadas[chave] = c
                            c.vezes_ren = (c.vezes_ren or 0) + 1
                            c.renovar_em = c.vezes_ren < 3 and os.clock() + 1 or nil
                        else apagar(velha.go) end
                    end
                    if not velha then L("peca nova " .. p.n) end
                elseif velha then c = velha; c.renovar_em = nil; criadas[chave] = c
                end
            end
            if c then
                -- v57: peca de dentro da arma (mira laser etc.) fica presa na copia da arma
                local pai_tr = p.pai and por_n[p.pai] and por_n[p.pai].tr or raiz_tr
                if c.pai_tr ~= pai_tr then tenta(c.tr, "set_Parent", pai_tr); c.pai_tr = pai_tr; c.pos_chave = nil end
                c.visto = frame; posicionar(c.tr, p, c); aplicar_bits(c, p); aplicar_arma(c, p); conferir_carregou(c, p)
                por_n[p.n] = c
            end
        end
    end
    -- some com a peca so se ela faltou por mais de meio segundo (evita piscar)
    -- v119: a arma guardada fica pronta para voltar na hora, mas so por GUARDA segundos e ate GUARDADAS pecas; depois o jogo a apaga
    local n, guardadas, velha = 1, 0, nil
    for chave, c in pairs(criadas) do
        if frame - (c.visto or 0) > 30 then
            if not c.escondida then pcall(function() c.go:call("set_DrawSelf", false) end); c.escondida = true end
            c.sumiu_em = c.sumiu_em or os.clock()
            guardadas = guardadas + 1
            if not velha or c.sumiu_em < velha.sumiu_em then velha = c end
        else
            c.sumiu_em = nil
            if c.escondida then if not antiga then pcall(function() c.go:call("set_DrawSelf", true) end) end; c.escondida = false end
            n = n + 1
        end
    end
    if velha and not antiga and (guardadas > GUARDADAS or os.clock() - velha.sumiu_em > GUARDA) then largar_peca(velha) end
    status = "clone: " .. n .. " pecas"
    trocar_na_tela()
end
-- v92: peca do boneco que esta na tela agora (a arma na mao dele), para o clarao do tiro
coop_bonecos = coop_bonecos or {}
-- v107: o corpo dele, ou nil se nao esta montado ou o jogo ja apagou. Som, clarao e tranco pedidos num corpo apagado podem fechar o jogo
local tr_visto = nil -- a peca Transform do boneco, depois de vista viva
local na_cena, na_cena_go, na_cena_em = false, nil, -10 -- segunda conferencia, de tempos em tempos: o jogo ainda acha ele pelo nome?
local function corpo_vivo()
    if not raiz_go or (raiz_viva and not objeto_vivo(raiz_go)) then return nil end
    if objeto_vivo(raiz_tr) then tr_visto = raiz_tr elseif tr_visto == raiz_tr then return nil end
    if na_cena_go ~= raiz_go or os.clock() - na_cena_em > (na_cena and 2 or 0.25) then
        na_cena_go, na_cena_em, na_cena = raiz_go, os.clock(), false
        pcall(function()
            local cena = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
            na_cena = cena:call("findGameObject(System.String)", NOME) ~= nil
        end)
    end
    return na_cena and raiz_go or nil
end
coop_bonecos[SLOT] = {
    peca = function(nome)
        if clone_oculto or not corpo_vivo() then return nil end
        for _, c in pairs(criadas) do if c.n == nome and not c.escondida and c.go then return c.go end end
    end,
    go = corpo_vivo, -- o corpo dele (nil = ainda nao montado)
    visivel = function() return raiz_go ~= nil and not clone_oculto end,
    -- v105: ele trocou de personagem (o coop_troca chama): nada do que falhou antes vale para o corpo novo
    trocou = function() falhou, tentativas, reconferir = {}, {}, {} end,
}
-- o seu numero mudou, ou este lugar agora e de outra pessoa: some com o boneco e esquece tudo dele
local function largar()
    apagar_antiga()
    for _, c in pairs(criadas) do apagar(c.go) end
    if raiz_go then apagar(raiz_go) end
    raiz_go, raiz_tr, pares, criadas, base_atual, raiz_c, raiz_viva = nil, nil, {}, {}, nil, nil, false
    visual_remoto, pose_remota, estado, clone_oculto, segura = nil, nil, {}, false, nil
    alvo, suave, vel, alvo_t, alvo_chegou, seq_clone, visto_clone = nil, nil, nil, nil, nil, nil, nil
end
coop_ao_trocar_jogador = coop_ao_trocar_jogador or {}
coop_ao_trocar_jogador[#coop_ao_trocar_jogador + 1] = function(k) if k == SLOT then largar() end end
re.on_frame(function()
    frame = frame + 1
    if SLOT == coop_eu_slot then return end
    -- v117: lugar vazio (ninguem com este numero e nenhum boneco montado): nada a fazer neste quadro
    if not raiz_go and not alvo and not visto_clone and not antiga and frame % 60 ~= 1 then
        local J = coop_jogador and coop_jogador(SLOT)
        if J and not J.r then status = "clone: sem dados do parceiro"; return end
    end
    local ok, e = pcall(function()
        local corpo, tr_dele, pasta_dele = coop_eu_corpo(true) -- v120: lido uma vez por quadro para todos os bonecos
        if not corpo then
            -- carregando: o jogo apaga o boneco junto com a area. Esquece as juntas ja, para a pose nao escrever em objeto apagado
            raiz_go, raiz_tr, pares, criadas, base_atual, raiz_c, tr_fonte = nil, nil, {}, {}, nil, nil, nil
            antiga = nil
            return
        end
        -- o jogo apagou o boneco (area recarregada na mesma pasta): esquece antes de mexer nele
        if raiz_go and raiz_viva and not objeto_vivo(raiz_go) then
            raiz_go, raiz_tr, pares, criadas, base_atual, raiz_c, raiz_viva = nil, nil, {}, {}, nil, nil, false
            antiga = nil; L("o boneco foi embora com a area, remontando")
        elseif raiz_go then raiz_viva = objeto_vivo(raiz_go) end
        tr_fonte, pasta = tr_dele, pasta_dele
        -- mudou de area: o jogo pode ter apagado a copia junto com a area antiga, entao esquece tudo
        if raiz_tr and pasta and pasta:get_address() ~= pasta_montagem then
            raiz_go, raiz_tr, pares, criadas, base_atual = nil, nil, {}, {}, nil
            antiga = nil; L("area mudou, remontando")
        end

        -- v74: pega o pacote novo no mesmo quadro em que ele chega (antes a cada 2 quadros) e calcula a velocidade
        -- do parceiro, para o boneco andar um pouco a frente e compensar o tempo que o pacote leva para chegar.
        do
            local J = coop_jogador and coop_jogador(SLOT)
            if coop_outros then coop_outros() end -- garante a leitura deste quadro
            local r = J and J.r
            local seq_agora = J and J.seq
            if r and r.x and seq_agora ~= seq_clone then
                seq_clone = seq_agora
                local novo = { x = r.x, y = r.y, z = r.z }
                if alvo and alvo_t and type(r.t) == "number" and r.t > alvo_t and r.t - alvo_t < 0.5 then
                    local dt = r.t - alvo_t
                    local vx, vy, vz = (novo.x - alvo.x) / dt, (novo.y - alvo.y) / dt, (novo.z - alvo.z) / dt
                    if vx * vx + vy * vy + vz * vz > 15 * 15 then
                        vel = { x = 0, y = 0, z = 0 } -- pulo de lugar (porta, teleporte): sem previsao
                    else
                        vel = vel or { x = 0, y = 0, z = 0 }
                        vel.x, vel.y, vel.z = vel.x * 0.4 + vx * 0.6, vel.y * 0.4 + vy * 0.6, vel.z * 0.4 + vz * 0.6
                    end
                else
                    vel = { x = 0, y = 0, z = 0 }
                end
                alvo, alvo_t, alvo_chegou = novo, type(r.t) == "number" and r.t or nil, J.chegou
                if type(r.jn) == "string" and type(r.jk) == "string" then guardar_nomes(r.jk, r.jn) end
                if r.tm == 1 and visual_remoto and raiz_tr then segura = segura or os.clock()
                elseif segura and r.tm ~= 1 and (r.v and #r.v > 0 or os.clock() - segura > 4) then segura = nil end
                local preso = segura ~= nil and os.clock() - segura < 4
                if preso and pose_remota then pose_remota.r = r.r
                elseif r.jr and r.jp then
                    pose_remota = r
                    if r.jk ~= jk_mapa and #pares > 0 then if antiga and not antiga.pose then antiga.pose = estado end; pares, estado = {}, {}; mapear() end -- ele trocou de corpo: a ordem das juntas e outra
                end
                if r.v and #r.v > 0 then visual_remoto = preso and so_armas(r.v, visual_remoto) or r.v; sinc_ja = true end
                if r.t and r.t ~= ultimo_t_clone then ultimo_t_clone, visto_clone = r.t, os.clock() end
            end
        end
        if frame % 60 == 1 then
            pcall(function()
                local pj = json.load_file("coop/ping.json")
                local v = pj and type(pj.j) == "table" and pj.j[SLOT]
                ping_ms = type(v) == "number" and v > 0 and math.min(v, 400) or 0
            end)
        end
        if not alvo then status = "clone: sem dados do parceiro"; return end
        -- v40: parceiro sem mandar nada ha 3 s (desconectou ou arquivo velho): esconde o boneco dele
        local parado = not visto_clone or os.clock() - visto_clone > 3
        -- v115: opcao do F10 > Jogo: durante a cutscene so o seu personagem aparece. Volta sozinho assim que a cena acaba, seja como for
        local na_cutscene = coop_esconder_parceiros ~= nil and coop_esconder_parceiros() == true
        if parado or na_cutscene then
            if not clone_oculto then
                apagar_antiga()
                for _, c in pairs(criadas) do pcall(function() c.go:call("set_DrawSelf", false) end); c.escondida = true end
                if raiz_go then pcall(function() raiz_go:call("set_DrawSelf", false) end) end
                clone_oculto = true
            end
            status = parado and "clone: escondido (parceiro sem dados)" or "clone: escondido (cutscene)"
            return
        elseif clone_oculto then
            if raiz_go then pcall(function() raiz_go:call("set_DrawSelf", true) end) end
            clone_oculto = false
        end
        -- v74: suavizacao pelo tempo (igual em 30, 60 ou 144 fps) e mais rapida, mirando a posicao prevista:
        -- ultima posicao + velocidade x (tempo desde que o pacote chegou + metade do ping), no maximo 0,1 s a frente
        local agora = os.clock()
        local dtq = math.min(math.max(agora - (relogio_clone or agora), 0), 0.1)
        relogio_clone = agora
        clone_dt = dtq
        local px, py, pz = alvo.x, alvo.y, alvo.z
        if vel and coop_previsao ~= false then
            local adiante = math.min(math.max(agora - (alvo_chegou or agora), 0) + (ping_ms or 0) / 2000, 0.1)
            px, py, pz = px + vel.x * adiante, py + vel.y * adiante * 0.5, pz + vel.z * adiante
        end
        if not suave then suave = { x = px, y = py, z = pz } end
        local ddx, ddy, ddz = px - suave.x, py - suave.y, pz - suave.z
        if ddx * ddx + ddy * ddy + ddz * ddz > 9 then
            suave.x, suave.y, suave.z = px, py, pz -- mais de 3 m de diferenca (porta, teleporte): vai direto
        else
            local a = dtq > 0 and (1 - math.exp(-dtq * 22)) or 0.3
            suave.x, suave.y, suave.z = suave.x + ddx * a, suave.y + ddy * a, suave.z + ddz * a
        end

        -- parceiro com versao antiga nao manda as pecas: usa as suas
        local v = visual_remoto
        -- v43: roupa diferente da sua pode nao estar carregada no seu jogo e o boneco fica invisivel;
        -- com a opcao do F10 ligada, o parceiro aparece com as suas pecas
        if (frame + SLOT) % 2 == 0 or sinc_ja then
            sinc_ja = false -- cada boneco no seu quadro
            -- v53: a lista das suas pecas vem pronta do posicao.lua (antes percorria o corpo todo a cada 2 quadros)
            -- v57: o padrao agora e a roupa e as armas DO PARCEIRO; a opcao do F10 so liga se der problema.
            if not v then
                v = coop_meu_visual or (pecas_visiveis and pecas_visiveis(tr_fonte)) or v
            elseif coop_roupa_minha == true and coop_meu_visual then
                -- v58: a opcao troca so a ROUPA pela sua; as armas continuam as que ele esta usando
                local mix = {}
                for _, p in ipairs(coop_meu_visual) do if not (p.n:find("^wp") or p.pai) then mix[#mix + 1] = p end end
                for _, p in ipairs(v) do if p.n:find("^wp") or p.pai then mix[#mix + 1] = p end end
                v = mix
            end
            if v then sincronizar(v) end
            reconferir_falhas()
        end
        if not raiz_tr then return end
        if #pares == 0 and (frame % 30 == 0 or os.clock() < remapear_ate or sem_pose_desde and frame % 4 == 0) then mapear() end
        -- v121: sem pose (os nomes das juntas dele ainda nao chegaram, ou a malha ainda nao foi lida), o boneco espera escondido, ate 6 s, em vez
        -- de aparecer de bracos abertos. Na troca de roupa o de antes continua na tela (antiga) e nada disto vale
        if sem_pose_raiz ~= raiz_go then sem_pose_raiz, sem_pose_desde = raiz_go, nil end -- corpo novo: conta de novo
        if #pares == 0 and not antiga then
            sem_pose_desde = sem_pose_desde or os.clock()
            if os.clock() - sem_pose_desde < 6 then
                sem_pose_go = raiz_go
                pcall(function() raiz_go:call("set_DrawSelf", false) end)
                for _, c in pairs(criadas) do pcall(function() c.go:call("set_DrawSelf", false) end); c.escondida = true end
            end
        elseif sem_pose_desde then
            sem_pose_desde = nil
            if #pares > 0 then refeitos = 0 end
        end
        if sem_pose_go and (not sem_pose_desde or os.clock() - sem_pose_desde >= 6) then
            if sem_pose_go == raiz_go and not antiga then pcall(function() raiz_go:call("set_DrawSelf", true) end); sinc_ja = true end
            sem_pose_go = nil
        end

        raiz_tr:call("set_Position", Vector3f.new(suave.x, suave.y, suave.z))
        if antiga then
            antiga.tr:call("set_Position", Vector3f.new(suave.x, suave.y, suave.z))
            if pose_remota and pose_remota.r then
                local a = pose_remota.r
                antiga.tr:call("set_Rotation", nlerp(antiga.tr:call("get_Rotation"), a[1], a[2], a[3], a[4], 0.28))
            end
        end
        if pose_remota and pose_remota.r then
            local a = pose_remota.r
            local tr_rot = (clone_dt or 0) > 0 and (1 - math.exp(-clone_dt * 20)) or 0.28
            raiz_tr:call("set_Rotation", nlerp(raiz_tr:call("get_Rotation"), a[1], a[2], a[3], a[4], tr_rot))
        else
            raiz_tr:call("set_Rotation", tr_fonte:call("get_Rotation"))
        end
    end)
    if not ok then status = "clone erro: " .. tostring(e) end
    if not coop_hud_limpo and visto_clone then draw.text("P" .. SLOT .. " " .. status .. "  juntas=" .. #pares .. (visual_remoto and "  (pecas do parceiro)" or "  (suas pecas)"), 420, 20 + SLOT * 18, 0xFF00FF00) end
end)

-- A pose fica guardada aqui (o jogo zera as juntas da copia todo quadro,
-- por isso a suavizacao parte do que guardamos, nao do que esta na junta).
-- estado[k] = {x,y,z,w, px,py,pz}
local ultimo_quadro_pose = -1
local q_tmp, v_tmp = nil, nil
-- v70: guarda os metodos da junta uma vez so. Chamar pelo nome ("set_LocalRotation") faz o
-- REFramework procurar o metodo de novo em cada chamada, e aqui sao centenas por quadro.
-- Se der erro na primeira vez, volta para o jeito antigo.
local J_setRot, J_setPos, J_getRot, J_getPos = nil, nil, nil, nil
pcall(function()
    local tj = sdk.find_type_definition("via.Joint")
    J_setRot, J_setPos = tj:get_method("set_LocalRotation"), tj:get_method("set_LocalPosition")
    J_getRot, J_getPos = tj:get_method("get_LocalRotation"), tj:get_method("get_LocalPosition")
end)
if not (J_setRot and J_setPos and J_getRot and J_getPos) then J_setRot, J_setPos, J_getRot, J_getPos = nil, nil, nil, nil end
local metodos_ok = nil -- nil = ainda nao testou, true = funciona, false = usa o jeito antigo

local function avancar_pose()
    local pr = pose_remota
    if not pr then return end
    -- v74: pelo tempo e um pouco mais rapido (0,3 por quadro antes; agora ~0,4 a 60 fps)
    local agora = os.clock()
    local dt = math.min(math.max(agora - (relogio_pose or agora), 0), 0.1)
    relogio_pose = agora
    local t = dt > 0 and (1 - math.exp(-dt * 32)) or 0.35
    for _, p in ipairs(pares) do
        local k = p[3]
        local x, y, z, w = pr.jr[k*4-3], pr.jr[k*4-2], pr.jr[k*4-1], pr.jr[k*4]
        if x then
            local s = estado[k]
            if not s then
                s = { x = x, y = y, z = z, w = w, px = pr.jp[k*3-2], py = pr.jp[k*3-1], pz = pr.jp[k*3] }
                estado[k] = s
            else
                nlerp(s, x, y, z, w, t)
                s.px = s.px + (pr.jp[k*3-2] - s.px) * t
                s.py = s.py + (pr.jp[k*3-1] - s.py) * t
                s.pz = s.pz + (pr.jp[k*3] - s.pz) * t
            end
        end
    end
end

-- v112: mais leve. Quase toda junta so gira: a posicao e a de fabrica, que o jogo ja repoe na copia. Escrever essas posicoes de novo era
-- metade do trabalho da pose. Agora so vao as que sairam do lugar. Conferido na hora: nas primeiras vezes le todas, depois uma por vez;
-- se uma delas nao estiver no lugar de fabrica, volta a escrever todas.
local J_getBase = nil
pcall(function() J_getBase = sdk.find_type_definition("via.Joint"):get_method("get_BaseLocalPosition") end)
local pular_pos, conferidas, vez_conf = J_getBase ~= nil, 0, 0
local function no_lugar(p, s) -- a posicao pedida e a de fabrica e a junta ja esta nela?
    local b = p[4]
    if b == nil then
        local v = J_getBase:call(p[2])
        b = { v.x, v.y, v.z }; p[4] = b
    end
    local fora = math.abs(s.px - b[1]) > 0.0011 or math.abs(s.py - b[2]) > 0.0011 or math.abs(s.pz - b[3]) > 0.0011
    if fora then p[5] = true; return false end
    if p[5] then p[5] = nil; return false end -- acabou de voltar: escreve uma ultima vez
    return true
end
local function conferir_lugar(p)
    local v, b = J_getPos:call(p[2]), p[4]
    if math.abs(v.x - b[1]) + math.abs(v.y - b[2]) + math.abs(v.z - b[3]) > 0.004 then
        pular_pos = false
        L("posicao de fabrica nao fica na junta: volta a escrever todas")
    end
end
-- v118 desempenho: a pose e escrita duas vezes por quadro (antes do LateUpdate e antes do desenho) e a segunda quase sempre repete a primeira.
-- Com cada amigo a mais sao 60 escritas a mais por quadro. Aqui o script confere se a primeira ainda esta la na hora do desenho: junta por
-- junta, 3 voltas inteiras sem nenhuma diferenca. So entao a segunda deixa de repetir, e continua conferindo 4 juntas em todo quadro.
-- Uma diferenca que seja: escreve tudo na hora, como antes, e fica assim por 10 s. Na terceira vez, fica assim ate reiniciar os scripts.
local uma_vez = { certas = 0, vez = 0, sim = false, saiu = 0, desde = -100, pares = nil }
coop_pose_info = coop_pose_info or {}; coop_pose_info[SLOT] = uma_vez -- so para o medidor ler
local primeira = false -- a pose deste quadro ja entrou na primeira vez
local function mexido() return coop_boneco_mexido ~= nil and coop_boneco_mexido(SLOT) end -- o tranco do tiro gira juntas depois da pose
local function ja_esta_la() -- true: a segunda escrita nao mudaria nada
    local u, n = uma_vez, #pares
    if u.pares ~= pares then u.pares, u.certas, u.sim = pares, 0, false end -- corpo novo: confere de novo
    if u.saiu >= 3 or not pose_remota or mexido() or os.clock() - u.desde < 10 then return false end
    for _ = 1, math.min(n, u.sim and 4 or 10) do
        u.vez = u.vez % n + 1
        local p = pares[u.vez]
        local s = estado[p[3]]
        if not s then u.certas, u.sim = 0, false; return false end
        local q = J_getRot:call(p[2])
        local d = q.x * s.x + q.y * s.y + q.z * s.z + q.w * s.w
        if d * d < 0.999999 * (q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w) * (s.x * s.x + s.y * s.y + s.z * s.z + s.w * s.w) then -- uns 0,1 grau
            if u.sim then u.saiu = u.saiu + 1; L("a pose nao ficou ate o desenho: volta a escrever as duas vezes (" .. u.saiu .. ")") end
            u.certas, u.sim, u.desde = 0, false, os.clock()
            return false
        end
        if p[5] then -- junta fora do lugar de fabrica (quadril): a posicao tambem tem de estar la
            local v = J_getPos:call(p[2])
            if math.abs(v.x - s.px) + math.abs(v.y - s.py) + math.abs(v.z - s.pz) > 0.0005 then
                if u.sim then u.saiu = u.saiu + 1 end
                u.certas, u.sim, u.desde = 0, false, os.clock()
                return false
            end
        end
        u.certas = u.certas + 1
    end
    if not u.sim and u.certas >= n * 3 then u.sim = true; L("pose do boneco: basta escrever uma vez por quadro") end
    return u.sim
end
local function copiar_pose_rapido()
    vez_conf = vez_conf + 1
    if conferidas < 20 then conferidas = conferidas + 1 end
    for i, p in ipairs(pares) do
        local s = pose_remota and estado[p[3]]
        local j = p[2]
        if s then
            if not q_tmp then q_tmp, v_tmp = J_getRot:call(j), J_getPos:call(j) end
            local q, v = q_tmp, v_tmp
            q.x, q.y, q.z, q.w = s.x, s.y, s.z, s.w
            J_setRot:call(j, q)
            local pula = pular_pos and no_lugar(p, s)
            if pula and (conferidas < 20 or i == vez_conf % #pares + 1) then conferir_lugar(p); pula = pular_pos end
            if not pula then
                v.x, v.y, v.z = s.px, s.py, s.pz
                J_setPos:call(j, v)
            end
        elseif p[1] then
            J_setRot:call(j, J_getRot:call(p[1]))
            J_setPos:call(j, J_getPos:call(p[1]))
        end
    end
end

local function pose_da_antiga() -- o que esta na tela enquanto o novo carrega: a pose de agora, ou parado na ultima se a roupa mudou
    if not objeto_vivo(antiga.go) then antiga = nil; return end
    local de = antiga.pose or estado
    local qa, va = nil, nil
    for _, p in ipairs(antiga.pares) do
        local s = de[p[3]]
        if s then
            if not qa then qa, va = p[2]:call("get_LocalRotation"), p[2]:call("get_LocalPosition") end
            qa.x, qa.y, qa.z, qa.w = s.x, s.y, s.z, s.w
            p[2]:call("set_LocalRotation", qa)
            va.x, va.y, va.z = s.px, s.py, s.pz
            p[2]:call("set_LocalPosition", va)
        end
    end
end
local function copiar_pose(segunda)
    local tem_primeira = segunda and primeira
    primeira = false
    if antiga then pcall(pose_da_antiga) end
    if #pares == 0 then return end
    if not (raiz_go and objeto_vivo(raiz_go)) then pares = {}; return end -- a area foi embora neste quadro
    pcall(function()
        if pose_remota and ultimo_quadro_pose ~= frame then
            ultimo_quadro_pose = frame
            avancar_pose()
            tem_primeira = false
        end
        if clone_oculto then return end -- v117: escondido (cutscene, sem dados): a pose segue em dia aqui, sem escrever as juntas
        -- v70: jeito rapido (metodos guardados); se falhar uma vez, fica no jeito antigo
        if J_setRot and metodos_ok ~= false then
            if tem_primeira and pular_pos then
                local okc, la = pcall(ja_esta_la)
                if okc and la then return end
                if not okc then uma_vez.saiu = 3 end
            end
            local okr, er = pcall(copiar_pose_rapido)
            if not okr and pular_pos then pular_pos = false; okr, er = pcall(copiar_pose_rapido) end
            if okr then metodos_ok, primeira = true, not segunda; return end
            metodos_ok = false
            L("pose rapida falhou, voltando ao jeito antigo: " .. tostring(er))
        end
        for _, p in ipairs(pares) do
            local s = pose_remota and estado[p[3]]
            if s then
                -- v53: reaproveita o mesmo valor de rotacao e posicao para todas as juntas
                -- (antes lia cada junta so para ter onde escrever: metade das chamadas ao jogo)
                if not q_tmp then q_tmp, v_tmp = p[2]:call("get_LocalRotation"), p[2]:call("get_LocalPosition") end
                local q, v = q_tmp, v_tmp
                q.x, q.y, q.z, q.w = s.x, s.y, s.z, s.w
                p[2]:call("set_LocalRotation", q)
                v.x, v.y, v.z = s.px, s.py, s.pz
                p[2]:call("set_LocalPosition", v)
            elseif p[1] then
                p[2]:call("set_LocalRotation", p[1]:call("get_LocalRotation"))
                p[2]:call("set_LocalPosition", p[1]:call("get_LocalPosition"))
            end
        end
    end)
end
-- a menos de 60 m a pose entra duas vezes por quadro (a primeira serve a arma e ao som na mao dele); de longe basta a do desenho
re.on_pre_application_entry("LateUpdateBehavior", function()
    if suave and tr_fonte then
        local J = coop_jogador and coop_jogador(SLOT)
        if J and J.dist and J.dist > 60 then return end
    end
    copiar_pose()
end)
re.on_pre_application_entry("PrepareRendering", function() copiar_pose(true) end)

-- v80: save carregado (o posicao.lua chama uns 2 s depois): esquece o que era da partida anterior,
-- como o Reset scripts fazia. Opcoes e escolhas do menu ficam.
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    suave, vel, alvo, alvo_t, alvo_chegou, seq_clone = nil, nil, nil, nil, nil, nil
    estado, ultimo_quadro_pose, falhou = {}, -1, {}
    tentativas, reconferir, segura = {}, {}, nil
    -- v114: a sua troca de personagem nao desmonta mais o boneco do parceiro (era um dos motivos de ele piscar); a dele e conferida pela lista
end
