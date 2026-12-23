-- Passo 5: segundo Leon no lugar do parceiro, com as pecas (roupa, cabelo, arma) e a pose que ele manda.
local status = "clone: aguardando"
local raiz_go, raiz_tr, pares = nil, nil, {}
local tr_fonte, pasta = nil, nil
local alvo, suave, pose_remota, visual_remoto = nil, nil, nil, nil
local assinatura, frame, ultimo_monte = nil, 0, -1000
local cache_res = {}
-- v74: previsao do movimento (velocidade do parceiro) e relogios da suavizacao por tempo
local seq_clone, alvo_t, alvo_chegou, vel, ping_ms, relogio_clone, relogio_pose = nil, nil, nil, nil, 0, nil, nil
-- correcao auditoria: pecas invalidas do pacote sao puladas; contador para o aviso (1 a cada 5 s no maximo)
local invalidas, invalidas_em, invalida_ex = 0, -10000, nil

local function L(m) log.info("[coop_clone] " .. m) end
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

-- correcao auditoria: true quando a tabela ja tem max entradas (limite dos caches que o parceiro enche)
local function cheia(t, max)
    local n = 0
    for _ in pairs(t) do n = n + 1; if n >= max then return true end end
    return false
end

-- correcao auditoria: caminho de arquivo vindo do parceiro: so caminho relativo do jogo,
-- sem "..", sem barra dupla, sem barra invertida, sem caractere de controle e no maximo 520 caracteres
local function caminho_ok(s)
    if type(s) ~= "string" or #s == 0 or #s > 520 then return false end
    if s:find("[%c\\]") or s:find("//") or s:find("%.%.") then return false end
    if s:sub(1, 1) == "/" or s:match("^[A-Za-z]:") then return false end
    return true
end

-- correcao auditoria: peca do pacote do parceiro: so entra com nome e caminho validos.
-- O nome leva "/" nas pecas dentro da arma (posicao.lua monta "wp4000/mira"), por isso nao e so %w;
-- fica solto (qualquer caractere sem controle, ate 128) porque so vira nome de objeto e chave de tabela.
local function peca_ok(p)
    if type(p) ~= "table" then return false end
    if type(p.n) ~= "string" or #p.n == 0 or #p.n > 128 or p.n:find("[%c]") then return false end
    if not caminho_ok(p.m) then return false end
    if p.mt ~= nil and not caminho_ok(p.mt) then return false end
    -- posicao e rotacao: so numeros (viram campo de Vector3f no posicionar; valor torto derrubava o quadro)
    if p.lp ~= nil then
        if type(p.lp) ~= "table" then return false end
        for i = 1, 3 do if type(p.lp[i]) ~= "number" then return false end end
    end
    if p.lr ~= nil then
        if type(p.lr) ~= "table" then return false end
        for i = 1, 4 do if type(p.lr[i]) ~= "number" then return false end end
    end
    return true
end

-- carrega um arquivo do jogo (mesh ou material) pelo caminho
local function recurso(caminho, tipo)
    if not caminho then return nil end
    if cache_res[caminho] then return cache_res[caminho] end
    -- correcao auditoria: no maximo 256 arquivos em cache (o caminho vem do parceiro; nao deixa crescer sem fim)
    if cheia(cache_res, 256) then return nil end
    local ok, h = pcall(function()
        local r = sdk.create_resource(tipo, caminho)
        if not r then return nil end
        r = r:add_ref()
        local hh = r:create_holder(tipo .. "Holder")
        return hh and hh:add_ref()
    end)
    if ok and h then cache_res[caminho] = h; return h end
    L("nao carregou " .. tostring(caminho) .. " " .. tostring(h))
    return nil
end

local mk_fld = sdk.find_type_definition("via.GameObject"):get_method("create(System.String, via.Folder)")
local function criar(nome)
    local go = mk_fld:call(nil, nome, pasta)
    if not go then return nil end
    go = go:add_ref(); go:call(".ctor")
    return go
end

