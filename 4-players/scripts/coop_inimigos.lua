-- RE4 Coop 4P: inimigos iguais nos 4 jogos (posicao, golpes, vida e morte), no modo normal e no aleatorio.
-- Cada inimigo tem um codigo fixo (SpawnerID) igual em todos os PCs, e UM dos jogos manda nele de cada vez.
-- Quem manda envia lugar, direcao, animacao e vida; os outros seguem.
-- Com 4 jogadores (o que muda em relacao a v96):
--  * A posse e um par (numero o, jogador w). Todos contam o par que conhecem; vale o maior o e, no empate, o menor jogador.
--    Todos chegam sempre na mesma resposta, em qualquer ordem que os pacotes cheguem.
--  * Troca de dono: so quem manda entrega (a quem estiver claramente mais perto, com folga e por um tempo), e ninguem entrega
--    para quem nao tem o inimigo no jogo dele, esta parado, em cena, sem sinal ou caido. Se o dono sumiu, quem esta mais perto assume primeiro.
--  * Quem acerta o inimigo assume, para a reacao aparecer nos 4; com varios atirando juntos, a troca tem um tempo minimo que cresce.
--  * Cada jogador tem a sua linha do tempo (relogio e atraso), e o dano de cada um e somado uma vez so.
-- v87, o que mudou:
--  1. Um dono so. A posse tem um numero (o) que sobe a cada troca: o maior vale nos dois PCs, e no empate decide
--     quem hospeda. Antes cada PC decidia sozinho e, com os dois juntos na luta, os dois achavam que mandavam
--     (cada um via o inimigo num lugar) ou nenhum mandava.
--  2. O inimigo seguido anda numa linha do tempo unica (a do parceiro, com um atraso pequeno que se ajusta a
--     internet): lugar e animacao saem do mesmo instante. Pacote fora de ordem e jogado fora.
--  3. Troca de dono sem pulo: a diferenca que existir na hora some aos poucos.
--  4. Parceiro no menu, em cena ou sem sinal: o jogo de ca assume os inimigos dele na hora.
--  5. Vida acertada pela de quem manda (inclusive a que volta: regenerador), sem perder tiro de ninguem.
--  6. Registro de mortes: quem ja morreu num jogo morre no outro mesmo que o corpo ja tenha sumido, e um inimigo
--     novo que usa o mesmo codigo nao morre por engano.
--  7. Menos trabalho por quadro: o pacote so e montado no quadro em que sai, parados e distantes vao menos vezes.
local frame, txt = 0, "inimigos: 0"
local por_id = {}        -- codigo -> contexto do inimigo (deste quadro)
local S = {}             -- estado de cada inimigo por codigo
local meus, dele, danos, caidos, sumiram = 0, 0, 0, 0, 0
local ping_txt, ping_cor = nil, 0xFFFFFFFF
local pings = {}
local function eu_n() return coop_eu_slot or 1 end
local mortes_log = {}
local todos_ctx, repetidos, mortos_por_lugar = {}, {}, {}
local eu_pos = nil
-- v39: queda de morte aprendida por tipo de inimigo (coop/quedas.json). Cada vez que um inimigo de um tipo novo
-- morre de verdade aqui, o script guarda a animacao de queda dele e passa a usar ela quando o parceiro matar um igual.
local quedas = {}
pcall(function()
    local q = json.load_file("coop/quedas.json")
    if q then quedas = q end
end)
local function tipo_de(s, c)
    if not s.tipo then pcall(function() s.tipo = c:get_type_definition():get_name() end) end
    return s.tipo or "?"
end
-- v65: grupos de animacao que sao morte. 3 = queda, 1002 = morte de verdade do jogo (corpo mole no chao).
-- Antes o script nao conhecia o 1002: quando o jogo do outro PC fazia a morte de verdade,
-- o script achava que a IA tinha voltado a andar e forcava a queda 3/10 de novo a cada 10 quadros por 5 s
-- (o corpo ficava pulando entre as duas, atravessando o chao e as paredes).
local function banco_morte(b, aq) return b == 3 or b == 1002 or (aq ~= nil and b == aq[1]) end
local function morte_processada(c)
    local ok, v = pcall(function() return c:call("get_IsProcessedCharacterOnDead") end)
    return ok and v == true
end

-- v52: chefes. Luta de chefe tem fases e cutscenes, entao o script so divide a VIDA:
-- nao puxa posicao, nao troca animacao e nao forca a queda. Cada jogo cuida do resto.
-- Chefe = vida maxima a partir de CHEFE_VIDA, ou tipo na lista coop/chefes.json (a lista cresce sozinha).
local CHEFE_VIDA = 4000
local chefes = {}
pcall(function() local c = json.load_file("coop/chefes.json"); if c then chefes = c end end)
local tipos_vistos, tipos_mudou = {}, false
pcall(function() local t = json.load_file("coop/tipos.json"); if t then tipos_vistos = t end end)
local function vida_max(hp)
    for _, m in ipairs({ "get_DefaultHitPoint", "get_MaxHitPoint", "get_MaximumHitPoint" }) do
        local ok, v = pcall(function() return hp:call(m) end)
        if ok and type(v) == "number" and v > 0 then return v end
    end
end
-- v52b: a vida sozinha nao separa chefe de mini-chefe (Dr. Salvador 10000, Mendez 11000, Regenerador 30000).
-- Entao o modo chefe e um botao no F10 (Opcoes): voce liga na luta de chefe e desliga depois.
-- Com ele ligado, inimigo com vida maxima a partir de 5000 vira chefe (Krauser fase 1 tem 5500).
CHEFE_VIDA = 5000
local CHEFE_AUTO = 20000
-- v80: o seu Leon esta num barco (luta do Del Lago); lido uma vez por quadro no on_frame
local no_barco = false
coop_modo_chefe = coop_modo_chefe or false
-- v94: o Modo chefe vale para todos: basta um ligar. So num PC, um dividia so a vida e os outros continuavam mandando lugar e golpe
coop_modo_chefe_dele = false
local function modo_chefe() return coop_modo_chefe or coop_modo_chefe_dele end
local function eh_chefe(s, c, hp, v)
    if not s.tipo_chefe then
        -- tipo + especie (KindID): anotado para eu montar a lista fixa depois
        local tipo = tipo_de(s, c)
        pcall(function() tipo = tipo .. "/" .. tostring(c:call("get_KindID")) end)
        s.mx = (hp and vida_max(hp)) or v or 0
        s.tipo_chefe = tipo
        if tipo ~= "?" and not tipos_vistos[tipo] then tipos_vistos[tipo] = s.mx; tipos_mudou = true end
    end
    -- na lista coop/chefes.json (escrita a mao): true = sempre chefe, false = nunca chefe
    local l = chefes[s.tipo_chefe]
    -- v80: chefe grande de verdade (vida maxima a partir de 20000 e que o jogo nao marca como inimigo comum
    -- ChCommonEm: El Gigante, Verdugo e os outros chefes de luta) = "chefao". O melhor e que ele siga o
    -- parceiro em posicao e golpes (v79 so dividia a vida). Entao o chefao e sincronizado inteiro, com um ajuste
    -- proprio para nao tremer nem pular: quem hospeda manda nele a luta toda (sem trocar de dono), sem teletransporte
    -- e com a troca de animacao mais suave (veja chefao nas partes de posicao e animacao).
    -- So o Del Lago (luta de barco: chefao enquanto o seu Leon esta no barco) fica so com a vida e a morte divididas.
    -- O Modo chefe do F10 continua deixando so a vida dividida para quem tem 5000 ou mais, como antes.
    if s.comum == nil then
        s.comum = false
        pcall(function() s.comum = c:get_type_definition():is_a("chainsaw.ChCommonEmContext") == true end)
    end
    s.chefao = l ~= false and s.mx >= CHEFE_AUTO and not s.comum
    s.chefe = (l == true) or (l ~= false and ((modo_chefe() and s.mx >= CHEFE_VIDA) or (s.chefao and no_barco)))
    if s.chefe then s.queda_ok, s.reforcou = true, true end
    return s.chefe
end

-- opcoes (menu do REFramework, tecla Insert > Script Generated UI)
local cfg = { acoes = true, vida = false, sumir = false }
pcall(function()
    local c = json.load_file("coop/opcoes.json")
    if c then for k, v in pairs(c) do if cfg[k] ~= nil then cfg[k] = v end end end
end)

-- v87: metodo guardado (mais rapido que procurar pelo nome toda vez). Nas primeiras chamadas confere com o jeito
-- antigo; se nao bater, fica no jeito antigo.
-- v94: confere o VALOR, e nao so o tipo da resposta (um inimigo com a sua propria versao da funcao podia dar outro valor do
-- mesmo tipo). Resposta que nao prova nada (falso, zero) nao conta. E cada especie nova de inimigo e conferida uma vez.
local function mesmo_valor(v, w)
    if type(v) ~= type(w) then return false end
    if type(v) == "number" then return v == w or math.abs(v - w) < 0.001 or (v ~= v and w ~= w) end
    if type(v) ~= "userdata" then return v == w end
    local ok, a, b = pcall(function() return v:get_address(), w:get_address() end)
    if ok and a then return a == b end
    ok, a = pcall(function() return math.abs(v.x - w.x) + math.abs(v.y - w.y) + math.abs(v.z - w.z) < 0.001 end)
    return ok and a == true
end
local conferidores = {}  -- tipo -> { funcao que confere um objeto }
local function metodo(tipo, nome)
    local m, bom, certas = nil, nil, 0
    pcall(function() m = sdk.find_type_definition(tipo):get_method(nome) end)
    if not m then return function(o) return o:call(nome) end end
    local function conferir(o, v)
        if v == nil then return end
        local ok, w = pcall(function() return m:call(o) end)
        if not ok or not mesmo_valor(v, w) then
            bom = false
            pcall(function() log.info("[coop_inimigos] " .. tipo .. "." .. nome .. ": o jeito rapido nao bate, usando o normal") end)
        elseif v ~= false and v ~= 0 then
            certas = certas + 1
            if certas >= 3 then bom = true end
        end
    end
    conferidores[tipo] = conferidores[tipo] or {}
    table.insert(conferidores[tipo], function(o) if bom ~= false then conferir(o, o:call(nome)) end end)
    return function(o)
        if bom then return m:call(o) end
        local v = o:call(nome)
        if bom == nil then conferir(o, v) end
        return v
    end
end
local especies_vistas = {}
local function conferir_especie(c)
    local t = c:get_type_definition():get_full_name()
    if especies_vistas[t] then return end
    especies_vistas[t] = true
    for _, f in ipairs(conferidores["chainsaw.CharacterContext"] or {}) do pcall(f, c) end
    local hp = c:call("get_HitPoint")
    if hp then for _, f in ipairs(conferidores["chainsaw.HitPoint"] or {}) do pcall(f, hp) end end
end
local CTX = "chainsaw.CharacterContext"
local ler_hp, ler_pos, ler_rot = metodo(CTX, "get_HitPoint"), metodo(CTX, "get_Position"), metodo(CTX, "get_Rotation")
local ler_vida = metodo("chainsaw.HitPoint", "get_CurrentHitPoint")
local ler_go, ler_tr = metodo(CTX, "get_BodyGameObject"), metodo("via.GameObject", "get_Transform")
local tr_pos, tr_rot = metodo("via.Transform", "get_Position"), metodo("via.Transform", "get_Rotation")
local TL = "via.motion.TreeLayer"
local ler_banco, ler_mot, ler_quadro = metodo(TL, "get_MotionBankID"), metodo(TL, "get_MotionID"), metodo(TL, "get_Frame")

-- v72: bichos que ficam FORA do co-op (cada jogo cuida do seu, sem mandar nem receber nada).
-- Cobra (Ch8g2z0, KindID 81107): quando um matava e o outro tentava matar, o jogo do outro ficava
-- tocando o som dela sem parar. Agora a cobra de cada um e so dele.
local FORA_DO_COOP = { [81107] = true }
local function r3(n) return math.floor(n * 1000 + 0.5) / 1000 end
local function st(id) local s = S[id]; if not s then s = { o = 0, dono_t = -10, dd_dele = {}, dd_rec = {}, k_de = {}, g_igual = {} }; S[id] = s end; return s end

-- v87: ficha de cada inimigo da lista do jogo (codigo, especie, vida), guardada pelo endereco enquanto ele continua
-- na lista em quadros seguidos. Se sumiu um quadro, le tudo de novo (outro inimigo pode ocupar o mesmo endereco).
local fichas = {}
local function ficha(c)
    local a = c:get_address()
    if not a then return nil end
    local e = fichas[a]
    if e and e.f >= frame - 1 and frame - e.lido < 120 then
        if frame - e.hp_em >= 30 then e.hp, e.hp_em = ler_hp(c), frame end
        e.f = frame
        return e
    end
    local id = c:call("get_SpawnerID")
    if not id then return nil end
    local ok, s = pcall(function() return id:call("ToString()") end)
    if not ok or not s then return nil end
    e = { id = s, f = frame, lido = frame, hp = ler_hp(c), hp_em = frame }
    local okk, k = pcall(function() return c:call("get_KindID") end)
    e.k = okk and type(k) == "number" and k or nil
    e.fora = e.k ~= nil and FORA_DO_COOP[e.k] == true
    pcall(conferir_especie, c)
    fichas[a] = e
    return e
end

local function corpo_tr(c)
    local go = ler_go(c)
    return go and ler_tr(go)
end

-- morte (v30): so zera a vida, igual ao teste do F8, que derrubou o aldeao.
-- O "sem dano" (NoDamage) e o comando "dead" das versoes antigas impediam o jogo de processar a queda.
local T_HIT = sdk.typeof("chainsaw.HitController")
-- v31: depois de zerar a vida, pede ao controle de dano do inimigo para conferir a morte (checkKill),
-- que foi o que o teste do F8 fez quando o aldeao caiu
local function conferir_morte(c)
    pcall(function()
        local go = c:call("get_BodyGameObject")
        local hit = go and go:call("getComponent(System.Type)", T_HIT)
        if hit then hit:call("checkKill", 0) end
    end)
end
local function matar(s, c, hp)
    if s.matou or not hp then return end
    s.matou = true
    pcall(function() hp:call("set_CurrentHitPoint", 0) end)
    conferir_morte(c)
end

-- v69: inimigo grande (chefe, El Gigante, vida maxima a partir de 5000) morto pelo parceiro.
-- So zerar a vida nao faz o jogo terminar a luta (El Gigante ficava caido "vivo", com a musica tocando).
-- Agora o script da um golpe igual a um tiro de verdade: copia o ultimo tiro de verdade que acertou esse
-- inimigo (ou qualquer tiro, se ele nunca levou um aqui) e manda para o controle de dano dele, com dano
-- maior que a vida que sobra. Assim a morte passa pelo caminho normal do jogo.
-- v94: o tiro copiado guarda ligacoes com objetos da area em que ele foi dado (quem atirou, a arma). Ao trocar de area esses
-- objetos somem, e usar o tiro velho podia fechar o jogo. Agora ele e esquecido na troca de area, trocado por um mais novo a
-- cada 20 s, e quem atirou e conferido antes de usar.
local GRANDE = 5000
local modelo_por_go, modelo_geral, geral_em = {}, nil, -100
local function objeto_vivo(o) local ok, v = pcall(function() return o:read_qword(0x10) ~= 0 end); return ok and v end
local area_corpo, area_pasta = nil, nil
coop_area_n = coop_area_n or 0 -- sobe a cada troca de area ou de corpo (o coop_animais usa tambem)
local function conferir_area(ctxp)
    local corpo = ctxp and ctxp:call("get_BodyGameObject")
    local pasta = corpo and corpo:call("get_Folder")
    local c, p = corpo and corpo:get_address() or nil, pasta and pasta:get_address() or nil
    if c == area_corpo and p == area_pasta then return end
    area_corpo, area_pasta = c, p
    modelo_por_go, modelo_geral, geral_em = {}, nil, -100
    coop_area_n = coop_area_n + 1
end
-- quem atirou ja nao existe (a bala some logo): no lugar entra o seu Leon, que e quem existe com certeza
function coop_tiro_conferir(info)
    pcall(function()
        local g = info:call("get_AttackGameObject")
        if g and not objeto_vivo(g) then
            local eu = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef"):call("get_BodyGameObject")
            if not pcall(function() info:call("set_AttackGameObject", eu) end) then info:set_field("<AttackGameObject>k__BackingField", eu) end
        end
    end)
end
local function copiar_dano(info)
    local novo = sdk.create_instance("chainsaw.HitController.DamageInfo")
    if not novo then return nil end
    novo = novo:add_ref()
    novo:call("copy(chainsaw.HitController.DamageInfo)", info)
    if (novo:call("get_Damage") or 0) <= 0 then return nil end
    return novo
end
-- v92: explosao que e copia da granada (ou da bomba) do parceiro: nao tira vida aqui. O dano que ela fez no jogo dele chega
-- no pacote (dd). So passa quando a explosao mataria de qualquer jeito, para o inimigo cair como numa explosao.
local function tirar_dano_da_copia(info, addr)
    local quem = coop_explosao_dele and coop_explosao_dele(info)
    if not quem then return false end
    local s, hp, agora = nil, nil, os.clock()
    for id, c in pairs(por_id) do
        local go = c:call("get_BodyGameObject")
        if go and go:get_address() == addr then s, hp = st(id), c:call("get_HitPoint"); break end
    end
    if not s then return false end
    local dano, v = info:call("get_Damage") or 0, hp:call("get_CurrentHitPoint") or 0
    -- o dano do jogo dele pode ter chegado antes desta explosao: entra na conta para nao contar duas vezes
    local rec = s.dd_rec[quem]
    local ja = rec and agora - rec.t < 3 and rec.n or 0
    if dano <= 0 or v <= 0 or dano >= v + ja then return false end
    info:call("set_Damage", 0); info:call("set_IsKill", false)
    s.copia = { q = frame, dano = dano + (s.copia and s.copia.dano or 0) } -- a mesma granada acerta ate 5 vezes
    if coop_granadas_log then coop_granadas_log(string.format("copia da explosao do P%s: %d de dano nao contou aqui (vida %d)", tostring(quem), dano, v)) end
    return true
end
pcall(function()
    local m = sdk.find_type_definition("chainsaw.HitController"):get_method("callbackDamageHit(chainsaw.HitController.DamageInfo)")
    sdk.hook(m, function(args)
        pcall(function()
            local hc = sdk.to_managed_object(args[2])
            local go = hc and hc:call("get_GameObject")
            local addr = go and go:get_address()
            if not addr then return end
            local okc, copia = pcall(function() return tirar_dano_da_copia(sdk.to_managed_object(args[3]), addr) end)
            if okc and copia then return end
            -- so guarda tiro em corpo de inimigo grande (lista montada no on_frame) ou o primeiro tiro qualquer
            if coop_inimigos_grandes and coop_inimigos_grandes[addr] then
                local novo = copiar_dano(sdk.to_managed_object(args[3]))
                if novo then modelo_por_go[addr] = novo; modelo_geral, geral_em = novo, os.clock() end
            elseif not modelo_geral or os.clock() - geral_em > 20 then
                -- golpe que o seu Leon levou so serve enquanto nao ha nenhum outro
                local no_leon = addr == area_corpo
                if no_leon and modelo_geral then return end
                modelo_geral = copiar_dano(sdk.to_managed_object(args[3])) or modelo_geral
                geral_em = no_leon and -100 or os.clock()
            end
        end)
    end, function(r) return r end)
end)
local golpes_log = {}
local sem_modelo = false
local function golpear(s, c, hp)
    sem_modelo = false
    local ok, motivo = pcall(function()
        local go = c:call("get_BodyGameObject")
        local hit = go and go:call("getComponent(System.Type)", T_HIT)
        if not hit then error("sem controle de dano") end
        local base = modelo_por_go[go:get_address()] or modelo_geral
        if not base then
            local dc = hit:call("get_DamageCalcInfo")
            if dc and (dc:call("get_Damage") or 0) > 0 then base = dc end
        end
        if not base then sem_modelo = true; error("sem modelo de tiro") end
        local atual = hp:call("get_CurrentHitPoint") or 0
        if atual <= 0 then pcall(function() hp:call("set_CurrentHitPoint", 1) end); atual = 1 end
        local info = sdk.create_instance("chainsaw.HitController.DamageInfo"):add_ref()
        info:call("copy(chainsaw.HitController.DamageInfo)", base)
        coop_tiro_conferir(info)
        pcall(function() info:call("set_Damage", math.max(info:call("get_Damage") or 0, atual + 100)) end)
        pcall(function() info:call("set_IsKill", true) end)
        pcall(function() info:set_field("<DamageGameObject>k__BackingField", go) end)
        hit:call("callbackDamageHit(chainsaw.HitController.DamageInfo)", info)
    end)
    if sem_modelo and s.avisou_modelo then return ok end
    if sem_modelo then s.avisou_modelo = true end
    golpes_log[#golpes_log + 1] = string.format("%s %s golpe: %s  vida depois=%s", os.date("%H:%M:%S"), tostring(s.tipo_chefe),
        ok and "ok" or tostring(motivo), tostring(hp:call("get_CurrentHitPoint")))
    if #golpes_log > 50 then table.remove(golpes_log, 1) end
    pcall(function() json.dump_file("coop/golpes_log.json", golpes_log) end)
    return ok