-- v57: peca do parceiro que nao carrega no seu jogo fica marcada aqui; no lugar dela entra a sua peca do mesmo tipo
local falhou = {}
-- correcao auditoria: falhou limitado a 256 chaves (chave = nome+arquivo do parceiro); cheia as antigas continuam valendo
local function marca_falhou(chv)
    if not falhou[chv] and not cheia(falhou, 256) then falhou[chv] = true end
end
local function por_mesh(go, p)
    local m = tenta(go, "createComponent(System.Type)", sdk.typeof("via.render.Mesh"))
    if not m then return false end
    m = m:add_ref(); m:call(".ctor()")
    local h = recurso(p.m, "via.render.MeshResource")
    if not h then marca_falhou(p.n .. "|" .. p.m); pcall(function() go:call("set_DrawSelf", false) end); return false end
    tenta(m, "setMesh", h)
    local mt = recurso(p.mt or p.m:gsub("%.mesh$", ".mdf2"), "via.render.MeshMaterialResource")
    if mt then tenta(m, "set_Material", mt) end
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
        -- correcao auditoria: as strings vem do parceiro; o posicao.lua manda no maximo 64 (mesmo limite aqui)
        local n = math.min(math.max(#pe, #velho_pe), 64)
        for i = 1, n do c.mesh:call("setPartsEnable", i - 1, pe:sub(i, i) ~= "0") end
        n = math.min(math.max(#me, #velho_me), 64)
        for i = 1, n do c.mesh:call("setMaterialsEnable", i - 1, me:sub(i, i) ~= "0") end
    end)
    c.pe, c.me, c.bits_em, c.bits_vezes = pe, me, os.clock(), (c.bits_vezes or 0) + 1
end

-- troca as pecas do parceiro que nao carregaram pelas suas do mesmo tipo (ou tira, se voce nao tem)
local function trocar_falhas(v)
    local tem = false
    for _, p in ipairs(v) do if falhou[p.n .. "|" .. p.m] then tem = true; break end end
    if not tem then return v end
    local meus = {}
    for _, p in ipairs(coop_meu_visual or {}) do meus[p.n] = p end
    local r = {}
    for _, p in ipairs(v) do
        if falhou[p.n .. "|" .. p.m] then
            local q = meus[p.n]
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
        local velho = cena and cena:call("findGameObject(System.String)", "coop_parceiro")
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
local raiz_c, teste_visual = nil, nil
local base_atual = nil
local pasta_montagem = nil
local estado = {} -- a pose suavizada (veja la embaixo)

local function apagar(go)
    pcall(function() go:call("set_DrawSelf", false) end)
end

local function posicionar(tr, p, c)
    if p.s then return end
    -- v70: a peca so e reposicionada quando a junta, a posicao ou a rotacao mudaram desde a ultima vez
    -- (antes eram 5 chamadas ao jogo por peca a cada 2 quadros, mesmo com tudo igual)
    if c then
        local lp, lr = p.lp or {}, p.lr or {}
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

local function montar_raiz(base)
    apagar_velhos()
    for _, c in pairs(criadas) do apagar(c.go) end
    criadas, pares = {}, {}
    raiz_go = criar("coop_parceiro")
    raiz_tr = raiz_go:call("get_Transform")
    raiz_c = { go = raiz_go, mesh = por_mesh(raiz_go, base) or nil, criado_t = os.clock(), n = base.n, m = base.m }
    local mot = tenta(raiz_go, "createComponent(System.Type)", sdk.typeof("via.motion.Motion"))
    if mot then
        mot = mot:add_ref(); mot:call(".ctor()")
        local layer = sdk.create_instance("via.motion.TreeLayer")
        if layer then layer = layer:add_ref(); layer:call(".ctor"); tenta(mot, "setLayerCount", 1); tenta(mot, "setLayer", 0, layer) end
    end
    if suave then raiz_tr:call("set_Position", Vector3f.new(suave.x, suave.y, suave.z)) end
    base_atual = base.m
    pasta_montagem = pasta and pasta:get_address()
end

-- Corpo de verdade: o proprio jogo monta um segundo Leon (com colisao, dano etc.).
-- Ele vem sem roupa/cabeca; as pecas do parceiro sao penduradas nele.
local pedido_corpo_em = nil
local function procurar_corpo_real()
    local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
    local meu = cm:call("getPlayerContextRef"):call("get_BodyGameObject")
    local scene = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
    local p2 = scene:call("findGameObject(System.String)", "Player 2")
    if p2 then return p2 end
    local comps = scene:call("findComponents(System.Type)", sdk.typeof("via.motion.Motion"))
    for _, c in ipairs(comps and comps:get_elements() or {}) do
        local go = c:call("get_GameObject")
        if go and go:call("get_Name") == "ch0a0z0_body" and go:get_address() ~= meu:get_address() then return go end
    end
    return nil
end

local function usar_corpo_real()
    local go = procurar_corpo_real()
    if not go then
        if not pedido_corpo_em or frame - pedido_corpo_em > 600 then
            local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
            local id = cm:call("getPlayerContextRef"):call("get_SpawnerID")
            local novo = id:call("MemberwiseClone") or id
            pcall(function() novo:set_field("_Index", (id:get_field("_Index") or 0) + 777) end)
            pcall(function() cm:call("requestCreateBody(chainsaw.ContextID, chainsaw.CharacterKindID, chainsaw.CharacterUsePurposeFlag, System.Action`1<System.ValueTuple`2<System.Int32,via.GameObject>>)", novo, 100000, 2, nil) end)
            pedido_corpo_em = frame
            L("pedi o corpo do Player 2")
        end
        return false
    end
    go = go:add_ref()
    pcall(function() go:call("set_Name", "Player 2") end)
    -- desliga o "cerebro" de animacao para ele so repetir o parceiro (mesma ideia do mod do claybtv)
    pcall(function()
        for _, comp in ipairs(go:call("get_Components"):get_elements()) do
            if comp:get_type_definition():get_full_name() == "via.motion.MotionFsm2" then
                for _, li in ipairs({ 0, 1, 2, 3, 4, 5 }) do
                    pcall(function() local layer = comp:call("getLayer", li); if layer then layer:call("set_MotionFsm2Resource", nil) end end)
                end
            end
        end
    end)
    -- desliga o que mexe nele sozinho: animacao propria, fisica de andar, grudar no chao.
    -- Assim a posicao e a pose vem so do parceiro.
    local desligar = {
        ["via.motion.Motion"] = true, ["via.motion.ActorMotion"] = true, ["via.motion.MotionFsm2"] = true,
        ["via.motion.MotionJackFsm2"] = true, ["via.physics.CharacterController"] = true,
        ["chainsaw.GroundAdsorber"] = true, ["chainsaw.InertiaMoveController"] = true,
        ["chainsaw.AutoWalkCharacter"] = true, ["chainsaw.CharacterControllerSupporter"] = true,
    }
    local n_off = 0
    pcall(function()
        for _, comp in ipairs(go:call("get_Components"):get_elements()) do
            if desligar[comp:get_type_definition():get_full_name()] then
                pcall(function() comp:call("set_Enabled", false); n_off = n_off + 1 end)
            end
        end
    end)
    L("componentes desligados no Player 2: " .. n_off)
    pcall(function()
        local f = go:call("get_Folder")
        L(string.format("Player 2: UpdateSelf=%s Update=%s DrawSelf=%s pasta=%s ativa=%s pai=%s",
            tostring(go:call("get_UpdateSelf")), tostring(go:call("get_Update")), tostring(go:call("get_DrawSelf")),
            tostring(f and f:call("get_Name")), tostring(f and f:call("get_Active")),
            tostring(go:call("get_Transform"):call("get_Parent"))))
    end)
    raiz_go, raiz_tr, pares = go, go:call("get_Transform"), {}
    for _, cc in pairs(criadas) do pcall(function() cc.go:call("set_DrawSelf", false) end) end
    criadas = {}
    pasta_montagem = pasta and pasta:get_address()
    if suave then raiz_tr:call("set_Position", Vector3f.new(suave.x, suave.y, suave.z)) end
    L("usando corpo de verdade: Player 2")
    return true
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
    local ok, mm = pcall(function()
        return c.mesh and ((c.mesh:call("get_MaterialNum") or 0) > 0 or c.mesh:call("get_MaterialReady") == true)
    end)
    if not (ok and mm) and c.n and c.m then
        marca_falhou(k)
        if p and not reconferir[k] then reconferir[k] = { p = p, n = 0, em = agora + 10 } end
        pcall(function() c.go:call("set_DrawSelf", false) end)
        L("peca nao apareceu, usando a sua no lugar: " .. c.n)
    end
end

-- v84: o parceiro trocou de personagem: o corpo de antes fica na tela ate os arquivos do novo estarem lidos aqui (ate 2 s)
local lidos, visual_antes, espera = {}, nil, nil
local function roupa_lida(v)
    local tudo = true
    for _, p in ipairs(v) do
        if p.s and not p.pai and not lidos[p.m] and not falhou[p.n .. "|" .. p.m] then
            local go = criar("coop_apagado")
            local m = go and por_mesh(go, p)
            if go then apagar(go) end
            local ok, pronta = pcall(function() return m:call("get_MeshReady") end)
            if ok and pronta == true then lidos[p.m] = true else tudo = false end
        end
    end
    return tudo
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
                falhou[k], reconferir[k], criadas[k] = nil, nil, nil
                L("peca ficou pronta depois: " .. r.p.n)
            elseif r.n >= 3 then reconferir[k] = nil end
            return -- uma por vez
        end
    end
end
local function corpo_de(v) for _, p in ipairs(v) do if p.n == "body" then return p.m end end end
local function segurar_antigo(v)
    local m = corpo_de(v)
    if not (m and raiz_tr and visual_antes and base_atual and m ~= base_atual) then espera = nil; visual_antes = v; return v end
    if not espera or espera.m ~= m then espera = { m = m, desde = os.clock(), em = -100 } end
    if os.clock() - espera.desde < 2 then
        if os.clock() - espera.em < 0.25 then return visual_antes end
        espera.em = os.clock()
        if not roupa_lida(v) then return visual_antes end
    end
    espera, visual_antes = nil, v
    return v
end
local function sincronizar(v)
    v = segurar_antigo(trocar_falhas(v))
    local base = nil
    for _, p in ipairs(v) do if p.n == "body" then base = p end end
    if not base then for _, p in ipairs(v) do if p.s then base = p; break end end end
    if not base then status = "clone: sem corpo na lista"; return end
    -- (teste do corpo de verdade desligado: o jogo deixa esse corpo congelado numa pasta inativa)
    if base.m ~= base_atual or not raiz_tr or (raiz_c and presa(raiz_c)) then montar_raiz(base) end
    if raiz_c then aplicar_bits(raiz_c, base); conferir_carregou(raiz_c, base) end
    local por_n = {}
    for _, p in ipairs(v) do
        if p ~= base and not falhou[p.n .. "|" .. p.m] then
            local chave = p.n .. "|" .. p.m
            local c = criadas[chave]
            if c and presa(c) then apagar(c.go); criadas[chave] = nil; c = nil end
            -- correcao auditoria: no maximo 256 pecas montadas (lista do parceiro nao cria objeto sem fim)
            if not c and not cheia(criadas, 256) then
                local go = criar("coop_parceiro_" .. p.n)
                local mesh = go and por_mesh(go, p)
                if mesh then
                    local tr = go:call("get_Transform")
                    tenta(tr, "set_Parent", raiz_tr)
                    if p.s then tenta(tr, "set_SameJointsConstraint", true) end
                    c = { go = go, tr = tr, mesh = mesh, criado_t = os.clock(), n = p.n, m = p.m }
                    criadas[chave] = c
                    L("peca nova " .. p.n)
                end
            end
            if c then
                -- v57: peca de dentro da arma (mira laser etc.) fica presa na copia da arma
                local pai_tr = p.pai and por_n[p.pai] and por_n[p.pai].tr or raiz_tr
                if c.pai_tr ~= pai_tr then tenta(c.tr, "set_Parent", pai_tr); c.pai_tr = pai_tr; c.pos_chave = nil end
                c.visto = frame; posicionar(c.tr, p, c); aplicar_bits(c, p); conferir_carregou(c, p)
                por_n[p.n] = c
            end
        end
    end
    -- some com a peca so se ela faltou por mais de meio segundo (evita piscar)
    local n = 1
    for chave, c in pairs(criadas) do
        if frame - (c.visto or 0) > 30 then
            if not c.escondida then pcall(function() c.go:call("set_DrawSelf", false) end); c.escondida = true end
        else
            if c.escondida then pcall(function() c.go:call("set_DrawSelf", true) end); c.escondida = false end
            n = n + 1
        end
    end
    status = "clone: " .. n .. " pecas"
end
-- v92: peca do boneco que esta na tela agora (a arma na mao dele), para o clarao do tiro
function coop_boneco_peca(nome)
    for _, c in pairs(criadas) do if c.n == nome and not c.escondida and c.go then return c.go end end
end
local f11_antes = false
re.on_frame(function()
    frame = frame + 1
    -- v59: F11 liga/desliga o teste de arma de DLC (so com o parceiro de mentira do F9)
    local f11 = reframework:is_key_down(0x7A)
    if f11 and not f11_antes and coop_parceiro_teste then coop_teste_dlc = not coop_teste_dlc end
    f11_antes = f11
    if coop_parceiro_teste then
        local trocas = {}
        for chave in pairs(falhou) do
            local fam = chave:match("^(wp%d%d)99|")
            if fam then trocas[#trocas + 1] = fam .. "99 -> " .. fam .. "00" end
        end
        draw.text(coop_teste_dlc and ("teste DLC ligado (F11 desliga): " .. (#trocas > 0 and table.concat(trocas, ", ") or "esperando..."))
            or "F11: testar arma de DLC no boneco", 20, 230, 0xFF66DDFF)
    end
    local ok, e = pcall(function()
        local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
        local ctx = cm and cm:call("getPlayerContextRef")
        local corpo = ctx and ctx:call("get_BodyGameObject")
        if not corpo then
            -- carregando: o jogo apaga o boneco junto com a area. Esquece as juntas ja, para a pose nao escrever em objeto apagado
            raiz_go, raiz_tr, pares, criadas, base_atual, raiz_c, tr_fonte = nil, nil, {}, {}, nil, nil, nil
            visual_antes, espera = nil, nil
            return
        end
        tr_fonte = corpo:call("get_Transform")
        pasta = corpo:call("get_Folder")
        -- mudou de area: o jogo pode ter apagado a copia junto com a area antiga, entao esquece tudo
        if raiz_tr and pasta and pasta:get_address() ~= pasta_montagem then
            raiz_go, raiz_tr, pares, criadas, base_atual = nil, nil, {}, {}, nil
            visual_antes, espera = nil, nil; L("area mudou, remontando")
        end

        -- v74: pega o pacote novo no mesmo quadro em que ele chega (antes a cada 2 quadros) e calcula a velocidade
        -- do parceiro, para o boneco andar um pouco a frente e compensar o tempo que o pacote leva para chegar.
        do
            local r = coop_ler_remoto and coop_ler_remoto()
            local seq_agora = coop_remoto_seq or frame
            -- correcao auditoria: o pacote vem de arquivo escrito por outro processo; so entra a posicao
            -- se x/y/z forem numeros de verdade (um campo torto nao pode virar estado do boneco)
            local pos_ok = r and type(r.x) == "number" and type(r.y) == "number" and type(r.z) == "number"
            if pos_ok and seq_agora ~= seq_clone then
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
                alvo, alvo_t, alvo_chegou = novo, type(r.t) == "number" and r.t or nil, coop_remoto_chegou or os.clock()
                if type(r.jn) == "string" and type(r.jk) == "string" then guardar_nomes(r.jk, r.jn) end
                -- correcao auditoria: a pose so entra com jr na tabuada de 4, jp na de 3 e rotacao de 4 numeros
                -- (avancar_pose le jr[k*4..] e jp[k*3..]; nlerp faz conta com os 4 da rotacao)
                local rot = r.r
                local rot_ok = rot == nil or (type(rot) == "table" and type(rot[1]) == "number" and type(rot[2]) == "number"
                    and type(rot[3]) == "number" and type(rot[4]) == "number")
                if type(r.jr) == "table" and #r.jr % 4 == 0 and type(r.jp) == "table" and #r.jp % 3 == 0 and rot_ok then
                    pose_remota = r
                    if r.jk ~= jk_mapa and #pares > 0 then pares, estado = {}, {}; mapear() end -- ele trocou de corpo: a ordem das juntas e outra
                end
                if type(r.v) == "table" and #r.v > 0 then
                    local v = {}
                    -- correcao auditoria: no maximo 64 pecas por pacote (uma lista torta nao monta 10 mil objetos)
                    for i = 1, math.min(#r.v, 64) do
                        local p = r.v[i]
                        -- correcao auditoria: cada peca vem do parceiro; entrada torta e pulada, a lista boa continua
                        if peca_ok(p) then v[#v + 1] = p else
                            invalidas = invalidas + 1
                            -- primeiro caminho recusado fica no log: se o formato real do jogo for outro,
                            -- o parceiro ficaria invisivel e este log e a unica pista (ver M3 da auditoria)
                            if not invalida_ex then invalida_ex = type(p) == "table" and tostring(p.m) or type(p) end
                        end
                    end
                    visual_remoto = v
                    -- correcao auditoria: aviso das pecas invalidas no maximo 1 vez a cada 5 s
                    if invalidas > 0 and os.clock() - invalidas_em > 5 then
                        invalidas_em = os.clock()
                        L("pecas invalidas puladas: " .. invalidas .. " (exemplo: " .. tostring(invalida_ex) .. ")")
                        invalidas, invalida_ex = 0, nil
                    end
                end
                if type(r.t) == "number" and r.t ~= ultimo_t_clone then ultimo_t_clone, visto_clone = r.t, os.clock() end
            end
        end
        if frame % 60 == 1 then
            pcall(function()
                local pj = json.load_file("coop/ping.json")
                ping_ms = (pj and type(pj.ping) == "number" and pj.ping > 0) and math.min(pj.ping, 300) or 0
            end)
        end
        if not alvo then status = "clone: sem dados do parceiro"; return end
        -- v40: parceiro sem mandar nada ha 3 s (desconectou ou arquivo velho): esconde o boneco dele
        -- F9 do modo teste: mostra o boneco parado no ponto do parceiro de mentira
        if coop_parceiro_teste then alvo, vel = coop_parceiro_teste, nil end
        local parado = not coop_parceiro_teste and (not visto_clone or os.clock() - visto_clone > 3)
        if parado then
            if not clone_oculto then
                for _, c in pairs(criadas) do pcall(function() c.go:call("set_DrawSelf", false) end); c.escondida = true end
                if raiz_go then pcall(function() raiz_go:call("set_DrawSelf", false) end) end
                clone_oculto = true
            end
            status = "clone: escondido (parceiro sem dados)"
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
        coop_clone_dt = dtq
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
        if frame % 2 == 0 then
            -- v53: a lista das suas pecas vem pronta do posicao.lua (antes percorria o corpo todo a cada 2 quadros)
            -- v57: o padrao agora e a roupa e as armas DO PARCEIRO; a opcao do F10 so liga se der problema.
            -- No teste sozinho (F9) o boneco congela o visual que voce tinha ao apertar F9:
            -- depois troque de arma, mira ou roupa e ele deve continuar com o visual antigo.
            if coop_parceiro_teste then
                teste_visual = teste_visual or coop_meu_visual
                v = teste_visual or v
                -- v59: F11 no teste sozinho finge que as armas do boneco sao de DLC que voce nao tem
                -- (troca o arquivo por um que nao existe, ex.: wp4000 -> wp4099). Ele deve segurar a arma comum.
                if coop_teste_dlc and v then
                    local f = {}
                    for _, p in ipairs(v) do
                        local fam = p.n:match("^(wp%d%d)%d%d$")
                        if fam and not p.pai then
                            local falso = fam .. "99"
                            f[#f + 1] = { n = falso, m = (p.m:gsub(p.n, falso)), s = p.s, pj = p.pj, lp = p.lp, lr = p.lr }
                        elseif not p.pai then
                            f[#f + 1] = p
                        end
                    end
                    v = f
                end
            else
                teste_visual = nil
            end
            if not v then
                v = coop_meu_visual or (pecas_visiveis and pecas_visiveis(tr_fonte)) or v
            elseif coop_roupa_minha == true and not coop_parceiro_teste and coop_meu_visual then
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
        if #pares == 0 and frame % 30 == 0 then mapear() end

        raiz_tr:call("set_Position", Vector3f.new(suave.x, suave.y, suave.z))
        if pose_remota and pose_remota.r then
            local a = pose_remota.r
            local tr_rot = (coop_clone_dt or 0) > 0 and (1 - math.exp(-coop_clone_dt * 20)) or 0.28
            raiz_tr:call("set_Rotation", nlerp(raiz_tr:call("get_Rotation"), a[1], a[2], a[3], a[4], tr_rot))
        else
            raiz_tr:call("set_Rotation", tr_fonte:call("get_Rotation"))
        end
    end)
    if not ok then status = "clone erro: " .. tostring(e) end
    if not coop_hud_limpo then draw.text(status .. "  juntas=" .. #pares .. (visual_remoto and "  (pecas do parceiro)" or "  (suas pecas)"), 20, 60, 0xFF00FF00) end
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

local function copiar_pose_rapido()
    for _, p in ipairs(pares) do
        local s = pose_remota and estado[p[3]]
        local j = p[2]
        if s then
            if not q_tmp then q_tmp, v_tmp = J_getRot:call(j), J_getPos:call(j) end
            local q, v = q_tmp, v_tmp
            q.x, q.y, q.z, q.w = s.x, s.y, s.z, s.w
            J_setRot:call(j, q)
            v.x, v.y, v.z = s.px, s.py, s.pz
            J_setPos:call(j, v)
        elseif p[1] then
            J_setRot:call(j, J_getRot:call(p[1]))
            J_setPos:call(j, J_getPos:call(p[1]))
        end
    end
end

local function objeto_vivo(o) local ok, v = pcall(function() return o:read_qword(0x10) ~= 0 end); return ok and v end
local function copiar_pose()
    if #pares == 0 then return end
    if not (raiz_go and objeto_vivo(raiz_go)) then pares = {}; return end -- a area foi embora neste quadro
    pcall(function()
        if pose_remota and ultimo_quadro_pose ~= frame then
            ultimo_quadro_pose = frame
            avancar_pose()
        end
        -- v70: jeito rapido (metodos guardados); se falhar uma vez, fica no jeito antigo
        if J_setRot and metodos_ok ~= false then
            local okr, er = pcall(copiar_pose_rapido)
            if okr then metodos_ok = true; return end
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
re.on_pre_application_entry("LateUpdateBehavior", copiar_pose)
re.on_pre_application_entry("PrepareRendering", copiar_pose)

-- v80: save carregado (o posicao.lua chama uns 2 s depois): esquece o que era da partida anterior,
-- como o Reset scripts fazia. Opcoes e escolhas do menu ficam.
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    suave, vel, alvo, alvo_t, alvo_chegou, seq_clone = nil, nil, nil, nil, nil, nil
    estado, ultimo_quadro_pose, falhou = {}, -1, {}
    tentativas, espera, visual_antes, reconferir = {}, nil, nil, {}
    -- correcao auditoria: as pecas montadas e o cache de arquivos do parceiro tambem zeram no save carregado
    for _, c in pairs(criadas) do apagar(c.go) end
    criadas, cache_res = {}, {}
end