end
-- morte do parceiro: inimigo grande leva o golpe (ate 3 vezes, a cada 3 s, ate o jogo processar a morte);
-- os outros continuam como antes (zera a vida). As tentativas ficam fora de S, porque o golpe sobe a vida
-- para 1 por um instante e o on_frame zera o estado de quem "voltou a viver".
local G = {}
local G2 = {} -- v79: golpes nos inimigos comuns mortos pelo parceiro que continuavam agindo (RPG)
local function morte_do_parceiro(id, s, c, hp)
    if (s.mx or 0) >= GRANDE or s.chefe then
        s.queda_ok, s.reforcou, s.grande_morto = true, true, true -- nada de queda forcada nem sobe-e-desce da vida
        if c:call("get_IsProcessedCharacterOnDead") then return end
        local g = G[id]
        if not g or (g.t and os.clock() - g.t > 120) then g = { n = 0 }; G[id] = g end
        if g.n >= 3 then
            if not g.desistiu then g.desistiu = true; matar(s, c, hp) end
            return
        end
        if g.t and os.clock() - g.t < 3 then return end
        g.t = os.clock()
        -- v87: sem nenhum tiro para copiar (voce ainda nao atirou): zera a vida agora e tenta o golpe de novo depois
        if golpear(s, c, hp) == false and sem_modelo then matar(s, c, hp) else g.n = g.n + 1 end
        return
    end
    matar(s, c, hp)
end
function coop_inimigos_golpe_teste(id) -- para teste: golpeia o inimigo com esse codigo
    local c = por_id[id]
    if not c then return "nao achei " .. tostring(id) end
    golpear(st(id), c, c:call("get_HitPoint"))
    return tostring(golpes_log[#golpes_log])
end
function coop_inimigos_lista_grandes() -- para teste
    local r = {}
    for id, c in pairs(por_id) do
        local s = S[id]
        if s and (s.mx or 0) >= GRANDE then
            local h = c:call("get_HitPoint")
            r[#r + 1] = string.format("%s %s vida %s/%s morte=%s modelo=%s", id, tostring(s.tipo_chefe), tostring(h:call("get_CurrentHitPoint")), tostring(s.mx),
                tostring(c:call("get_IsProcessedCharacterOnDead")), tostring(modelo_por_go[c:call("get_BodyGameObject"):get_address()] ~= nil or (modelo_geral ~= nil and "geral")))
        end
    end
    return r
end

-- animacao (camada 0 do componente de animacao do corpo); pega de novo se o corpo recarregar
local T_MOT = sdk.typeof("via.motion.Motion")
local function camada(s, c)
    local go = ler_go(c)
    local addr = go and go:get_address()
    if not addr then return nil end
    if s.lay_addr ~= addr then
        s.lay_addr, s.lay = addr, false
        pcall(function()
            local mot = go:call("getComponent(System.Type)", T_MOT)
            local lay = mot and mot:call("getLayer", 0)
            if lay then s.lay = lay:add_ref(); s.mot = mot:add_ref() end
        end)
    end
    return s.lay or nil
end

-- v33: so troca para uma animacao que esse inimigo tem de verdade (trocar para uma que nao existe derruba o jogo)
local ASSINATURA = "changeMotion(System.UInt32, System.UInt32, System.Single, System.Single, via.motion.InterpolationMode, via.motion.InterpolationCurve)"
local function trocar(s, lay, b, m, f, interp)
    if not (s.mot and b and m) then return false end
    s.tem = s.tem or {}
    local k = b .. "/" .. m
    if s.tem[k] == nil then
        local ok, sim = pcall(function() return s.mot:call("hasMotion(System.UInt32, System.UInt32)", b, m) end)
        s.tem[k] = (ok and sim == true)
    end
    if not s.tem[k] then return false end
    return pcall(function() lay:call(ASSINATURA, b, m, f, interp, 2, 0) end)
end

-- para o modo de teste (coop_teste.lua): finge pacotes do parceiro
function coop_estado() return S, por_id end

local function nlerp(q, x, y, z, w, t)
    if q.x * x + q.y * y + q.z * z + q.w * w < 0 then x, y, z, w = -x, -y, -z, -w end
    local a, b = q.x + (x - q.x) * t, q.y + (y - q.y) * t
    local c, d = q.z + (z - q.z) * t, q.w + (w - q.w) * t
    local n = math.sqrt(a * a + b * b + c * c + d * d)
    if n < 1e-6 then return q end
    q.x, q.y, q.z, q.w = a / n, b / n, c / n, d / n
    return q
end

-- ===== quem manda em cada inimigo =====
-- s.dono = "eu" ou o numero do jogador que manda; s.o = numero da posse (sobe a cada troca)
local PROTO = 4
local rede = {} -- por jogador: relogio dele, atraso de reproducao, pausa, caido, lugar
local function nova_rede() return { atraso = 0.06, jit = 0.01, iv = 0.034, falta = 0 } end
for k = 1, 4 do rede[k] = nova_rede() end
local minha_pausa, minha_cena, preso = false, false, false
local caido_desde = nil
local resetado_em = -100
local function ativo(k, agora) return k ~= eu_n() and rede[k].chegou ~= nil and agora - rede[k].chegou < 1.5 end
local function alguem_ativo(agora) for k = 1, 4 do if ativo(k, agora) then return true end end return false end
local function dono_n(s) return s.dono == "eu" and eu_n() or s.dono end
local function definir(s, d, agora)
    if s.dono == d then return end
    if s.dono then s.nt = (s.nt or 0) * math.exp(-(agora - s.dono_t) / 8) + 1 end -- quantas trocas ha pouco (esquece em ~8 s)
    s.dono, s.dono_t, s.cand, s.some_desde, s.h_dono = d, agora, nil, nil, nil
    -- de um jogador para outro: continua seguindo a linha do antigo ate chegar a primeira amostra do novo
    if d == "eu" then s.b, s.segue = nil, false else s.b_em = agora end
end
local function tomar(s, agora) s.o = s.o + 1; definir(s, "eu", agora); s.mudou = true end
local function entregar(s, k, agora) s.o = s.o + 1; definir(s, k, agora) end
-- tempo minimo entre trocas do mesmo inimigo: cresce quando ele esta trocando demais (varios atirando nele ao mesmo tempo)
local function minimo(s, base) local n = s.nt or 0; return n > 3 and math.min(base + 0.5 * (n - 3), 4) or base end

-- mortes que este jogo ja viu, por codigo: quantas vezes morreu (g) e quando
local mortos = {}
-- o que cada jogador contou de cada inimigo nos ultimos segundos (o coop_spawns usa)
local do_jogador = { {}, {}, {}, {} }
function coop_inimigos_jogador(k) return do_jogador[k], mortos end
local function vezes(id) local m = mortos[id]; return m and m.g or 0 end
local function anotar_morte(id, g) mortos[id] = { g = math.max(vezes(id) + 1, g or 0), t = os.clock() } end

-- v88: quanto tempo sem noticia de um inimigo quer dizer que o parceiro parou de contar dele. Parado ou longe ele vem
-- menos vezes (ate a cada 0,3 s): espera 6 vezes o intervalo com que ele vem vindo, entre 1 e 2,5 s. Com 0,8 s fixo,
-- dois pacotes perdidos bastavam, e na internet ruim o inimigo parado trocava de dono dezenas de vezes por minuto.
local function silencio(s) return math.max(1.0, math.min(6 * (s.vao or 0.3), 2.5)) end

-- guarda a amostra de lugar e animacao de quem manda
local function guardar(k, s, it, tp, agora)
    if s.b_de ~= k then s.b, s.b_de, s.segue, s.vao, s.ritmo = nil, k, false, nil, nil end -- outro dono: outro relogio
    local b = s.b
    if not b then b = {}; s.b = b end
    local u = b[#b]
    if u and tp <= u.t then return end
    local m = it.m
    local n = { t = tp, x = it.x, y = it.y, z = it.z, q = it.q, b = m and m[1], m = m and m[2], f = m and m[3] or 0 }
    if u then
        local dt = tp - u.t
        s.vao = math.max(dt, (s.vao or 0) * 0.7)
        if dt > 2.5 then b = {}; s.b = b; s.segue = false; u = nil
        else
            -- estava parado (ia menos vezes) e comecou a andar agora: a espera nao vira passo lento
            if it.p and dt > 0.05 then
                local h = { t = tp - 0.034, x = u.x, y = u.y, z = u.z, q = u.q, b = u.b, m = u.m, f = u.f + (dt - 0.034) * (s.ritmo or 60) }
                b[#b + 1] = h; u, dt = h, 0.034
            end
            n.vx, n.vy, n.vz = (n.x - u.x) / dt, (n.y - u.y) / dt, (n.z - u.z) / dt
            if n.vx * n.vx + n.vz * n.vz > 225 then n.vx, n.vz = 0, 0; n.pulo = true end
            -- velocidade da animacao, medida pelo relogio dele
            if n.b == u.b and n.m == u.m then
                local r = (n.f - u.f) / dt
                if r > 5 and r < 240 then s.ritmo = s.ritmo and (s.ritmo * 0.8 + r * 0.2) or r end
            else s.ritmo = 60 end
        end
    end
    b[#b + 1] = n
    while #b > 14 do table.remove(b, 1) end
    s.b_em = agora
end

-- lugar e animacao no instante T do relogio de quem manda
local function amostra(s, T, frente)
    local b = s.b
    local n = b and #b or 0
    if n == 0 then return nil end
    local u = b[n]
    local x, y, z, q, vx, vz, an, f, vy
    if T >= u.t or n == 1 then
        -- acabou o que chegou: segue reto por pouco tempo, freando
        local e = math.max(0, T - u.t)
        local d = 0.1 * (1 - math.exp(-e / 0.1))
        vx, vy, vz = u.vx or 0, u.vy or 0, u.vz or 0
        x, y, z, q = u.x + vx * d, u.y, u.z + vz * d, u.q
        an, f = u, u.f + math.min(e, (s.vao or 0) > 0.15 and silencio(s) or 0.3) * (s.ritmo or 60) -- parado: a animacao de espera continua
        if e > 0.25 then vx, vz = 0, 0 end
    else
        local i = n - 1
        while i > 1 and b[i].t > T do i = i - 1 end
        local a, c = b[i], b[i + 1]
        local k = (T - a.t) / (c.t - a.t)
        if k < 0 then k = 0 end
        if c.pulo then k = k < 0.5 and 0 or 1 end -- ele foi levado de lugar la: aqui tambem pula, sem deslizar
        x, y, z = a.x + (c.x - a.x) * k, a.y + (c.y - a.y) * k, a.z + (c.z - a.z) * k
        q = k < 0.5 and a.q or c.q
        vx, vy, vz = c.vx or 0, c.vy or 0, c.vz or 0
        local r = s.ritmo or 60
        if a.b == c.b and a.m == c.m then
            an, f = a, a.f + (T - a.t) * r
        else
            -- a animacao nova comecou no meio do caminho
            local volta = c.f - (c.t - T) * r
            if volta >= 0 then an, f = c, volta else an, f = a, a.f + (T - a.t) * r end
        end
        for _ = 1, i - 3 do table.remove(b, 1) end
    end
    -- anda reto e no mesmo passo: compensa o atraso da internet. Virando, parando ou comecando: nao inventa.
    local p = b[#b - 1]
    local conf = 0
    if frente > 0 and u.vx and p and p.vx then
        local dv = math.sqrt((u.vx - p.vx) ^ 2 + (u.vz - p.vz) ^ 2)
        local v = math.sqrt(u.vx * u.vx + u.vz * u.vz)
        conf = v > 0.3 and math.max(0, 1 - 3 * dv / (v + 0.3)) or 0
    end
    s.conf = (s.conf or 0) + (conf - (s.conf or 0)) * (conf < (s.conf or 0) and 0.25 or 0.08)
    s.fvx = (s.fvx or vx) + (vx - (s.fvx or vx)) * 0.2
    s.fvz = (s.fvz or vz) + (vz - (s.fvz or vz)) * 0.2
    local d = frente * s.conf
    return x + s.fvx * d, y, z + s.fvz * d, q, an, f, vy
end

local function longe2(p, a, b, c) return (p.x - a) ^ 2 + (p.y - b) ^ 2 + (p.z - c) ^ 2 end

-- ===== dados que chegaram de um jogador (k) =====
local function num(v) return type(v) == "number" end
-- quem manda (k) ja recebeu o mesmo dano de cada jogador que eu?
local function mesma_conta(k, id, s, it, agora)
    local dr = type(it.dr) == "table" and it.dr or {}
    for j = 1, 4 do
        -- quem nao esta com este inimigo agora nao entra na conta
        local aqui = j == eu_n() or (ativo(j, agora) and do_jogador[j][id] and agora - do_jogador[j][id].t < 2)
        if j ~= k and aqui and (dr[j] or 0) ~= math.floor((j == eu_n() and s.dd_meu or s.dd_dele[j]) or 0) then return false end
    end
    return true
end
local function processar_um(k, it, agora, tp, caiu)
    if type(it) ~= "table" or (it.hp ~= nil and not num(it.hp)) or (it.x ~= nil and not (num(it.x) and num(it.y) and num(it.z))) then return end
    local id = it.id
    local c = id and por_id[id]
    if id then
        local d = do_jogador[k][id]
        if not d then d = {}; do_jogador[k][id] = d end
        d.t, d.hp, d.g, d.k = agora, it.hp, it.g or 0, it.k or d.k
    end
    -- v44: morte que nao achou o inimigo certo pelo codigo (codigo diferente nos dois PCs, ou repetido):
    -- procura o inimigo vivo mais perto do lugar onde ele morreu, so entre os que o parceiro nao conhece
    if it.hp and it.hp <= 0 and it.x then
        local chave = string.format("%s|%d|%d", tostring(id), math.floor(it.x), math.floor(it.z))
        local errado = not minha_cena and not mortos_por_lugar[chave] and vezes(id) == 0 and not c
        if errado then
            local melhor, md, sm = nil, 12.25, nil -- ate 3,5 m
            for _, x in ipairs(todos_ctx) do
                local d = do_jogador[k][x.id]
                local sx = S[x.id]
                if x.v > 0 and sx and sx.desde and agora - sx.desde > 3 and (not d or agora - d.t > 3 or repetidos[x.id]) then
                    local p = ler_pos(x.c)
                    local dd = p and longe2(p, it.x, it.y, it.z) or 1e9
                    if dd < md then melhor, md, sm = x, dd, st(x.id) end
                end
            end
            if melhor then
                mortos_por_lugar[chave] = true
                matar(sm, melhor.c, ler_hp(melhor.c))
                sm.morte_parceiro, sm.mp_t = sm.morte_parceiro or frame, sm.mp_t or agora
                sm.morto_remoto = sm.morto_remoto or agora
            end
        end
    end
    if c and not (it.lg and (caiu or agora - resetado_em < 8)) then
        local s = st(id)
        -- posse: vale o maior numero; no empate, o menor jogador
        local w = it.d and k or it.w
        if not it.lg and num(it.o) and (w == 1 or w == 2 or w == 3 or w == 4) then
            local quem = w == eu_n() and "eu" or w
            if it.o > s.o or not s.dono then s.o = math.max(s.o, it.o); definir(s, quem, agora)
            elseif it.o == s.o and w < dono_n(s) then definir(s, quem, agora) end
            if s.dono == k then s.h_dono = it.h end
        end
        if it.k then s.k_de[k] = it.k end
        -- v98: voce esta numa cutscene, e este inimigo pode ser um ator dela: o tiro e a morte que vem do parceiro esperam a cena
        -- acabar (o dano vem somado e a morte se repete no pacote, entao nada se perde)
        if minha_cena then return end
        local hp = ler_hp(c)
        local atual = hp and ler_vida(hp)
        local gd, gm = it.g or (it.hp and it.hp <= 0 and 1 or 0), vezes(id)
        local mata = false
        if atual and atual > 0 and it.hp then
            if it.hp <= 0 then
                -- morreu la. So vale para o mesmo inimigo: se este codigo ja morreu aqui tantas vezes quanto la,
                -- o de agora e um novo (onda) e fica
                mata = gd > gm
            elseif gd > gm then
                if s.g_igual[k] and agora - s.g_igual[k] < 3 then mata = true -- la ja morreu e nasceu outro
                else mortos[id] = { g = gd, t = -1000 } end -- primeiro contato: acerta a conta
            elseif gd == gm then s.g_igual[k] = agora end
        end
        -- dano somado: cada jogador manda quanto dano ELE deu no total (dd); a diferenca de cada um entra uma vez so
        local dd_delta = nil
        if type(it.dd) == "number" then
            local ja = s.dd_dele[k]
            if ja and it.dd >= ja then dd_delta = it.dd - ja end
            s.dd_dele[k] = it.dd
            if dd_delta and dd_delta > 0 then
                local rec = s.dd_rec[k]
                s.dd_rec[k] = { t = agora, n = (rec and agora - rec.t < 3 and rec.n or 0) + dd_delta }
            end
        end
        if mata then
            morte_do_parceiro(id, s, c, hp)
            s.morte_parceiro, s.mp_t, s.g_morte = s.morte_parceiro or frame, s.mp_t or agora, gd
            s.ultimo_hp, s.esperado_ate = 0, frame + 3
            danos = danos + 1
        elseif atual and atual > 0 and it.hp and it.hp > 0 and gd >= gm then -- gd < gm: ele ainda fala do que ja morreu aqui
            local tira = dd_delta or math.max(0, atual - it.hp)
            -- um tiro meu neste mesmo quadro ainda nao foi contado (a conta e no laco dos inimigos, logo depois): a vida de antes
            -- dele continua valendo como referencia, senao o meu dano sumia da conta dos outros
            local ref = math.max(s.ultimo_hp or atual, atual)
            if tira > 0 then
                if tira >= atual then
                    -- o seu dano + o dele passou da vida: morre aqui tambem (antes de chegar o pacote com vida 0)
                    morte_do_parceiro(id, s, c, hp)
                    s.morte_parceiro, s.mp_t = s.morte_parceiro or frame, s.mp_t or agora
                    s.ultimo_hp = 0
                else
                    if not pcall(function() hp:call("addDamage", tira) end) then
                        pcall(function() hp:call("set_CurrentHitPoint", atual - tira) end)
                    end
                    s.ultimo_hp = ref - tira
                end
                s.esperado_ate = frame + 3
                danos = danos + 1
                s.vida_dif = nil
            elseif it.d and s.dono == k and it.hp ~= atual and ref == atual and mesma_conta(k, id, s, it, agora)
                and ((s.mx or 0) < 5000 or (coop_aleatorio_classe and coop_aleatorio_classe(id) ~= nil)) -- chefe de verdade tem fases: so os sorteados
                and (not s.k_de[k] or s.k_de[k] == s.k) then
                -- v87: ele ja contou os tiros de todos, os mesmos que eu, e mesmo assim a vida esta diferente (inimigo que se cura,
                -- fogo, armadilha): depois de 0,7 s vale a de quem manda
                s.vida_dif = s.vida_dif or agora
                if agora - s.vida_dif > 0.7 then
                    pcall(function() hp:call("set_CurrentHitPoint", it.hp) end)
                    s.ultimo_hp, s.vida_dif, s.esperado_ate = it.hp, nil, frame + 3
                end
            elseif s.dono == k then s.vida_dif = nil end
        elseif it.hp and it.hp <= 0 and atual and atual <= 0 and s.morte_parceiro and not morte_processada(c) then
            morte_do_parceiro(id, s, c, hp)
        end
        if it.hp and it.hp <= 0 and (mata or (atual and atual <= 0)) then
            s.morto_remoto = s.morto_remoto or agora
        end
        -- lugar e animacao de quem manda (vale tambem para a queda, depois de morto)
        if it.d and it.x and s.dono == k then guardar(k, s, it, tp, agora) end
        if it.m and (it.hp or 1) <= 0 then s.anim = { it.m[1], it.m[2], it.m[3], t = agora } end
    end
end

local function processar_remoto(k, r, chegada)
    if not r then return end
    local agora = os.clock()
    local R = rede[k]
    local tp = type(r.t) == "number" and r.t or agora
    if R.t and tp < R.t and R.t - tp < 3 then return end -- v87: pacote atrasado, ja passou
    if R.t and (tp < R.t or tp - R.t > 3) then R.off = nil; for _, s in pairs(S) do if s.b_de == k then s.b = nil end end end
    local dif = (chegada or agora) - tp
    if not R.off or dif < R.off or dif - R.off > 1 then R.off = dif
    else R.off = R.off + math.min((dif - R.off) * 0.004, 0.0005) end
    local sobra = dif - R.off
    R.jit = R.jit + (sobra - R.jit) * (sobra > R.jit and 0.5 or 0.01)
    if R.t and tp > R.t then
        local v = tp - R.t
        -- pacote perdido no caminho: enquanto acontece, espera um pacote a mais (assim a falta de um nao aparece)
        R.falta = R.falta * 0.99 + (v > R.iv * 1.6 and 0.01 or 0)
        R.iv = R.iv * 0.95 + math.min(v, 0.1) * 0.05
    end
    local alvo_atraso = math.max(0.035, math.min(R.iv * (1 + math.min(1, R.falta * 60)) + R.jit + 0.004, 0.18))
    R.atraso = R.atraso + math.max(-0.0007, math.min(0.002, alvo_atraso - R.atraso))
    R.t, R.chegou = tp, agora
    local en = type(r.en) == "table" and r.en or {}
    if en[1] ~= PROTO then return end -- outra versao do mod: nao mexe nos inimigos
    R.pausa = en[2] == 1
    if en[3] == 1 then R.caido = R.caido or agora else R.caido = nil end
    R.mc = r.mc == 1
    if num(r.x) and num(r.y) and num(r.z) then R.pos = { r.x, r.y, r.z } end
    local caiu = type(r.rv) == "table" and r.rv[2] == 2 -- ele esta em game over: o jogo dele vai voltar atras
    for _, it in ipairs(type(r.e) == "table" and r.e or {}) do
        local ok, e = pcall(processar_um, k, it, agora, tp, caiu)
        if not ok then coop_inimigos_erro = tostring(e) end
    end
end

function coop_teste_remoto(r, k) processar_remoto(k or (coop_slot_teste and coop_slot_teste()) or 2, r) end

-- ===== pacote que sai (o posicao.lua chama no quadro em que grava) =====
local n_env = 0
local vivos_agora = {}   -- { id, c, s, v, k } deste quadro
local leon_vivo = true
local function montar_lista()
    n_env = n_env + 1
    local l, agora = {}, os.clock()
    local ativo_ = alguem_ativo(agora)
    if not ativo_ and n_env % 10 ~= 0 then return l end -- sozinho: so um sinal de vez em quando
    for i, x in ipairs(vivos_agora) do
        local id, c, s, v = x.id, x.c, x.s, x.v
        local vez = n_env + i
        if v <= 0 then
            -- vida zero so vira morte no pacote depois de 4 quadros (alguns zeram e voltam: parasita saindo da cabeca)
            local dq = frame - (s.morto_em or frame)
            local certo = dq >= 4 or s.morte_parceiro or s.proc
            if dq < 40 or vez % 8 == 0 then
                local it = { id = id, hp = certo and 0 or 1, dd = math.floor(s.dd_meu or 0), g = vezes(id), o = s.o, w = dono_n(s) }
                if not certo then it.g = vezes(id) - 1 end
                if s.dono == "eu" and dq < 180 then
                    local pe, lay = ler_pos(c), camada(s, c)
                    if pe then it.d, it.x, it.y, it.z = 1, r3(pe.x), r3(pe.y), r3(pe.z) end
                    if lay then pcall(function() it.m = { ler_banco(lay), ler_mot(lay), r3(ler_quadro(lay)) } end) end
                end
                l[#l + 1] = it
            end
        elseif s.dono == "eu" and not repetidos[id] then
            local env = s.env
            if not env then env = { ate = 0, n = -100 }; s.env = env end
            local perto = not s.dist_dele or s.dist_dele < 45
            local quieto = agora > env.ate
            local cada = perto and (quieto and 6 or 1) or (quieto and 8 or 4)
            -- parado: olha a cada 2 pacotes se voltou a andar
            if n_env - env.n >= cada or (quieto and perto and vez % 2 == 0) or s.mudou then
                local pe, q = ler_pos(c), ler_rot(c)
                local lay = camada(s, c)
                local b, m, f
                if lay then pcall(function() b, m, f = ler_banco(lay), ler_mot(lay), ler_quadro(lay) end) end
                local e = env.it
                local mexeu = not e or math.abs(pe.x - e.x) + math.abs(pe.y - e.y) + math.abs(pe.z - e.z) > 0.015 or (e.m and (e.m[1] ~= b or e.m[2] ~= m))
                    or (q and e.q and math.abs(q.x * e.q[1] + q.y * e.q[2] + q.z * e.q[3] + q.w * e.q[4]) < 0.9995) or e.hp ~= v
                if mexeu then
                    if quieto and e then env.acordou = n_env end
                    env.ate = agora + 0.4
                end
                if mexeu or s.mudou or n_env - env.n >= cada then
                    local it = { id = id, hp = v, dd = math.floor(s.dd_meu or 0), d = 1, o = s.o, x = r3(pe.x), y = r3(pe.y), z = r3(pe.z) }
                    if q then it.q = { r3(q.x), r3(q.y), r3(q.z), r3(q.w) } end
                    if b and m then it.m = { b, m, r3(f or 0) } end
                    if env.acordou and n_env - env.acordou < 3 then it.p = 1 end
                    local dr, tem = {}, false
                    for j = 1, 4 do dr[j] = math.floor(s.dd_dele[j] or 0); if dr[j] > 0 then tem = true end end
                    if tem then it.dr = dr end -- o dano de cada um que eu ja contei
                    local g = vezes(id); if g > 0 then it.g = g end
                    if s.h then it.h = s.h end
                    if s.hit_t and agora - s.hit_t < 0.5 then it.c = 1 end
                    if x.k and (n_env - (s.k_env or -100) >= 15 or s.mudou) then it.k, s.k_env = x.k, n_env end
                    env.it, env.n, s.mudou = it, n_env, nil
                    l[#l + 1] = it
                end
            end
        else
            -- quem segue so manda a vida e o dano que deu (na hora se mudou, senao 5 vezes por segundo)
            local dd = math.floor(s.dd_meu or 0)
            if s.dd_env ~= dd or s.o_env ~= s.o then s.dd_env, s.o_env, s.rep_ate = dd, s.o, agora + 0.3 end
            if agora < (s.rep_ate or 0) or vez % 6 == 0 then
                local it = { id = id, hp = v, dd = dd, o = s.o, w = dono_n(s) }
                local g = vezes(id); if g > 0 then it.g = g end
                if s.h then it.h = s.h end
                if x.k and vez % 18 == 0 then it.k = x.k end
                l[#l + 1] = it
            end
        end
    end
    -- mortes antigas: alguem perto ainda ve vivo um inimigo que aqui ja morreu e sumiu
    if ativo_ and leon_vivo and n_env % 10 == 0 and agora - resetado_em > 8 and coop_jogo_estavel then
        local ja = {}
        for k = 1, 4 do
            local J = ativo(k, agora) and coop_jogador and coop_jogador(k)
            if J and coop_jogo_estavel(J.r or {}, 60) then
                for id, d in pairs(do_jogador[k]) do
                    local m = mortos[id]
                    if m and not ja[id] and m.t > 0 and agora - d.t < 1 and (d.hp or 0) > 0 and not por_id[id] and m.g > d.g then ja[id] = true; l[#l + 1] = { id = id, hp = 0, g = m.g, lg = 1 } end
                end
            end
        end
    end
    return l
end
-- um erro aqui nunca pode segurar o pacote inteiro (o seu Leon sumiria da tela dele)
function coop_lista_inimigos()
    local ok, l = pcall(montar_lista)
    if ok then return l end
    coop_inimigos_erro = tostring(l)
    return {}
end
coop_extras = coop_extras or {}
coop_extras.mc = function() return coop_modo_chefe and 1 or 0 end
coop_extras.en = function() return { PROTO, (minha_pausa or minha_cena) and 1 or 0, caido_desde and 1 or 0 } end

-- ===== a cada quadro =====
local seq_processado, mortes_mudou = {}, false
local function unico(n) return sdk.get_managed_singleton(n) end
local function anotar_queda(id, s, c, dq)
    -- v31: anota a animacao de cada inimigo nos primeiros 2 s depois da morte (coop/mortes.json)
    local lay = camada(s, c)
    local b, m, f = "?", "?", "?"
    if lay then pcall(function() b, m, f = ler_banco(lay), ler_mot(lay), r3(ler_quadro(lay)) end) end
    local tipo = tipo_de(s, c)
    -- morte de verdade aqui (nao foi o parceiro nem o script): aprende a queda desse tipo
    if dq == 15 and not s.morte_parceiro and not s.matou and type(b) == "number" and type(m) == "number"
        and b ~= 0 and not quedas[tipo] and tipo ~= "?" then
        quedas[tipo] = { b, m }
        pcall(function() json.dump_file("coop/quedas.json", quedas) end)
    end
    mortes_log[#mortes_log + 1] = string.format("%s %s +%d dono=%s anim=%s/%s quadro=%s", id:sub(1, 8), tipo, dq, tostring(s.dono), tostring(b), tostring(m), tostring(f))
    if #mortes_log > 300 then table.remove(mortes_log, 1) end
    mortes_mudou = true
end
local function morrendo(s, c) -- esta tocando alguma animacao de morte?
    local lay = camada(s, c)
    local bk = nil
    if lay then pcall(function() bk = ler_banco(lay) end) end
    return bk ~= nil and (banco_morte(bk, quedas[tipo_de(s, c)]) or (s.queda_mot ~= nil and bk == s.queda_mot[1])), bk
end
-- morto pelo parceiro: confere que o jogo daqui terminou a morte; se ele continua agindo, da o golpe de verdade
local function conferir_morto(id, s, c, hp)
    if s.proc or minha_cena then return end -- v98: nada de golpe nem de tirar do jogo no meio de uma cutscene
    local dq = frame - s.morto_em
    if dq > 10 and dq % 5 == 0 then s.proc = morte_processada(c); if s.proc then return end end
    if (s.mx or 0) >= GRANDE or s.chefe then
        -- chefe e minichefe: insiste no golpe mesmo que o parceiro ja tenha parado de contar
        if dq % 10 == 0 and os.clock() - s.morto_t < 20 then morte_do_parceiro(id, s, c, hp) end
        return
    end
    if dq > 10 and not s.reforcou then
        if morrendo(s, c) then s.reforcou = true
        else
            -- a vida ja esta em zero e nada mudou: sobe para 1 e volta a 0, para o jogo perceber a morte
            s.reforcou, s.matou = true, true
            pcall(function() hp:call("set_CurrentHitPoint", 1) end)
            pcall(function() hp:call("set_CurrentHitPoint", 0) end)
            conferir_morte(c)
        end
    end
    -- v79: morto pelo parceiro mas ainda AGINDO aqui (o soldado da ilha com RPG continuava atirando). Depois de
    -- ~0,7 s leva o mesmo golpe dos inimigos grandes (um tiro de verdade com dano maior que a vida).
    if os.clock() - s.mp_t >= 0.67 and dq % 5 == 0 then
        local g = G2[id]
        if not g then g = { n = 0, t = -10 }; G2[id] = g end
        if g.n < 3 and os.clock() - g.t >= 1.0 then
            local caindo, bk = morrendo(s, c)
            if bk and not caindo then
                g.t = os.clock()
                if not (golpear(s, c, hp) == false and sem_modelo) then g.n = g.n + 1 end
            end
        elseif g.n >= 3 and os.clock() - g.t > 3 and not s.resolvido and not s.preso then
            -- nem o golpe resolveu e ele continua agindo: sai do jogo, para nao ficar um morto andando
            if not morrendo(s, c) then s.resolvido = true; pcall(function() c:call("eliminate") end); sumiram = sumiram + 1 end
        end
    end
end

local colado, colado_novo, colado_d = nil, nil, 1e9 -- o inimigo mais perto de mim enquanto estou agarrado
-- este jogador tem este inimigo vivo no jogo dele e pode mandar nele agora?
local function tem_ele(k, id, s, agora)
    if not ativo(k, agora) or rede[k].pausa then return false end
    local d = do_jogador[k][id]
    return d ~= nil and agora - d.t < math.max(1.5, silencio(s)) and (d.hp or 0) > 0
end
local function dist_de(k, pe) local p = rede[k].pos; return p and math.sqrt(longe2(pe, p[1], p[2], p[3])) or 1e9 end
-- quem esta caido (ha mais de 1 s) nao puxa inimigo: conta como longe, e os que estavam com ele vao para quem esta de pe
local function fora_da_luta(k, agora) local c; if k == eu_n() then c = caido_desde else c = rede[k].caido end; return c ~= nil and agora - c > 1 end
-- chefao: um dono so durante a luta, o de menor numero que pode mandar (o host, se ele estiver na luta)
local function mestre(id, s, agora)
    local reserva = nil
    for k = 1, 4 do
        if k == eu_n() or tem_ele(k, id, s, agora) then
            if not fora_da_luta(k, agora) then return k end
            reserva = reserva or k
        end
    end
    return reserva or eu_n()
end
local function decidir_dono(id, s, pe, agora)
    local dl = math.sqrt(longe2(pe, eu_pos[1], eu_pos[2], eu_pos[3]))
    s.dist, s.dist_dele = dl, nil
    for k = 1, 4 do if ativo(k, agora) then local d = dist_de(k, pe); if not s.dist_dele or d < s.dist_dele then s.dist_dele = d end end end
    if not s.dist_dele then definir(s, "eu", agora); return end -- ninguem mais aqui
    if fora_da_luta(eu_n(), agora) then dl = dl + 1000 end
    -- o melhor dos outros, e quantos estao na minha frente na fila para assumir
    local mk, md, frente = nil, nil, 0
    for k = 1, 4 do
        if k ~= eu_n() and k ~= s.dono and tem_ele(k, id, s, agora) then
            local d = dist_de(k, pe) + (fora_da_luta(k, agora) and 1000 or 0)
            if not md or d < md then mk, md = k, d end
            if d < dl - 0.5 or (d < dl + 0.5 and k < eu_n()) then frente = frente + 1 end
        end
    end
    if not s.dono then
        s.dono, s.dono_t, s.b_em = (mk and md < dl) and mk or "eu", agora, agora
        return
    end
    if minha_pausa or minha_cena then return end
    if s.dono ~= "eu" then
        -- o dono saiu, parou, esta em cena, nao tem este inimigo ou parou de contar dele: assume quem esta mais perto; os outros
        -- so se ele nao assumir
        if not tem_ele(s.dono, id, s, agora) and agora - s.dono_t > 0.5 or agora - math.max(s.b_em or 0, s.dono_t) > silencio(s) then
            s.some_desde = s.some_desde or agora
            if agora - s.some_desde >= frente * 0.4 then tomar(s, agora) end
            return
        end
        s.some_desde = nil
        if s.preso and s.h_dono ~= 2 and id == colado then tomar(s, agora) -- so o que esta me segurando (o mais colado)
        elseif s.chefao and s.h_dono ~= 2 and agora - s.dono_t > 1 and mestre(id, s, agora) == eu_n() then tomar(s, agora) end
        return
    end
    -- eu mando: so quem manda entrega (assim nunca dois decidem diferente)
    local caido = fora_da_luta(eu_n(), agora)
    if not mk or s.h == 2 or (s.h and not caido) or agora - s.dono_t < minimo(s, 1.5) then s.cand = nil; return end
    if s.chefao then
        local m = mestre(id, s, agora)
        if m ~= eu_n() then entregar(s, m, agora) end
        return
    end
    if dl > 1.6 and md + math.max(0.8, math.min(0.4 * dl, 5)) < dl then
        if s.cand ~= mk then s.cand, s.cand_em = mk, agora end
        if agora - s.cand_em >= 0.4 or caido then entregar(s, mk, agora) end
    else s.cand = nil end
end

-- voce esta agarrado? quem esta em cima de voce (ate 2,2 m) fica com o jogo daqui, o script nao encosta nele
-- (TargetJacked: voce esta dando um golpe corpo a corpo que prende o inimigo, como o suplex)
local PB = "chainsaw.PlayerBaseContext"
local p_preso, p_agarrado, p_golpe = metodo(PB, "get_IsJacked"), metodo(PB, "get_IsInGrappleDamage"), metodo(PB, "get_TargetJacked")
local function ler_preso(ctxp)
    preso = false
    if ctxp then pcall(function() preso = p_preso(ctxp) == true or p_agarrado(ctxp) == true or p_golpe(ctxp) == true end) end
end
local function em_cima(c)
    if not preso or not eu_pos then return false end
    local p = ler_pos(c)
    local d = p and longe2(p, eu_pos[1], eu_pos[2], eu_pos[3]) or 1e9
    return d < 4.84, d
end

-- acertei um inimigo de outro: assumo na hora, a nao ser que ele esteja segurando alguem, seja chefao, ou tenha trocado de dono
-- agora ha pouco. Se o dono tambem esta acertando ele (h = 1), espera mais: senao a posse iria e voltaria a cada tiro
local function pode_assumir(s, agora)
    return not s.chefao and s.h_dono ~= 2 and agora - s.dono_t >= minimo(s, s.h_dono == 1 and 1.2 or 0.4)
end
local function quadro()
    local cm = unico("chainsaw.CharacterManager")
    local lista = cm and cm:call("get_EnemyContextList")
    if not lista then vivos_agora = {}; pcall(conferir_area, nil); return end
    local agora = os.clock()
    if coop_novos then coop_novos(seq_processado, function(k, r, J) processar_remoto(k, r, J.chegou) end) end
    local ctxp = cm:call("getPlayerContextRef")
    pcall(conferir_area, ctxp)
    coop_modo_chefe_dele = false
    for k = 1, 4 do local R = rede[k]; if k ~= eu_n() and R.mc and agora - (R.chegou or -100) < 10 then coop_modo_chefe_dele = k end end
    if coop_caido and coop_caido() then caido_desde = caido_desde or agora else caido_desde = nil end
    local eu = ctxp and ler_pos(ctxp)
    eu_pos = eu and { eu.x, eu.y, eu.z } or nil
    if frame % 3 == 0 then
        local ok, v = pcall(function() return unico("share.PauseManager"):call("isPaused()") end)
        minha_pausa = ok and v == true
        ok, v = pcall(function() return unico("chainsaw.GuiManager"):call("get_IsPlayingEvent") end)
        minha_cena = ok and v == true
        no_barco = false
        if ctxp then
            pcall(function() no_barco = ctxp:call("get_IsBoat") == true end)
            pcall(function() leon_vivo = ctxp:call("get_HitPoint"):call("get_CurrentHitPoint") > 0 end)
        end
    end
    ler_preso(ctxp)
    local n = lista:call("get_Count")
    -- escolhe um contexto por codigo: com um corpo antigo e um inimigo novo do mesmo codigo, vale o vivo
    local novos, rep, por, vagas = {}, {}, {}, {}
    for i = 0, n - 1 do
        local c = lista:call("get_Item", i)
        local e = c and ficha(c)
        local v = e and not e.fora and e.hp and ler_vida(e.hp)
        if v then
            local x = { id = e.id, c = c, v = v, k = e.k, hp = e.hp }
            novos[#novos + 1] = x
            local o = por[e.id]
            if not o then vagas[#vagas + 1] = x; por[e.id] = x; x.n = #vagas
            elseif o.v <= 0 and v > 0 then x.n = o.n; vagas[o.n] = x; por[e.id] = x
            elseif v > 0 then rep[e.id] = true end
        end
    end
    todos_ctx, repetidos = novos, rep
    local mapa = {}
    for id, x in pairs(por) do mapa[id] = x.c end
    por_id = mapa
    local vivos = 0
    meus, dele = 0, 0
    local grandes_novo = frame % 10 == 0 and {} or nil
    for i, x in ipairs(vagas) do
        local id, c, v, hp = x.id, x.c, x.v, x.hp
        local s = st(id)
        -- outro inimigo com o mesmo codigo (onda, sorteio): comeca do zero (a conta de mortes e a posse ficam). As
        -- animacoes que o anterior tinha nao valem para este
        local ca = c:get_address()
        if (v > 0 and s.morto_em) or (s.ca and s.ca ~= ca) then
            if s.ca == ca and s.q_visto == frame - 1 then
                -- o MESMO inimigo voltou a ter vida (parasita que sai do corpo, golpe do script): essa morte nao conta
                local m = mortos[id]
                if m then m.g = math.max(0, m.g - 1) end
            else G[id], G2[id] = nil, nil end
            s = { o = s.o, dono = s.dono, dono_t = s.dono_t, b_em = agora, dd_dele = {}, dd_rec = {}, k_de = {}, g_igual = {} }
            S[id] = s
        end
        x.s, s.k, s.visto, s.ca, s.q_visto = s, x.k, agora, ca, frame
        s.desde = s.desde or agora
        eh_chefe(s, c, hp, v)
        if grandes_novo and (s.mx or 0) >= GRANDE then pcall(function() grandes_novo[c:call("get_BodyGameObject"):get_address()] = true end) end
        -- v92: a copia da explosao dele tirou vida mesmo com o dano zerado: devolve (o dano certo vem no pacote)
        if s.copia then
            if v > 0 and s.ultimo_hp and v < s.ultimo_hp then
                local volta = math.min(s.ultimo_hp - v, s.copia.dano)
                if pcall(function() hp:call("set_CurrentHitPoint", v + volta) end) then v = v + volta; x.v = v end
                s.copia = nil
            elseif frame - s.copia.q > 3 then s.copia = nil end
        end
        -- voce tirou vida dele (nao veio do parceiro)
        if s.ultimo_hp and v < s.ultimo_hp then
            s.dd_meu = (s.dd_meu or 0) + (s.ultimo_hp - v)
            s.hit_t = agora
            -- quem acertou por ultimo manda, para a reacao ao tiro aparecer nos dois. Se ele esta segurando o parceiro,
            -- ou acabou de trocar de dono, a reacao toca so aqui por um instante
            if s.dono and s.dono ~= "eu" and v > 0 then
                if pode_assumir(s, agora) then tomar(s, agora) else s.reage_ate, s.quer_ate = agora + 0.5, agora + 0.6 end
            end
        end
        if not (s.esperado_ate and frame <= s.esperado_ate and v > (s.ultimo_hp or v)) then s.ultimo_hp = v end
        if s.quer_ate then -- o seu tiro chegou logo depois de uma troca: assume assim que der
            if agora > s.quer_ate or s.dono == "eu" or v <= 0 then s.quer_ate = nil
            elseif pode_assumir(s, agora) then s.quer_ate = nil; tomar(s, agora) end
        end
        if v <= 0 then
            if not s.morto_em then s.morto_em, s.morto_t = frame, agora; anotar_morte(id, s.g_morte) end
            local dq = frame - s.morto_em
            if s.morte_parceiro then conferir_morto(id, s, c, hp)
            elseif dq % 30 == 5 and not s.proc then s.proc = morte_processada(c) end
            if dq == 0 or dq == 5 or dq == 15 or dq == 30 or dq == 60 or dq == 120 then anotar_queda(id, s, c, dq) end
            if s.morto_remoto and not s.resolvido and not s.chefe and not minha_cena and agora - s.morto_remoto > 1.5 then
                if not s.proc and not morte_processada(c) then
                    if cfg.sumir then pcall(function() c:call("eliminate") end); sumiram = sumiram + 1; s.resolvido = true end
                else caidos = caidos + 1; s.resolvido = true end
            end
        else
            vivos = vivos + 1
            local dc
            s.preso, dc = em_cima(c)
            if s.preso and dc < colado_d then colado_novo, colado_d = id, dc end
            s.h = s.preso and 2 or (s.hit_t and agora - s.hit_t < 1.5 and 1) or nil
            if eu and (not s.dono or s.preso or (frame + i) % 6 == 0) then
                local pe = ler_pos(c)
                if pe then decidir_dono(id, s, pe, agora) end
            end
            if not s.dono then s.dono, s.dono_t = "eu", agora end
            if s.dono == "eu" then meus = meus + 1 else dele = dele + 1 end
            if cfg.vida then
                local pe = ler_pos(c)
                local t = pe and draw.world_to_screen(Vector3f.new(pe.x, pe.y + 1.9, pe.z))
                if t then draw.text(tostring(v), t.x - 10, t.y, s.dono == "eu" and 0xAA5555FF or 0xAAFFAA55) end
            end
        end
    end
    vivos_agora = vagas
    colado, colado_novo, colado_d = colado_novo, nil, 1e9
    if grandes_novo then coop_inimigos_grandes = grandes_novo end
    if mortes_mudou and (frame + 60) % 180 == 0 then
        mortes_mudou = false
        pcall(function() json.dump_file("coop/mortes.json", mortes_log, -1) end)
    end
    if tipos_mudou and frame % 120 == 0 then
        tipos_mudou = false
        pcall(function() json.dump_file("coop/tipos.json", tipos_vistos) end)
    end
    if frame % 600 == 0 then -- esquece quem saiu ha mais de 1 minuto
        for id, s in pairs(S) do if agora - (s.visto or 0) > 60 then S[id], G[id], G2[id] = nil, nil, nil end end
        for k = 1, 4 do for id, d in pairs(do_jogador[k]) do if agora - d.t > 30 then do_jogador[k][id] = nil end end end
        for a, e in pairs(fichas) do if e.f < frame - 1 then fichas[a] = nil end end
    end
    if not coop_hud_limpo and frame % 10 == 0 then
        txt = string.format("inimigos: %d vivos  |  voce (P%d) controla %d, os outros %d  |  danos deles %d  |  cairam %d  |  sumiram %d",
            vivos, eu_n(), meus, dele, danos, caidos, sumiram) .. (modo_chefe() and "  |  MODO CHEFE" or "")
    end
end

re.on_frame(function()
    frame = frame + 1
    local ok, e = pcall(quadro)
    if not ok then txt = "inimigos erro: " .. tostring(e); coop_inimigos_erro = tostring(e) end
    if not coop_hud_limpo then draw.text(txt, 20, 80, 0xFF5555FF) end
    -- ping (ida e volta ate o PC de cada jogador), medido pelo exe
    if (frame + 4) % 15 == 0 then -- v53: desencontrado das outras tarefas periodicas
        local pj = json.load_file("coop/ping.json")
        if pj then
            local p = tonumber(pj.ping) or -1
            pings = type(pj.j) == "table" and pj.j or {}
            if p < 0 then
                ping_txt, ping_cor = "ping: sem conexao com ninguem", 0xFF5555FF
            else
                ping_txt = string.format("ping: %d ms  (o pior)", p)
                ping_cor = p < 60 and 0xFF55FF55 or (p < 120 and 0xFF55FFFF or 0xFF5555FF)
            end
        end
    end
    coop_ping_txt, coop_ping_cor = ping_txt, ping_cor
    if ping_txt and not coop_hud_limpo then draw.text(ping_txt, 20, 100, ping_cor) end
end)

-- seguir: o inimigo e de outro jogador e ha amostras (do dono, ou do dono anterior enquanto as do novo nao chegam)
local function pode_seguir(id, s, agora, c)
    return s.dono ~= "eu" and s.b and s.b_em and rede[s.b_de].off and agora - s.b_em < silencio(s) and not s.morto_em and not s.preso and not s.chefe
        and not repetidos[id] and not em_cima(c)
end

-- a amostra do quadro: calculada uma vez e usada na animacao e no lugar
local function do_quadro(s, agora)
    if s.am_q == frame then return end
    s.am_q = frame
    local R = rede[s.b_de]
    local ping = tonumber(pings[s.b_de]) or 0
    local frente = s.chefao and 0 or math.min(R.atraso + (ping > 0 and math.min(ping, 400) or 0) / 2000, 0.12)
    s.ax, s.ay, s.az, s.aq, s.an, s.af, s.avy = amostra(s, agora - R.off - R.atraso, frente)
end

-- lugar e direcao dos inimigos em que outro jogador manda
local ultimo_t = nil
local function seguir_lugar(x, s, agora, dt, some, gira, sobe)
    local c = x.c
    do_quadro(s, agora)
    local tx, ty, tz, q, vy = s.ax, s.ay, s.az, s.aq, s.avy
    local tr = tx and corpo_tr(c)
    if not tr then return end
    local p = tr_pos(tr)
    -- a diferenca do momento em que passou a seguir some em ~0,3 s; dai em diante anda na linha do parceiro
    if not s.segue or frame - (s.seg_q or 0) > 3 then
        s.segue, s.ex, s.ez = true, p.x - tx, p.z - tz
        s.conf, s.fvx, s.fvz, s.ux = 0, nil, nil, nil
    end
    s.seg_q = frame
    -- pacote que faltou ou atrasou: o caminho previsto e o certo nao se encontram; a sobra some aos poucos
    if s.ux and s.fvx then
        local ax, az = s.ux + s.fvx * dt - tx, s.uz + s.fvz * dt - tz
        local m = math.sqrt(ax * ax + az * az)
        if m > 0.02 and m < 3 then local k = (m - 0.02) / m; s.ex, s.ez = s.ex + ax * k, s.ez + az * k end
    end
    s.ux, s.uz = tx, tz
    local d = math.sqrt(s.ex * s.ex + s.ez * s.ez)
    if d > 30 and (repetidos[x.id] or s.k_de[s.b_de] ~= s.k) then s.segue = false; return end
    if d > 0.001 then
        local novo = d * some
        if s.chefao then novo = math.max(novo, d - 8 * dt) -- chefao: nunca pula
        elseif d > 8 or (d > 1.5 and c:call("get_IsInsideCameraMain") == false) then novo = 0 -- longe demais, ou fora da tela: acerta de uma vez
        else novo = math.max(novo, d - 12 * dt) end
        local cx, cz = s.ex * novo / d - s.ex, s.ez * novo / d - s.ez
        -- acertar para tras enquanto ele anda para frente: so segura o passo, nunca anda de costas (com 4 donos possiveis a linha
        -- troca mais vezes, e era essa a tremida que aparecia a cada troca)
        if d < 1.2 and not s.chefao and s.fvx then
            local mx, mz = s.fvx * dt, s.fvz * dt
            local mv = math.sqrt(mx * mx + mz * mz)
            local a = mv > 0.3 * dt and (cx * mx + cz * mz) / mv or 0
            if a < -0.85 * mv then local k = 0.85 * mv / -a; cx, cz = cx * k, cz * k end
        end
        s.ex, s.ez = s.ex + cx, s.ez + cz
    end
    local nx, nz, ny = tx + s.ex, tz + s.ez, p.y
    -- altura: no chao fica a do jogo daqui; escada, telhado, pulo e voo seguem a do parceiro (sem inventar altura)
    local dy = ty - p.y
    if math.abs(vy or 0) > 0.8 or math.abs(dy) > 0.25 then s.y_ate = frame + 12 end
    if s.y_ate and frame <= s.y_ate and math.abs(dy) > 0.02 then ny = p.y + dy * sobe end
    if math.abs(nx - p.x) + math.abs(nz - p.z) + math.abs(ny - p.y) > 0.004 then
        p.x, p.y, p.z = nx, ny, nz
        tr:call("set_Position", p)
    end
    if q then
        local r = tr_rot(tr)
        if math.abs(r.x * q[1] + r.y * q[2] + r.z * q[3] + r.w * q[4]) < 0.99998 then tr:call("set_Rotation", nlerp(r, q[1], q[2], q[3], q[4], gira)) end
    end
end

re.on_pre_application_entry("LateUpdateBehavior", function()
    if minha_pausa or minha_cena then return end
    local agora = os.clock()
    local dt = ultimo_t and (agora - ultimo_t) or 0.016
    ultimo_t = agora
    if dt <= 0 or dt > 0.1 then dt = 0.016 end
    local some, gira, sobe = math.exp(-dt / 0.12), 1 - math.exp(-dt * 22), 1 - math.exp(-dt * 14)
    for _, x in ipairs(vivos_agora) do
        local s = x.s
        if s and pode_seguir(x.id, s, agora, x.c) then
            local ok, e = pcall(seguir_lugar, x, s, agora, dt, some, gira, sobe)
            if not ok then coop_inimigos_erro = tostring(e) end
        else if s then s.segue = false end end
    end
end)

-- animacao: o inimigo em que o parceiro manda toca a mesma coisa aqui, no mesmo ponto
local function seguir_animacao(s, c, agora)
    do_quadro(s, agora)
    local an, f = s.an, s.af
    if not an or not an.b or (s.reage_ate and agora < s.reage_ate) then return end
    local lay = camada(s, c)
    if not lay then return end
    local b, m = ler_banco(lay), ler_mot(lay)
    local chave = an.b * 65536 + an.m
    if b ~= an.b or m ~= an.m then
        if s.nao_tem == chave then return end
        local nova = s.tocando ~= chave
        -- a IA daqui tentou outra coisa: volta no mesmo quadro, antes de aparecer. Se ela insistir muito, espera entre
        -- uma volta e outra (cada troca pode repetir um som)
        if agora - (s.ins_t or 0) > 1 then s.ins_t, s.ins_n = agora, 0 end
        local espera = (s.ins_n < 5 and 1) or (s.ins_n < 12 and 3) or 8
        if s.chefao then espera = s.ins_n < 5 and 3 or 10 end
        if nova or frame - (s.troca_em or -100) >= espera then
            if not trocar(s, lay, an.b, an.m, math.max(0, f), nova and (s.chefao and 8.0 or 5.0) or (s.chefao and 4.0 or 2.0)) then s.nao_tem = chave; return end
            if not nova then s.ins_n = s.ins_n + 1 end
            s.troca_em, s.tocando, s.fim_de = frame, chave, nil
        end
        return
    end
    s.tocando = chave
    if s.fim_de ~= chave then
        s.fim_de, s.fim, s.laco = chave, 0, false
        pcall(function() s.fim = lay:call("get_EndFrame") or 0; s.laco = lay:call("get_Loop") == true end)
    end
    local q = ler_quadro(lay)
    if not q then return end
    local erro
    if s.fim > 1 and s.laco then f = f % s.fim; erro = (f - q + s.fim / 2) % s.fim - s.fim / 2
    else if s.fim > 1 then f = math.min(f, s.fim) end; erro = f - q end
    local ae = math.abs(erro)
    if ae > 12 then
        if s.fim > 1 and not s.laco and f >= s.fim - 1.5 then lay:call("set_Frame", f) -- acabou la: segura a pose final
        elseif frame - (s.troca_em or -100) >= 8 then trocar(s, lay, an.b, an.m, f, 5.0); s.troca_em = frame end
    elseif ae > 1.5 then
        -- acerta aos poucos (ate 2 quadros por vez): nao aparece
        local n = q + math.max(-2, math.min(2, erro * 0.3))
        if s.fim > 1 and s.laco then n = n % s.fim end
        if n >= 0 then lay:call("set_Frame", n) end
    end
end

local function animar(x, agora)
    local id, c, s = x.id, x.c, x.s
    if not s then return end
    -- v32: queda na hora quando o parceiro mata. O jogo daqui so percebe a morte 2 ou 3 s depois,
    -- entao o script toca uma animacao de queda ate o jogo assumir.
    -- v95: os tempos da queda sao pelo relogio, em quadros de animacao (60 por segundo). Contando quadros da tela, a 144 fps a
    -- queda pulava para o dobro do ponto certo e o corpo caia rapido demais
    local qd = s.morte_parceiro and (agora - s.mp_t) * 60
    if qd then
        local qn = s.queda_ini and (agora - s.queda_ini) * 60 or 0
        if qd >= 300 or s.queda_ok then return end
        -- v47: inimigo colado no Leon: nao forca a queda (trocar a animacao no meio do agarrao travou o Leon no chao)
        if not s.queda_ini and eu_pos and preso then
            local pc = ler_pos(c)
            if pc and longe2(pc, eu_pos[1], eu_pos[2], eu_pos[3]) < 4.0 then s.queda_ok = true; return end
        end
        local an = s.anim
        local lay = camada(s, c)
        if lay then
            local b, m = lay:call("get_MotionBankID"), lay:call("get_MotionID")
            local aq = quedas[tipo_de(s, c)]
            local proc = morte_processada(c)
            local fresco = an and agora - an.t < 0.5 and (an[1] == 3 or (aq and an[1] == aq[1]))
            local alvo_b, alvo_m = 3, 10
            if fresco then alvo_b, alvo_m = an[1], an[2] end
            if proc and (b == 1002 or not s.queda_ini) then
                -- v65: o jogo daqui ja fez a morte de verdade: nao mexe mais na animacao
                s.queda_ok = true
            elseif not s.queda_ini then
                s.queda_ini = agora
                -- tenta a queda do parceiro, depois a aprendida desse tipo, depois as quedas comuns dos aldeoes
                local opcoes = { { alvo_b, alvo_m } }
                if aq then opcoes[#opcoes + 1] = { aq[1], aq[2] } end
                for _, o in ipairs({ { 3, 10 }, { 3, 11 }, { 3, 0 }, { 3, 5 } }) do opcoes[#opcoes + 1] = o end
                s.queda_mot = nil
                for _, o in ipairs(opcoes) do
                    if trocar(s, lay, o[1], o[2], 0.0, 4.0) then s.queda_mot = o; break end
                end
                -- nenhuma queda serve para esse tipo de inimigo: deixa o jogo cuidar dele
                if not s.queda_mot then s.queda_ok = true end
            elseif b == 1002 and s.queda_mot[1] ~= 1002 then
                -- v65: o jogo daqui comecou a morte de verdade (1002): deixa ele
                s.queda_ok = true
            elseif (b == 3 or b == s.queda_mot[1]) and m ~= s.queda_mot[2] and qn > 3 then
                -- o jogo daqui assumiu com a queda dele: continua do ponto em que estava, sem cair de novo
                pcall(function() lay:call("set_Frame", qn) end)
                s.queda_ok = true
            elseif b == s.queda_mot[1] and m == s.queda_mot[2] and qn > 10
                and (lay:call("get_Frame") or 0) < qn - 15 then
                -- o jogo daqui recomecou a mesma queda do zero: volta para o ponto em que estava
                pcall(function() lay:call("set_Frame", qn) end)
            elseif proc then
                -- v65: morte ja processada aqui, com outra animacao do proprio jogo: nao insiste mais
                s.queda_ok = true
            elseif qn > 75 or (s.insistiu or 0) >= 2 then
                -- v75: depois de ~1,2 s (ou 2 insistencias) para de brigar com o jogo daqui. Antes insistia na
                -- queda a cada 10 quadros por 5 s: o corpo no chao ficava trocando de animacao e girando.
                s.queda_ok = true
            elseif not banco_morte(b, aq) and b ~= s.queda_mot[1] and frame - (s.troca_em or -100) >= 10 then
                -- a IA daqui tentou outra coisa: volta para a queda, no ponto certo
                trocar(s, lay, s.queda_mot[1], s.queda_mot[2], qn, 4.0)
                s.troca_em = frame
                s.insistiu = (s.insistiu or 0) + 1
            end
        end
    elseif pode_seguir(id, s, agora, c) and not (coop_aleatorio_dif and coop_aleatorio_dif[s.b_de]) and (not s.k_de[s.b_de] or s.k_de[s.b_de] == s.k) then
        seguir_animacao(s, c, agora)
    end
end

re.on_pre_application_entry("UpdateMotion", function()
    if not cfg.acoes or minha_pausa or minha_cena then return end
    local agora = os.clock()
    -- o agarrao pode ter comecado neste mesmo quadro: confere antes de trocar qualquer animacao
    if #vivos_agora > 0 then
        local cm = unico("chainsaw.CharacterManager")
        ler_preso(cm and cm:call("getPlayerContextRef"))
    end
    for _, x in ipairs(vivos_agora) do
        local ok, e = pcall(animar, x, agora)
        if not ok then coop_inimigos_erro = tostring(e) end
    end
end)

-- v81: as mesmas opcoes no F10 > Inimigos
function coop_inimigos_menu(U)
    local function T(pt, en) return coop_tr and coop_tr(pt, en) or pt end
    U.cartao("inim", T("Sincronizar", "Sync"), function()
        local function op(id, campo, t, d)
            local m, v = U.chave(id, t, d, cfg[campo])
            if m then cfg[campo] = v; pcall(json.dump_file, "coop/opcoes.json", cfg) end
        end
        op("in_ac", "acoes", T("Sincronizar as ações dos inimigos", "Sync enemy actions"), T("Todos veem o inimigo fazer a mesma coisa.", "Everyone sees enemies do the same thing."))
        op("in_vi", "vida", T("Mostrar a vida em cima deles", "Show health above them"), nil)
        op("in_su", "sumir", T("Tirar inimigo morto que não cair", "Remove dead enemies that don't fall"), nil)
    end)
end

re.on_draw_ui(function()
    local en = coop_idioma ~= "pt"; if imgui.tree_node(en and "RE4 Coop - Enemies" or "RE4 Coop - inimigos") then
        local mudou, v
        mudou, v = imgui.checkbox((en and "Sync enemy actions" or "Sincronizar acoes dos inimigos") .. "##acoes", cfg.acoes); if mudou then cfg.acoes = v; json.dump_file("coop/opcoes.json", cfg) end
        mudou, v = imgui.checkbox((en and "Show health above enemies" or "Mostrar vida em cima dos inimigos") .. "##vida", cfg.vida); if mudou then cfg.vida = v; json.dump_file("coop/opcoes.json", cfg) end
        mudou, v = imgui.checkbox((en and "Remove dead enemies that don't fall" or "Tirar do jogo inimigo morto que nao cair") .. "##sumir", cfg.sumir); if mudou then cfg.sumir = v; json.dump_file("coop/opcoes.json", cfg) end
        imgui.tree_pop()
    end
end)

-- save carregado: esquece todos os inimigos e comeca do zero. As quedas aprendidas e as opcoes ficam.
local function zerar()
    S, G, G2, por_id, todos_ctx, repetidos, mortos_por_lugar = {}, {}, {}, {}, {}, {}, {}
    fichas, modelo_por_go, modelo_geral, vivos_agora, mortos = {}, {}, nil, {}, {}
    do_jogador = { {}, {}, {}, {} }
    ultimo_t, resetado_em = nil, os.clock()
    meus, dele, danos, caidos, sumiram = 0, 0, 0, 0, 0
end
-- na hora em que o jogo aplica o save (o aviso do posicao.lua vem uns 2 s depois): as mortes de antes nao valem mais
pcall(function()
    for _, mm in ipairs(sdk.find_type_definition("chainsaw.CampaignManager"):get_methods()) do
        if mm:get_name() == "onApplyLoadedGameSaveData" then
            sdk.hook(mm, function() end, function(r) mortos, resetado_em = {}, os.clock(); return r end)
        end
    end
end)
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = zerar
-- o lugar k ficou vago ou e de outra pessoa: nada do que ele contou vale mais (os inimigos dele sao assumidos por quem esta perto)
coop_ao_trocar_jogador = coop_ao_trocar_jogador or {}
coop_ao_trocar_jogador[#coop_ao_trocar_jogador + 1] = function(k)
    do_jogador[k], rede[k] = {}, nova_rede()
    for _, s in pairs(S) do
        s.dd_dele[k], s.dd_rec[k], s.k_de[k], s.g_igual[k] = nil, nil, nil, nil
        if s.b_de == k then s.b, s.segue = nil, false end
    end
end
-- o MEU numero mudou (entrei numa sessao, saiu quem hospedava): o que era meu continua meu
coop_ao_mudar_lugar = coop_ao_mudar_lugar or {}
coop_ao_mudar_lugar[#coop_ao_mudar_lugar + 1] = function(_, novo)
    for _, s in pairs(S) do if s.dono == novo then definir(s, "eu", os.clock()) end end
end
