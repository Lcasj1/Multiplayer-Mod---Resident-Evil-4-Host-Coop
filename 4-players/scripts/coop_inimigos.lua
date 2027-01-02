-- RE4 Coop 4P: inimigos iguais nos 4 jogos (posicao, golpes, vida e morte), no modo normal e no aleatorio.
-- Cada inimigo tem um codigo fixo (SpawnerID) igual em todos os PCs, e UM dos jogos manda nele de cada vez.
-- Quem manda envia lugar, direcao, animacao e vida; os outros seguem.
-- Com 4 jogadores (o que muda em relacao a v96):
--  * A posse e um par (numero o, jogador w). Todos contam o par que conhecem; vale o maior o e, no empate, o menor jogador.
--    Todos chegam sempre na mesma resposta, em qualquer ordem que os pacotes cheguem.
--  * Troca de dono: so quem manda entrega (a quem estiver claramente mais perto, com folga e por um tempo), e ninguem entrega
--    para quem nao tem o inimigo no jogo dele, esta parado, em cena, sem sinal ou caido. Se o dono sumiu, quem esta mais perto assume primeiro.
--  * Quem acerta o inimigo assume, para a reacao aparecer nos 4; com varios atirando juntos, a troca tem um tempo minimo que cresce.
--  * v6: a segunda fase (parasita, morto que levanta, iron maiden) aparece em todos os jogos: ver outra_fase, aqui, e o coop_fases.lua.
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
local jogador_eu = coop_eu or function() local cm = sdk.get_managed_singleton("chainsaw.CharacterManager"); return cm and cm:call("getPlayerContextRef") or nil end -- v120: coop_0_pecas.lua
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
    -- v117: gente so cai com os grupos 3 e 1002. Uma pose de dano aprendida por engano fazia o script achar que o morto ja tinha caido
    for k, a in pairs(quedas) do if k:find("^Ch1c0") and not (type(a) == "table" and (a[1] == 3 or a[1] == 1002)) then quedas[k] = nil end end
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
    -- v6: um sorteado com a vida original (regenerador, Verdugo) passa disso, mas segue quem manda como qualquer minichefe
    local sorteado = coop_aleatorio_classe ~= nil and s.id ~= nil and coop_aleatorio_classe(s.id) ~= nil
    s.chefao = l ~= false and s.mx >= CHEFE_AUTO and not s.comum and not sorteado
    -- v118: Krauser e Saddler. O Krauser tem de 300 a 7000 de vida e nunca chegava a "chefao": trocava de dono a cada tiro, com duas IAs
    if s.luta ~= false then s.luta = l ~= false and not sorteado and (s.tipo_chefe:find("^Ch1b7z0") or s.tipo_chefe:find("^Ch1f[78cd]z0")) ~= nil end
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
local FORA_DO_COOP = { [81107] = true, [200007] = true } -- v117: Del Lago: um para cada jogo, com a mesma vida (coop_dellago.lua)
coop_inimigos_sem_dellago = true
local function r3(n) return math.floor(n * 1000 + 0.5) / 1000 end
local function st(id) local s = S[id]; if not s then s = { o = 0, dono_t = -10, dd_dele = {}, dd_rec = {}, k_de = {}, g_igual = {}, f_de = {}, dif_em = {}, fila = {} }; S[id] = s end; return s end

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
-- v114: um conserto por defeito visto nos videos. false desliga so aquele, e ele volta a ser como na v111. Nenhum mexe em quem controla o
-- inimigo, em quem ele segue nem no comeco das lutas.
local CONSERTOS = {
    corpo = true,   -- sumir ou pular com o tiro, e corpo dentro da parede: a imagem e o corpo fisico andam juntos
    altura = true,  -- piscar entre o alto e o chao, e gente parada no ar
    pose = true,    -- pose congelada deslizando
    especie = true, -- um inimigo diferente nao desliga a animacao de todos
    morte = true,   -- levantar e morrer de novo
    fim = true,     -- fases do Krauser e do Saddler, e soldados presos no guindaste ou no bondinho
    giro = true,    -- v119: o inimigo copiado vira por igual entre um pacote e outro, e chega na direcao certa na metade do tempo
    velho = true,   -- v119: corpo recarregado no mesmo endereco: esquece a animacao e a lista de animacoes do corpo de antes
    golpe = true,   -- v119: enquanto eu dou um golpe que segura o inimigo, a morte que vem do outro jogo espera o golpe acabar
    vazio = true,   -- v121: morto que cai no vazio sem soltar o item (ver a parte 3 do coop_corpo.lua)
}
function coop_inimigos_consertos() return CONSERTOS end -- para teste
-- v112: soldado preso num objeto que anda (guindaste, bondinho, plataforma): o lugar dele e o do objeto DAQUI. Copiar o lugar que ele
-- tem no outro jogo, onde o objeto esta noutro ponto, deixava o soldado parado no ar.
local function pendurado(s, c, agora)
    if not CONSERTOS.fim or not (coop_mundo2_objetos and coop_mundo2_objetos()) then return false end
    if s.pend_em and agora - s.pend_em < 0.25 then return s.pend end
    s.pend_em, s.pend = agora, false
    pcall(function()
        local tr = corpo_tr(c)
        for _ = 1, 4 do
            tr = tr and tr:call("get_Parent")
            if not tr then return end
            local n = tr:call("get_GameObject"):call("get_Name")
            if n and (n:find("^[Gg][Mm]%d") or n:find("AdoptRoot")) then s.pend = true; return end
        end
    end)
    return s.pend
end
-- v31: depois de zerar a vida, pede ao controle de dano do inimigo para conferir a morte (checkKill),
-- que foi o que o teste do F8 fez quando o aldeao caiu
local function conferir_morte(c)
    pcall(function()
        local go = c:call("get_BodyGameObject")
        local hit = go and go:call("getComponent(System.Type)", T_HIT)
        if hit and coop_gore_copia then coop_gore_copia(true) end -- v121
        if hit then hit:call("checkKill", 0) end
    end)
    if coop_gore_copia then coop_gore_copia(nil) end
end
-- v117: corpo que nunca comecou ou que o jogo desligou (o aldeao dentro do armario fechado): ver coop_corpo.lua
local function corpo_espera(s, c, agora)
    if not coop_corpo_espera then return false end
    if s.esp_q == nil or agora - s.esp_q >= 0.1 or agora < s.esp_q then
        s.esp_q = agora
        local ok, v = pcall(function() return coop_corpo_espera(s, ler_go(c), agora) end)
        s.esp = not ok or v == true
    end
    return s.esp
end
local function corpo_cru(c) return coop_corpo_estado ~= nil and coop_corpo_estado(c:call("get_BodyGameObject"), true) == "cru" end
local function matar(s, c, hp)
    if s.matou or not hp or corpo_cru(c) then return end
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
-- v115: o golpe copiado vinha do primeiro tiro dado em QUALQUER coisa, inclusive numa caixa de madeira. Todo inimigo le, sem conferir,
-- qual parte do corpo levou o tiro (DamageUserData) e quem atirou: com o tiro da caixa, isso fechava o jogo de quem estava com o amigo.
-- Agora so serve tiro que acertou inimigo, um guardado para cada tipo, e o de um tipo nunca vai para outro (so nos grandes, se faltar).
local modelo_tipo = {} -- tipo -> { m = tiro, t = quando, meu = fui eu que atirei }
local function tipo_do_tiro(n) return n:find("^Ch1c0") and "Ch1c0" or n end -- aldeao, zelote e soldado sao o mesmo corpo
local area_corpo, area_pasta = nil, nil
coop_area_n = coop_area_n or 0 -- sobe a cada troca de area ou de corpo (o coop_animais usa tambem)
local function conferir_area(ctxp)
    local corpo = ctxp and ctxp:call("get_BodyGameObject")
    local pasta = corpo and corpo:call("get_Folder")
    local c, p = corpo and corpo:get_address() or nil, pasta and pasta:get_address() or nil
    if c == area_corpo and p == area_pasta then return end
    area_corpo, area_pasta = c, p
    modelo_por_go, modelo_geral, geral_em, modelo_tipo = {}, nil, -100, {}
    coop_area_n = coop_area_n + 1
end
-- quem atirou ja nao existe (a bala some logo): no lugar entra o seu Leon, que e quem existe com certeza
-- v111: a conferencia antiga olhava o lugar errado da memoria e deixava passar um atirador que ja tinha sumido. Foi isso que
-- fechou o jogo em 26/12 as 00:24 (o ragdoll do inimigo le a posicao de quem atirou). Agora confere TODOS os objetos que o tiro
-- copiado guarda, e se nao der para arrumar o golpe nao e dado.
local function go_vivo(g)
    local ok, v = pcall(function() return g:read_qword(0x20) ~= 0 and g:call("get_Transform") ~= nil end)
    return ok and v
end
local function comp_vivo(o)
    local ok, v = pcall(function() if o:read_qword(0x10) == 0 then return false end; local g = o:call("get_GameObject"); return g ~= nil and go_vivo(g) end)
    return ok and v
end
coop_go_vivo, coop_comp_vivo = go_vivo, comp_vivo
local campos_tiro
local function ler_campos_tiro()
    local r, td = {}, sdk.find_type_definition("chainsaw.HitController.DamageInfo")
    while td do
        for _, f in ipairs(td:get_fields() or {}) do
            local ft = not f:is_static() and f:get_type()
            if ft then
                if ft:is_a("via.GameObject") then r[#r + 1] = { f, f:get_name(), true }
                elseif ft:is_a("via.Component") then r[#r + 1] = { f, f:get_name(), false } end
            end
        end
        td = td:get_parent_type()
    end
    return r
end
function coop_tiro_conferir(info) -- true: pode usar
    local ok, bom = pcall(function()
        if not campos_tiro then campos_tiro = ler_campos_tiro() end
        local eu
        local function meu()
            eu = eu or sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef"):call("get_BodyGameObject")
            if not eu or not go_vivo(eu) then error("sem corpo") end
            return eu
        end
        for _, c in ipairs(campos_tiro) do
            local v = c[1]:get_data(info)
            -- v115: quem atirou em branco (explosao, armadilha): a aranha e outros leem sem conferir
            if v == nil and c[3] and c[2]:find("AttackOwner", 1, true) then info:set_field(c[2], meu())
            elseif v ~= nil and not (c[3] and go_vivo or comp_vivo)(v) then
                if c[3] and c[2]:find("Attack", 1, true) then info:set_field(c[2], meu()) else info:set_field(c[2], nil) end
            end
        end
        -- quem atirou nunca pode ficar vazio
        local g = info:call("get_AttackGameObject")
        if not g or not go_vivo(g) then
            if not pcall(function() info:call("set_AttackGameObject", meu()) end) then info:set_field("<AttackGameObject>k__BackingField", meu()) end
            g = info:call("get_AttackGameObject")
        end
        -- o ragdoll tambem le os dados do ataque sem conferir
        return g ~= nil and go_vivo(g) and info:call("get_AttackData") ~= nil and info:call("get_AttackUserData") ~= nil
    end)
    return ok and bom == true
end
local function copiar_dano(info)
    local novo = sdk.create_instance("chainsaw.HitController.DamageInfo")
    if not novo then return nil end
    novo = novo:add_ref()
    novo:call("copy(chainsaw.HitController.DamageInfo)", info)
    if (novo:call("get_Damage") or 0) <= 0 then return nil end
    return novo
end
local function de_personagem(info) -- v120: quem atacou e um personagem (jogador, inimigo, Ashley)?
    local ok, v = pcall(function()
        local d = info:call("get_AttackOwnerObject")
        local h = d and d:call("getComponent(System.Type)", sdk.typeof("chainsaw.HitController"))
        local x = h and h:call("get_Context")
        return x ~= nil and x:get_type_definition():is_a("chainsaw.CharacterContext")
    end)
    return ok and v == true
end
-- v92: explosao que e copia da granada (ou da bomba) do parceiro: nao tira vida aqui. O dano que ela fez no jogo dele chega
-- no pacote (dd). So passa quando a explosao mataria de qualquer jeito, para o inimigo cair como numa explosao.
-- v115: tem tudo o que os inimigos leem sem conferir?
local function tiro_completo(info)
    local ok, v = pcall(function() return info:call("get_DamageUserData") ~= nil and info:call("get_AttackUserData") ~= nil and info:call("get_AttackData") ~= nil end)
    return ok and v == true
end
coop_tiro_completo = tiro_completo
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
        local pula = false
        pcall(function()
            local hc = sdk.to_managed_object(args[2])
            local go = hc and hc:call("get_GameObject")
            local addr = go and go:get_address()
            if not addr then return end
            local alvo = hc:call("get_Context")
            local td = alvo and alvo:get_type_definition()
            -- v121: corpo que ainda nao comecou: o jogo leria o que nao existe e fecharia
            if coop_corpo_recusa and td and td:is_a("chainsaw.EnemyBaseContext") and coop_corpo_recusa(go, td:get_name()) then pula = true; return end
            local okc, copia = pcall(function() return tirar_dano_da_copia(sdk.to_managed_object(args[3]), addr) end)
            if okc and copia then return end
            -- v115: so tiro em inimigo, e so um tiro completo
            if not td or not td:is_a("chainsaw.EnemyBaseContext") then return end
            local tipo, agora = tipo_do_tiro(td:get_name()), os.clock()
            local info = sdk.to_managed_object(args[3])
            local grande, t = coop_inimigos_grandes and coop_inimigos_grandes[addr], modelo_tipo[tipo]
            local meu = false
            pcall(function() local d = info:call("get_AttackOwnerObject"); meu = d ~= nil and d:get_address() == area_corpo end)
            -- o meu tiro vale mais que o golpe de um inimigo no outro; e so troca a cada 20 s
            local troca = not t or not t.gente or (meu and not t.meu) or (agora - t.t > 20 and (meu or not t.meu))
            if not grande and not troca or not tiro_completo(info) then return end
            -- v120: golpe de coisa do cenario (pedra que rola, armadilha, barril) so serve enquanto nao ha outro, e o primeiro tiro de um personagem o troca
            local gente = meu or de_personagem(info)
            if t and not gente and t.gente then troca = false; if not grande then return end end
            local novo = copiar_dano(info)
            if not novo then return end
            if grande then modelo_por_go[addr] = novo end
            if troca then modelo_tipo[tipo] = { m = novo, t = agora, meu = meu, a = addr, gente = gente } end
            modelo_geral, geral_em = novo, agora
        end)
        if pula then return sdk.PreHookResult.SKIP_ORIGINAL end
    end, function(r) return r end)
end)
local golpes_log = {}
local sem_modelo = false
local function golpear(s, c, hp, dano, mata) -- v6: dano e mata escolhidos (coop_fases); sem eles, o golpe que mata
    sem_modelo = false
    local ok, motivo = pcall(function()
        local go = c:call("get_BodyGameObject")
        local hit = go and go:call("getComponent(System.Type)", T_HIT)
        if not hit then error("sem controle de dano") end
        -- v115: controle de dano ainda por montar (acabou de nascer): o jogo le o que ainda nao existe
        if hit:call("get_Setuped") ~= true or hit:call("get_Delegate") == nil then sem_modelo = true; error("ainda nascendo") end
        if coop_corpo_estado and coop_corpo_estado(go, true) ~= "pronto" then sem_modelo = true; error("corpo desligado") end -- v117
        local aqui, tipo = go:get_address(), tipo_do_tiro(tipo_de(s, c))
        local base, daqui = modelo_por_go[aqui], true
        if not base then
            local t = modelo_tipo[tipo]
            if t then base, daqui = t.m, t.a == aqui end
            if not base then
                local dc = hit:call("get_DamageCalcInfo")
                if dc and (dc:call("get_Damage") or 0) > 0 and tiro_completo(dc) then base = dc end
            end
            if not base then daqui = false end
            if not base and ((s.mx or 0) >= GRANDE or s.chefe or s.luta) then base = modelo_geral end -- os grandes nao caem so com a vida em zero
        end
        if not base then sem_modelo = true; error("sem modelo de tiro") end
        local atual = hp:call("get_CurrentHitPoint") or 0
        if atual <= 0 then pcall(function() hp:call("set_CurrentHitPoint", 1) end); atual = 1 end
        local info = sdk.create_instance("chainsaw.HitController.DamageInfo"):add_ref()
        info:call("copy(chainsaw.HitController.DamageInfo)", base)
        if not go_vivo(go) then error("corpo ja sumiu") end
        -- a parte solta do corpo (escudo, parasita) em que o tiro pegou e de outro inimigo
        if not daqui then pcall(function() info:call("set_ChildHitController", nil) end) end
        if not tiro_completo(info) or not coop_tiro_conferir(info) then -- v111: tiro velho sem conserto: esquece e espera outro
            modelo_por_go[aqui] = nil
            if modelo_tipo[tipo] and modelo_tipo[tipo].m == base then modelo_tipo[tipo] = nil end
            if base == modelo_geral then modelo_geral, geral_em = nil, -100 end
            sem_modelo = true; error("tiro velho")
        end
        pcall(function() info:call("set_Damage", dano or math.max(info:call("get_Damage") or 0, atual + 100)) end)
        pcall(function() info:call("set_IsKill", mata ~= false) end)
        pcall(function() info:set_field("<DamageGameObject>k__BackingField", go) end)
        if coop_rastro then coop_rastro("golpe copiado em " .. tostring(s.id) .. " " .. tostring(s.tipo), true) end -- v120
        if coop_gore_copia then coop_gore_copia(info) end -- v121: e copia: nao sorteia pedaco aqui (coop_gore.lua)
        hit:call("callbackDamageHit(chainsaw.HitController.DamageInfo)", info)
    end)
    if coop_gore_copia then coop_gore_copia(nil) end
    if sem_modelo and s.avisou_modelo then return ok end
    if sem_modelo then s.avisou_modelo = true end
    golpes_log[#golpes_log + 1] = string.format("%s %s golpe: %s  vida depois=%s", os.date("%H:%M:%S"), tostring(s.tipo_chefe),
        ok and "ok" or tostring(motivo), tostring(hp:call("get_CurrentHitPoint")))
    if #golpes_log > 50 then table.remove(golpes_log, 1) end
    if coop_log_gravar then coop_log_gravar("coop/golpes_log.json", golpes_log) end
    return ok
end
function coop_inimigos_golpe_final(c, hp, mx) return golpear({ mx = mx, tipo_chefe = "Del Lago" }, c, hp) and not sem_modelo end -- v117: para o coop_dellago.lua
local junta = {} -- o que e definido mais abaixo e usado aqui em cima
-- v112: Krauser e Saddler trocam de fase (roupa, golpes, foguete da Ada) dentro da funcao que recebe o TIRO, e nao quando a vida muda.
-- O dano do parceiro so mexia na vida: aqui a fase nao vinha. Agora ele entra como um tiro de verdade que nao mata, juntando o dano de
-- cada 0,25 s num golpe so.
local FASE_NO_TIRO = { Ch1b7z0Context = true, Ch1f7z0Context = true, Ch1f8z0Context = true, Ch1fcz0Context = true, Ch1fdz0Context = true }
local SADDLER = { "Ch1f8z0HeadUpdater", "Ch1fcz0HeadUpdater", "Ch1fdz0HeadUpdater" }
local foguete, no_golpe = {}, nil -- contexto do Saddler -> quando o jogo daqui pediu a cena do foguete
pcall(function()
    for _, t in ipairs(SADDLER) do
        local td = sdk.find_type_definition("chainsaw." .. t)
        for _, m in ipairs(td and td:get_methods() or {}) do
            if m:get_name() == "onHitDamage" and m:get_num_params() == 1 then
                sdk.hook(m, function(args)
                    no_golpe = nil
                    pcall(function() no_golpe = sdk.to_managed_object(args[2]):call("get_Context"):get_address() end)
                end, function(r) no_golpe = nil; return r end)
            end
        end
    end
    local sf = sdk.find_type_definition("chainsaw.ScenarioFlagManager"):get_method("requestSetFlag(System.Guid, System.Boolean)")
    sdk.hook(sf, function() if no_golpe and not foguete[no_golpe] then foguete[no_golpe] = os.clock() end end, function(r) return r end)
end)
-- as duas cenas do fim (o foguete chegando e a morte) nunca juntas. true: espere, a do foguete acabou de ser pedida
local function saddler_espera(s, c)
    if not CONSERTOS.fim or not (s.tipo == "Ch1f8z0Context" or s.tipo == "Ch1fcz0Context" or s.tipo == "Ch1fdz0Context") then return false end
    local t = foguete[c:get_address()]
    if t then return os.clock() - t < 4 end
    -- a do foguete ainda nao veio aqui e ele ja morreu la: sem ela, vai direto para a morte
    pcall(function()
        for _, f in ipairs(c:get_type_definition():get_fields()) do
            if not f:is_static() and f:get_offset_from_base() == 0x2F0 and f:get_type():get_full_name() == "System.Boolean" then c:write_byte(0x2F0, 0) end
        end
    end)
    return false
end
local function dano_do_parceiro(s, c, hp, atual, tira) -- true: feito (ou guardado para o proximo golpe)
    if not CONSERTOS.fim or not FASE_NO_TIRO[tipo_de(s, c)] then return false end
    s.dano_fila = (s.dano_fila or 0) + tira
    local agora = os.clock()
    if agora - (s.fila_t or 0) < 0.25 then return true end
    local n = math.min(s.dano_fila, atual - 1)
    s.dano_fila, s.fila_t = nil, agora
    if n <= 0 then return true end
    local certo = atual - n
    golpear(s, c, hp, n, false)
    if (hp:call("get_CurrentHitPoint") or 0) ~= certo then hp:call("set_CurrentHitPoint", certo) end -- defesa, sorte ou tiro que nao pegou: o dano e o de la
    s.ultimo_hp, s.esperado_ate = certo, frame + 3
    return true
end
-- morte do parceiro: inimigo grande leva o golpe (ate 3 vezes, a cada 3 s, ate o jogo processar a morte);
-- os outros continuam como antes (zera a vida). As tentativas ficam fora de S, porque o golpe sobe a vida
-- para 1 por um instante e o on_frame zera o estado de quem "voltou a viver".
local G = {}
local G2 = {} -- v79: golpes nos inimigos comuns mortos pelo parceiro que continuavam agindo (RPG)
local function morte_do_parceiro(id, s, c, hp)
    if coop_fases and not s.sem_fase then s.sem_fase = true; coop_fases.morrer(s, c, hp) end -- v6: morreu la sem se transformar
    if (s.mx or 0) >= GRANDE or s.chefe or s.luta then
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
    -- v112: morria duas vezes. Com a vida so zerada, o jogo daqui levava 2 ou 3 s para notar; o script tocava uma queda no lugar, e
    -- depois o jogo fazia a morte dele, de pe, outra vez. Agora leva na hora um tiro de verdade que mata, e a queda e uma so.
    if CONSERTOS.morte and s.mp_golpe == nil and not s.matou then
        s.mp_golpe = false
        if not (junta.em_cima and junta.em_cima(c)) and golpear(s, c, hp) and (hp:call("get_CurrentHitPoint") or 0) <= 0 then
            s.mp_golpe, s.matou = os.clock(), true
            return
        end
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
    if s.lay_addr ~= addr or CONSERTOS.velho and s.lay and s.mot:read_qword(0x10) == 0 then
        s.lay_addr, s.lay = addr, false
        if CONSERTOS.velho then s.mot, s.tem = nil, nil end -- outro corpo: pode nao ter as animacoes que o de antes tinha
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
    local t = s.tem[k]
    if t ~= true then -- v113: "nao tem" vale so por 1 s: os trocados carregam parte das animacoes depois de nascer
        if t and (not CONSERTOS.pose or os.clock() - t < 1) then return false end
        local ok, sim = pcall(function() return s.mot:call("hasMotion(System.UInt32, System.UInt32)", b, m) end)
        if not (ok and sim == true) then s.tem[k] = os.clock(); return false end
        s.tem[k] = true
    end
    return pcall(function() lay:call(ASSINATURA, b, m, f, interp, 2, 0) end)
end

-- para o modo de teste (coop_teste.lua): finge pacotes do parceiro
function coop_estado() return S, por_id end
function coop_inimigos_cutucar(id) -- v118: um tiro de verdade que nao tira vida, para o jogo daqui conferir a fase do chefe (coop_lutas.lua)
    local s, c = S[id], por_id[id]
    local hp = s and c and s.luta and not s.morto_em and c:call("get_HitPoint")
    local v = hp and hp:call("get_CurrentHitPoint") or 0
    if v < 2 then return false end
    local ok = golpear(s, c, hp, 1, false) and not sem_modelo
    if (hp:call("get_CurrentHitPoint") or 0) ~= v then hp:call("set_CurrentHitPoint", v) end
    return ok
end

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
-- v115: inimigo que apareceu agora (no aleatorio nascem varios juntos, e o parceiro pode ja estar matando um deles) ou jogo parado numa
-- pausa de verdade: nada de tiro, morte nem dano ainda. O dano vem somado e a morte se repete no pacote, entao nada se perde
local NASCENDO = 1.0
local function vida_espera(s, agora, c) return minha_pausa or s.desde == nil or agora - s.desde < NASCENDO or corpo_espera(s, c, agora) end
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
-- v111: este inimigo fica com o jogo daqui por "seg" segundos (coop_verdugo.lua: quem congelou ele manda enquanto durar)
function coop_inimigos_segurar(id, seg)
    local s, agora = S[id], os.clock()
    if not s or s.morto_em then return end
    if s.dono ~= "eu" then tomar(s, agora) end
    s.segura = agora + seg
end
local function entregar(s, k, agora) s.o = s.o + 1; definir(s, k, agora) end
-- tempo minimo entre trocas do mesmo inimigo: cresce quando ele esta trocando demais (varios atirando nele ao mesmo tempo)
local function minimo(s, base) local n = s.nt or 0; return n > 3 and math.min(base + 0.5 * (n - 3), 4) or base end

-- mortes que este jogo ja viu, por codigo: quantas vezes morreu (g) e quando
local mortos = {}
-- o que cada jogador contou de cada inimigo nos ultimos segundos (o coop_spawns usa)
local do_jogador = { {}, {}, {}, {} }
function coop_inimigos_jogador(k) return do_jogador[k], mortos end
local function vezes(id) local m = mortos[id]; return m and m.g or 0 end
function coop_inimigos_mortes(id) return vezes(id) end -- v121: para o coop_gore.lua
local function anotar_morte(id, g) mortos[id] = { g = math.max(vezes(id) + 1, g or 0), t = os.clock() } end

-- v88: quanto tempo sem noticia de um inimigo quer dizer que o parceiro parou de contar dele. Parado ou longe ele vem
-- menos vezes (ate a cada 0,3 s): espera 6 vezes o intervalo com que ele vem vindo, entre 1 e 2,5 s. Com 0,8 s fixo,
-- dois pacotes perdidos bastavam, e na internet ruim o inimigo parado trocava de dono dezenas de vezes por minuto.
local function silencio(s) return math.max(1.0, math.min(6 * (s.vao or 0.3), 2.5)) end

-- guarda a amostra de lugar e animacao de quem manda
local function guardar(k, s, it, tp, agora)
    if s.b_de ~= k then s.b, s.b_de, s.segue, s.vao, s.ritmo = nil, k, false, nil, nil end -- outro dono: outro relogio
    s.b_pend = CONSERTOS.fim and it.pd == 1 or nil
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

-- v119: direcao entre dois pacotes. Antes ficava a do primeiro ate a metade do caminho e saltava para a do segundo
local QT = {}
local function entre(a, c, k)
    if not a or not c or k <= 0 then return a or c end
    if k >= 1 then return c end
    local s = a[1] * c[1] + a[2] * c[2] + a[3] * c[3] + a[4] * c[4] < 0 and -1 or 1
    for i = 1, 4 do QT[i] = a[i] + (c[i] * s - a[i]) * k end
    local n = math.sqrt(QT[1] ^ 2 + QT[2] ^ 2 + QT[3] ^ 2 + QT[4] ^ 2)
    if n < 1e-6 then return c end
    return { QT[1] / n, QT[2] / n, QT[3] / n, QT[4] / n }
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
        q = CONSERTOS.giro and entre(a.q, c.q, k) or k < 0.5 and a.q or c.q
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
-- v6: a segunda fase com ate 4 jogadores.
--  * Quem deu o golpe decide se ele se transforma. Todos repetem no pacote em que fase o inimigo esta (f), entao basta receber de
--    qualquer um: quem perdeu os pacotes de quem deu o golpe, chegou depois ou estava em outra area aprende com os outros.
--  * Varios golpes no mesmo instante: a morte de verdade em um dos jogos vale mais do que a transformacao em outro, em qualquer
--    ordem que os pacotes cheguem, e todos terminam iguais.
--  * Enquanto a fase de k e a daqui sao diferentes, a vida e o dano sao de barras diferentes e nao se misturam. Quem esta atras se
--    transforma (coop_fases.forcar, no quadro). Se em 10 s nao der, volta a dividir a vida como antes.
-- Devolve true se a barra de vida dele nao e a mesma que a daqui, e se o dano novo dele ja e na fase que falta aqui.
local function outra_fase(k, s, c, it, atual, agora, caiu)
    if not coop_fases or not coop_fases.tem(s, c) then return false, false end
    local fd, f = math.floor(tonumber(it.f) or 0), s.f or 0
    local ja_estava = (s.f_de[k] or 0) == fd -- o pacote em que a fase muda ainda traz o dano que ele deu na barra antiga
    s.f_de[k] = fd
    -- alguem acabou de carregar (ou esta parado, ou em game over): a fase que ele conta pode ser do inimigo de antes
    local velho = caiu or rede[k].pausa or agora - resetado_em < 8
    local falta = fd & ~(f | (s.f_nao or 0))
    if falta ~= 0 and not velho and atual and atual > 0 and not s.trocando and not s.morto_em then s.f_quer = (s.f_quer or 0) | falta end
    if coop_fases.mesma_vida(s) then return false, false end -- so muda a forma: a vida continua a mesma
    if fd ~= f or s.f_quer then
        s.dif_em[k] = not velho and s.dif_em[k] or agora
        return it.tr == 1 or s.trocando ~= nil or agora - s.dif_em[k] < 10, ja_estava and s.f_quer ~= nil and fd & s.f_quer ~= 0
    end
    s.dif_em[k] = nil
    return it.tr == 1 or s.trocando ~= nil, false
end
local function processar_um(k, it, agora, tp, caiu)
    if type(it) ~= "table" or (it.hp ~= nil and not num(it.hp)) or (it.x ~= nil and not (num(it.x) and num(it.y) and num(it.z))) then return end
    local id = it.id
    local c = id and por_id[id]
    if id then
        local d = do_jogador[k][id]
        if not d then d = {}; do_jogador[k][id] = d end
        d.t, d.hp, d.g, d.k = agora, it.hp, it.g or 0, it.k or d.k
        if it.x then d.x, d.y, d.z = it.x, it.y, it.z end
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
            if melhor and not corpo_espera(sm, melhor.c, agora) then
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
        local espera = vida_espera(s, agora, c)
        if espera then atual = nil end
        local gd, gm = it.g or (it.hp and it.hp <= 0 and 1 or 0), vezes(id)
        -- v6: o meu tiro pode ter comecado a troca neste mesmo quadro: olha antes de aceitar uma morte ou um dano que mataria
        if atual and atual > 0 and coop_fases and not s.trocando and (it.du or it.tr or (it.f or 0) ~= (s.f or 0) or (it.hp or 1) <= 0 or it.dd ~= s.dd_dele[k]) and coop_fases.tem(s, c) then
            coop_fases.olhar(s, c, atual, agora)
        end
        local difere, na_nova = false, false
        if not espera and (it.hp or 0) > 0 and gd >= gm then difere, na_nova = outra_fase(k, s, c, it, atual, agora, caiu) end
        local mata = false
        if atual and atual > 0 and it.hp then
            if it.hp <= 0 then
                -- morreu la. So vale para o mesmo inimigo: se este codigo ja morreu aqui tantas vezes quanto la,
                -- o de agora e um novo (onda) e fica
                mata = gd > gm
                -- v6: aqui ele esta no meio da troca (o jogo nao deixa morrer): a morte se repete no pacote e vale quando a troca acabar
                if s.trocando then
                    -- v117: o daqui so esta fingindo de morto (nao leva dano nenhum enquanto finge) e la ele morreu de vez: morre ja
                    if not (coop_fases.fingindo and coop_fases.fingindo(s, c)) then return end
                    coop_fases.desistir(s, c)
                end
            elseif gd > gm then
                if s.g_igual[k] and agora - s.g_igual[k] < 3 then mata = true -- la ja morreu e nasceu outro
                else mortos[id] = { g = gd, t = -1000 } end -- primeiro contato: acerta a conta
            elseif gd == gm then s.g_igual[k] = agora end
        end
        -- dano somado: cada jogador manda quanto dano ELE deu no total (dd); a diferenca de cada um entra uma vez so
        local dd_delta = nil
        if type(it.dd) == "number" and not espera then
            local ja = s.dd_dele[k]
            if ja and it.dd >= ja then dd_delta = it.dd - ja end
            s.dd_dele[k] = it.dd
            if dd_delta and dd_delta > 0 then
                local rec = s.dd_rec[k]
                s.dd_rec[k] = { t = agora, n = (rec and agora - rec.t < 3 and rec.n or 0) + dd_delta }
            end
        end
        -- v6: o dano que ele deu na fase nova espera o daqui chegar nela
        if difere then
            if dd_delta and dd_delta > 0 and na_nova and it.tr ~= 1 then s.fila[k] = (s.fila[k] or 0) + dd_delta end
        elseif s.fila[k] then dd_delta, s.fila[k] = (dd_delta or 0) + s.fila[k], nil end
        if mata and saddler_espera(s, c) then return end -- a morte se repete no pacote
        if mata and junta.meu_golpe(s, c) then return end -- v119: idem: morre quando o meu golpe acabar
        if mata then
            morte_do_parceiro(id, s, c, hp)
            s.morte_parceiro, s.mp_t, s.g_morte = s.morte_parceiro or frame, s.mp_t or agora, gd
            s.ultimo_hp, s.esperado_ate = 0, frame + 3
            danos = danos + 1
        elseif atual and atual > 0 and it.hp and it.hp > 0 and gd >= gm then -- gd < gm: ele ainda fala do que ja morreu aqui
            local tira = difere and 0 or dd_delta or math.max(0, atual - it.hp)
            -- v6: o golpe final pode soltar a parasita (ou virar iron maiden), e so o jogo de quem deu o golpe sabe: espera a palavra dele
            if tira >= atual and coop_fases and (it.du == 1 and coop_fases.tem(s, c) or coop_fases.pode(s, c)) then tira = atual - 1 end
            -- um tiro meu neste mesmo quadro ainda nao foi contado (a conta e no laco dos inimigos, logo depois): a vida de antes
            -- dele continua valendo como referencia, senao o meu dano sumia da conta dos outros
            local ref = math.max(s.ultimo_hp or atual, atual)
            if tira > 0 and tira + (s.dano_fila or 0) >= atual and saddler_espera(s, c) then tira = atual - 1 end -- morre com o aviso de morte, depois da cena do foguete
            if tira >= atual and junta.meu_golpe(s, c) then tira = atual - 1 end -- v119
            if tira > 0 then
                if tira >= atual then
                    -- o seu dano + o dele passou da vida: morre aqui tambem (antes de chegar o pacote com vida 0)
                    morte_do_parceiro(id, s, c, hp)
                    s.morte_parceiro, s.mp_t = s.morte_parceiro or frame, s.mp_t or agora
                    s.ultimo_hp = 0
                elseif not dano_do_parceiro(s, c, hp, atual, tira) then
                    if not pcall(function() hp:call("addDamage", tira) end) then
                        pcall(function() hp:call("set_CurrentHitPoint", atual - tira) end)
                    end
                    s.ultimo_hp = ref - tira
                end
                s.esperado_ate = frame + 3
                danos = danos + 1
                s.vida_dif = nil
            elseif s.chegou_em and s.dono == "eu" and not difere and it.du ~= 1 and it.hp < atual and ref == atual and agora - s.chegou_em < 5 then
                -- v6: o daqui passou de fase agora, com a barra cheia, e quem manda sou eu. O dele esta com menos ha 0,5 s, sempre a mesma
                -- diferenca (nenhum tiro no caminho): vale a menor
                local a, dif = s.ad[k], atual - it.hp
                if not a or a.dif ~= dif then s.ad[k] = { dif = dif, t = agora }
                elseif agora - a.t > 0.5 then
                    pcall(function() hp:call("set_CurrentHitPoint", it.hp) end)
                    s.ultimo_hp, s.esperado_ate, s.chegou_em, s.ad, s.fila = it.hp, frame + 3, nil, nil, {}
                end
            elseif s.luta and not difere and it.du ~= 1 then
                -- v118: Krauser e Saddler: os dois ja contaram os mesmos tiros de todos e la a vida esta menor (entrou depois, vida travada numa
                -- fase): desce para a de la, como um tiro, e o jogo daqui passa de fase se for o caso. Nunca sobe
                local ld = s.l_dif or {}
                s.l_dif = ld
                if it.hp < atual and ref == atual and not s.dano_fila and type(it.dr) == "table" and not caiu and agora - resetado_em > 8 and agora - s.desde > 2
                    and mesma_conta(k, id, s, it, agora) then
                    ld[k] = ld[k] or agora
                    if agora - ld[k] > 0.7 then
                        ld[k] = nil
                        if not dano_do_parceiro(s, c, hp, atual, atual - it.hp) then hp:call("set_CurrentHitPoint", it.hp); s.ultimo_hp = it.hp end
                        s.esperado_ate = frame + 3
                    end
                else ld[k] = nil end
            elseif not difere and it.du ~= 1 and it.d and s.dono == k and it.hp ~= atual and ref == atual and mesma_conta(k, id, s, it, agora)
                and ((s.mx or 0) < 5000 or s.igualar or (coop_aleatorio_classe and coop_aleatorio_classe(id) ~= nil)) -- chefe de verdade tem fases: so os sorteados
                and (not s.k_de[k] or s.k_de[k] == s.k) then
                -- v87: ele ja contou os tiros de todos, os mesmos que eu, e mesmo assim a vida esta diferente (inimigo que se cura,
                -- fogo, armadilha): depois de 0,7 s vale a de quem manda
                s.vida_dif = s.vida_dif or agora
                if agora - s.vida_dif > 0.7 then
                    pcall(function() hp:call("set_CurrentHitPoint", it.hp) end)
                    s.ultimo_hp, s.vida_dif, s.esperado_ate, s.igualar, s.fila = it.hp, nil, frame + 3, nil, {}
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
        if v <= 0 and s.trocando then
            -- v6: vida zero no meio da troca de fase nao e morte
            if agora - s.trocando < 0.6 or vez % 5 == 0 then
                local it = { id = id, hp = 1, dd = math.floor(s.dd_meu or 0), o = s.o, w = dono_n(s), f = s.f, tr = 1 }
                local g = vezes(id); if g > 0 then it.g = g end
                if s.dono == "eu" then
                    local pe = ler_pos(c)
                    if pe then it.d, it.x, it.y, it.z = 1, r3(pe.x), r3(pe.y), r3(pe.z) end
                end
                l[#l + 1] = it
            end
        elseif v <= 0 then
            -- vida zero so vira morte no pacote depois de 4 quadros (alguns zeram e voltam: parasita saindo da cabeca)
            local dq = frame - (s.morto_em or frame)
            local certo = dq >= 4 or s.morte_parceiro or s.proc
            if dq < 40 or vez % 8 == 0 then
                local it = { id = id, hp = certo and 0 or 1, dd = math.floor(s.dd_meu or 0), g = vezes(id), o = s.o, w = dono_n(s) }
                if not certo then it.g = vezes(id) - 1; it.du, it.f = 1, s.f end -- v6: du = ainda nao se sabe se morreu ou vai trocar de fase
                if s.dono == "eu" and dq < 180 then
                    local pe, lay = ler_pos(c), camada(s, c)
                    if pe then it.d, it.x, it.y, it.z = 1, r3(pe.x), r3(pe.y), r3(pe.z) end
                    if lay then pcall(function() it.m = { ler_banco(lay), ler_mot(lay), r3(ler_quadro(lay)) } end) end
                end
                l[#l + 1] = it
            end
        elseif corpo_espera(s, c, agora) or s.desl_em then -- v117: guardado no armario ou desligado neste jogo: quem tem ele andando e que manda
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
                    or (q and e.q and math.abs(q.x * e.q[1] + q.y * e.q[2] + q.z * e.q[3] + q.w * e.q[4]) < 0.9995) or e.hp ~= v or e.f ~= s.f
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
                    it.f, it.tr = s.f, s.trocando and 1 or nil
                    if pendurado(s, c, agora) then it.pd = 1 end
                    if s.hit_t and agora - s.hit_t < 0.5 then it.c = 1 end
                    if x.k and (n_env - (s.k_env or -100) >= 15 or s.mudou) then it.k, s.k_env = x.k, n_env end
                    env.it, env.n, s.mudou = it, n_env, nil
                    l[#l + 1] = it
                end
            end
        else
            -- quem segue so manda a vida e o dano que deu (na hora se mudou, senao 5 vezes por segundo)
            local dd = math.floor(s.dd_meu or 0)
            if s.dd_env ~= dd or s.o_env ~= s.o or s.f_env ~= s.f then s.dd_env, s.o_env, s.f_env, s.rep_ate = dd, s.o, s.f, agora + 0.3 end
            if agora < (s.rep_ate or 0) or vez % 6 == 0 then
                local it = { id = id, hp = v, dd = dd, o = s.o, w = dono_n(s), f = s.f, tr = s.trocando and 1 or nil }
                local g = vezes(id); if g > 0 then it.g = g end
                if s.h then it.h = s.h end
                if x.k and vez % 18 == 0 then it.k = x.k end
                if s.luta then it.dr = {}; for j = 1, 4 do it.dr[j] = math.floor(s.dd_dele[j] or 0) end end -- v118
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
        and b ~= 0 and not quedas[tipo] and tipo ~= "?" and (b == 3 or b == 1002 or not tipo:find("^Ch1c0")) then
        quedas[tipo] = { b, m }
        pcall(function() json.dump_file("coop/quedas.json", quedas) end)
    end
    mortes_log[#mortes_log + 1] = string.format("%s %s +%d dono=%s anim=%s/%s quadro=%s", id:sub(1, 8), tipo, dq, tostring(s.dono), tostring(b), tostring(m), tostring(f))
    if #mortes_log > 300 then table.remove(mortes_log, 1) end
    mortes_mudou = true
end
local VAZIO = 0xFFFFFFFF
local function vazio(n) return n ~= nil and n & VAZIO == VAZIO end -- corpo mole (ragdoll): nenhuma animacao, ja caiu
local function morrendo(s, c) -- esta tocando alguma animacao de morte?
    local lay = camada(s, c)
    local bk, mo = nil, nil
    if lay then pcall(function() bk, mo = ler_banco(lay), ler_mot(lay) end) end
    if CONSERTOS.morte and (vazio(bk) or vazio(mo)) then return true, bk end
    return bk ~= nil and (banco_morte(bk, quedas[tipo_de(s, c)]) or (s.queda_mot ~= nil and bk == s.queda_mot[1])), bk
end
-- v121: tirar um corpo do jogo, sempre depois do item dele
function junta.apagar(id, s, c)
    -- v121: chefe da historia nunca: as cenas do fim da luta usam o corpo dele, e o jogo daqui procuraria quem ja nao existe
    local t = tipo_de(s, c)
    if (t:find("^Ch1f") or t:find("^Ch1b[57]")) and not (coop_aleatorio_classe and coop_aleatorio_classe(id)) then s.apagar, s.resolvido = nil, true; return end
    if CONSERTOS.vazio and coop_morto_some and not coop_morto_some(id, s, c, os.clock(), ler_pos(c)) then return end
    s.resolvido = true
    s.apagar = nil
    pcall(function() c:call("eliminate") end)
    sumiram = sumiram + 1
end
-- morto pelo parceiro: confere que o jogo daqui terminou a morte; se ele continua agindo, da o golpe de verdade
local function conferir_morto(id, s, c, hp)
    if s.proc or minha_cena or minha_pausa or os.clock() - (s.desde or 0) < NASCENDO or corpo_espera(s, c, os.clock()) then return end -- v98: nada de golpe nem de tirar do jogo no meio de uma cutscene
    local dq = frame - s.morto_em
    if dq > 10 and dq % 5 == 0 then s.proc = morte_processada(c); if s.proc then return end end
    if (s.mx or 0) >= GRANDE or s.chefe or s.luta then
        -- chefe e minichefe: insiste no golpe mesmo que o parceiro ja tenha parado de contar
        if dq % 10 == 0 and os.clock() - s.morto_t < 20 then morte_do_parceiro(id, s, c, hp) end
        return
    end
    if dq > 10 and not s.reforcou and not (s.mp_golpe and os.clock() - s.mp_golpe < 0.35) then
        if s.mp_golpe or morrendo(s, c) then s.reforcou = true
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
            -- v115: agarrado em voce (ou com voce caido do lado), sumir com ele deixava o seu personagem preso no golpe
            if not morrendo(s, c) and not junta.em_cima(c) then junta.apagar(id, s, c) end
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
local function mestre(id, s, agora, pe)
    local reserva = nil
    if s.luta and pe then
        -- v118: Krauser e Saddler: o mesmo, mas quem esta bem mais longe da luta passa a vez (com folga, para nao ficar indo e voltando)
        local dist, menor = {}, nil
        for k = 1, 4 do
            if (k == eu_n() or tem_ele(k, id, s, agora)) and not fora_da_luta(k, agora) then
                dist[k] = k == eu_n() and math.sqrt(longe2(pe, eu_pos[1], eu_pos[2], eu_pos[3])) or dist_de(k, pe)
                menor = math.min(menor or 1e9, dist[k])
            end
        end
        for k = 1, 4 do if dist[k] and dist[k] <= menor + (dono_n(s) == k and 25 or 15) then return k end end
    end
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
        elseif (s.chefao or s.luta) and s.h_dono ~= 2 and agora - s.dono_t > 1 and mestre(id, s, agora, pe) == eu_n() then tomar(s, agora) end
        return
    end
    -- eu mando: so quem manda entrega (assim nunca dois decidem diferente)
    local caido = fora_da_luta(eu_n(), agora)
    if not mk or s.h == 2 or (s.h and not caido) or agora - s.dono_t < minimo(s, 1.5) then s.cand = nil; return end
    if s.chefao or s.luta then
        local m = mestre(id, s, agora, pe)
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
-- v119: os dois no mesmo inimigo. Eu no meio de um golpe que prende ele em mim, e o outro mata: o tiro que mata entrava no meio do golpe e
-- separava os dois corpos com a animacao pela metade. A morte e o dano se repetem no pacote: valem assim que o golpe acaba (no maximo 6 s).
-- Quando e ele que ME segura nada muda: matar quem me segura e o que me solta.
local golpe_em, golpe_alvo = nil, nil -- desde quando, e o contexto de quem estava mais perto quando comecou
local function ler_preso(ctxp)
    preso = false
    local meu = false
    if ctxp then pcall(function()
        preso = p_preso(ctxp) == true or p_agarrado(ctxp) == true
        if not preso and p_golpe(ctxp) == true then preso, meu = true, true end
    end) end
    if not meu then golpe_em, golpe_alvo = nil, nil
    elseif not golpe_em and CONSERTOS.golpe then
        golpe_em = os.clock()
        local md = 4.84
        for _, c in pairs(eu_pos and por_id or {}) do
            local ok, d = pcall(function() return ler_vida(ler_hp(c)) > 0 and longe2(ler_pos(c), eu_pos[1], eu_pos[2], eu_pos[3]) end)
            if ok and d and d < md then md, golpe_alvo = d, c:get_address() end
        end
    end
end
function junta.meu_golpe(s, c)
    return golpe_alvo ~= nil and not s.luta and os.clock() - golpe_em < 6 and c:get_address() == golpe_alvo
end
-- v111: a cena em que um inimigo mata voce de uma vez (motosserra, garrador...). Quem pede a tela de morte e a animacao DELE, no
-- ponto certo. Se outro jogador mandava nele, a copia da animacao e do lugar entrava por cima: a cena nunca chegava nesse ponto, a
-- tela ficava parada e o corpo dele por dentro do seu. Agora, do comeco da cena ate voce voltar, esse inimigo fica com o jogo daqui.
local matador, matador_em = nil, -100
pcall(function()
    local a
    for _, m in ipairs(sdk.find_type_definition("chainsaw.BehaviorTreeAction_MFSM_GoGameOver"):get_methods()) do
        if m:get_name() == "start" and m:get_num_params() == 1 then
            sdk.hook(m, function(args) a = nil; pcall(function() a = sdk.to_managed_object(args[2]) end) end, function(r)
                pcall(function() local c = a and a:call("get_Context"); if c then matador, matador_em = c:get_address(), os.clock() end end)
                a = nil
                return r
            end)
            break
        end
    end
end)
-- v121: El Gigante, Mendez, Salazar e outros grandes seguram voce longe do proprio pe (na mao, nas costas), e a distancia sozinha nao via: num
-- jogo que nao manda nele, a animacao, o giro e o lugar de la entravam por cima do golpe em dupla. Aqui vale o que o jogo diz: o alvo dele sou eu
local function grande_me_tem(c)
    local ok, v = pcall(function()
        local go = coop_inimigos_grandes and ler_go(c)
        if not go or not coop_inimigos_grandes[go:get_address()] then return false end
        local g = c:call("get_GrappleTarget")
        return g ~= nil and g:get_address() == area_corpo
    end)
    return ok and v
end
-- v121: ele esta, neste jogo, com a Ashley num golpe em dupla (na perseguicao o Mendez pega ela caida no chao, e cada jogo decide isso sozinho):
-- ate soltar, nada de animacao nem de lugar por cima
local as_q, as_corpo, as_leva = -1, nil, nil
local function com_a_ashley(s, c)
    if as_q ~= frame then
        as_q, as_corpo, as_leva = frame, nil, nil
        pcall(function()
            local p = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPartnerContextRef")
            as_leva = p ~= nil and p:call("get_IsJacked") ~= true
            if p and (not as_leva or p:call("get_IsKidnapped") == true) then as_corpo = p:call("get_BodyGameObject"):get_address() end
        end)
    end
    if not as_corpo or as_leva and tipo_de(s, c) ~= "Ch1b5z1Context" then return false end -- levada no ombro: so o Mendez (os outros, o coop_ashley.lua ja cuida)
    local ok, v = pcall(function() local g = c:call("get_GrappleTarget"); return g ~= nil and g:get_address() == as_corpo end)
    return ok and v
end
local function em_cima(c)
    if matador then
        local ha = os.clock() - matador_em
        if ha > 25 or (ha > 1.5 and leon_vivo) then matador = nil
        elseif c:get_address() == matador then return true, 0 end
    end
    if not leon_vivo and eu_pos then -- qualquer morte: quem esta em volta de voce termina o que estava fazendo
        local p = ler_pos(c)
        local d = p and longe2(p, eu_pos[1], eu_pos[2], eu_pos[3]) or 1e9
        if d < 9 then return true, d end
    end
    if not preso or not eu_pos then return false end
    local p = ler_pos(c)
    local d = p and longe2(p, eu_pos[1], eu_pos[2], eu_pos[3]) or 1e9
    return d < 4.84 or grande_me_tem(c), d
end
junta.em_cima = em_cima
junta.camada, junta.morrendo, junta.golpear, junta.trocar = camada, morrendo, golpear, trocar -- v117: para o coop_corpo.lua

-- acertei um inimigo de outro: assumo na hora, a nao ser que ele esteja segurando alguem, seja chefao, ou tenha trocado de dono
-- agora ha pouco. Se o dono tambem esta acertando ele (h = 1), espera mais: senao a posse iria e voltaria a cada tiro
local function pode_assumir(s, agora)
    return not s.chefao and not s.luta and s.h_dono ~= 2 and agora - s.dono_t >= minimo(s, s.h_dono == 1 and 1.2 or 0.4)
end
local function quadro()
    local cm = unico("chainsaw.CharacterManager")
    local lista = cm and cm:call("get_EnemyContextList")
    if not lista then vivos_agora = {}; pcall(conferir_area, nil); return end
    local agora = os.clock()
    if coop_novos then coop_novos(seq_processado, function(k, r, J) processar_remoto(k, r, J.chegou) end) end
    local ctxp = jogador_eu()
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
    local com_fases = coop_fases ~= nil and alguem_ativo(agora)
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
            s = { o = s.o, dono = s.dono, dono_t = s.dono_t, b_em = agora, dd_dele = {}, dd_rec = {}, k_de = {}, g_igual = {}, f_de = {}, dif_em = {}, fila = {} }
            S[id] = s
        end
        x.s, s.k, s.visto, s.ca, s.q_visto, s.id = s, x.k, agora, ca, frame, id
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
        if s.dano_fila and v > 1 and not minha_cena and not minha_pausa and agora - (s.fila_t or 0) >= 0.25 then
            local antes = s.ultimo_hp
            if not antes or v >= antes then dano_do_parceiro(s, c, hp, v, 0); v = ler_vida(hp) or v; x.v = v end
        end
        -- voce tirou vida dele (nao veio do parceiro)
        if s.ultimo_hp and v < s.ultimo_hp then
            s.dd_meu = (s.dd_meu or 0) + (s.ultimo_hp - v)
            s.hit_t = agora
            -- quem acertou por ultimo manda, para a reacao ao tiro aparecer nos dois. Se ele esta segurando o parceiro,
            -- ou acabou de trocar de dono, a reacao toca so aqui por um instante
            if s.dono and s.dono ~= "eu" and v > 0 then
                if pode_assumir(s, agora) then tomar(s, agora) elseif not s.luta then s.reage_ate, s.quer_ate = agora + 0.5, agora + 0.6 end
            end
        end
        if not (s.esperado_ate and frame <= s.esperado_ate and v > (s.ultimo_hp or v)) then s.ultimo_hp = v end
        if s.quer_ate then -- o seu tiro chegou logo depois de uma troca: assume assim que der
            if agora > s.quer_ate or s.dono == "eu" or v <= 0 then s.quer_ate = nil
            elseif pode_assumir(s, agora) then s.quer_ate = nil; tomar(s, agora) end
        end
        -- v6: em que fase ele esta (na hora em que a vida zera ou sobe; fora isso, 4 vezes por segundo)
        if com_fases and coop_fases.tem(s, c) then
            local dq = s.morto_em and frame - s.morto_em
            if s.trocando or (v <= 0 and (not dq or dq <= 4)) or (v > 0 and ((frame + i) % 15 == 0 or s.v_antes ~= v)) then coop_fases.olhar(s, c, v, agora) end
            s.v_antes = v
            if s.trocando and s.morto_em then -- a troca so apareceu um ou dois quadros depois da vida zerar: aquilo nao foi morte
                local m = mortos[id]
                if m then m.g = math.max(0, m.g - 1) end
                s.morto_em, s.proc = nil, nil
            end
            if s.trocou_em == agora and v > 0 then -- ficou de pe na fase nova: uma ordem de morrer dada no comeco da troca nao valeu, e pode vir de novo
                s.matou, s.sem_fase, s.morte_parceiro, s.mp_t, s.morto_remoto, s.resolvido, s.reforcou = nil, nil, nil, nil, nil, nil, nil
                s.queda_ok, s.queda_ini, s.queda_mot, s.insistiu, s.grande_morto = nil, nil, nil, nil, nil
                s.mp_golpe, s.caiu, s.cq_k, s.cq_f, s.cq_chao = nil, nil, nil, nil, nil
                G[id], G2[id] = nil, nil
            end
            -- sem corpo na cena (longe demais): espera chegar perto, sem gastar as tentativas
            if s.f_quer and v > 0 and not s.trocando and not minha_pausa and not minha_cena and not em_cima(c) and agora - s.desde > 1 and ler_go(c) and not corpo_espera(s, c, agora) then
                local deu = false
                local function golpe(dano, mata) deu = golpear(s, c, hp, dano, mata); return deu or sem_modelo and "espera" end
                local antes = s.f_quer
                if coop_fases.forcar(id, s, c, hp, v, agora, golpe) then
                    if deu then s.ultimo_hp, s.esperado_ate = 0, frame + 3 end -- a vida que cai com este golpe nao e dano seu
                    coop_fases.olhar(s, c, ler_vida(hp) or v, agora)
                elseif antes and not s.f_quer and s.f and s.f & antes == antes and not coop_fases.mesma_vida(s) then s.chegou_em, s.ad = agora, {} end
            end
        end
        -- v117: caido, sem vida (ou fingindo de morto) e se mexendo: termina a morte dele
        if coop_vigia_morto and com_fases and (v <= 0 or s.trocando) and not s.vg_ok and not s.chefe and (s.mx or 0) < GRANDE
            and not minha_cena and not minha_pausa and tipo_de(s, c):find("^Ch1c0") and not (s.morte_parceiro and v <= 0 and not s.proc and s.morto_em and agora - s.morto_t < 5)
            and ler_go(c) and not corpo_espera(s, c, agora) and not s.desl_em then
            local ok, r = pcall(coop_vigia_morto, id, s, c, hp, v, agora, junta)
            if not ok then coop_inimigos_erro = tostring(r)
            elseif r == "sumir" then s.vg_ok, s.apagar = true, true end
        end
        if s.apagar and v <= 0 and not minha_cena and not minha_pausa then junta.apagar(id, s, c) end
        if v <= 0 and s.trocando then
            if not s.dono then s.dono, s.dono_t = "eu", agora end
        elseif v <= 0 then
            if not s.morto_em then
                s.morto_em, s.morto_t = frame, agora
                -- v112: corpo que ja apareceu morto (a area dele carregou de novo) nao e outra morte: contava mais uma, e o inimigo novo
                -- com o mesmo codigo no jogo do parceiro morria sozinho
                if CONSERTOS.morte and s.desde == agora and vezes(id) > 0 then mortos[id].t = agora else anotar_morte(id, s.g_morte) end
            end
            local dq = frame - s.morto_em
            if s.morte_parceiro then conferir_morto(id, s, c, hp)
            elseif dq % 30 == 5 and not s.proc then s.proc = morte_processada(c) end
            if dq == 0 or dq == 5 or dq == 15 or dq == 30 or dq == 60 or dq == 120 then anotar_queda(id, s, c, dq) end
            if s.morto_remoto and not s.resolvido and not s.chefe and not minha_cena and agora - s.morto_remoto > 1.5 then
                if not s.proc and not morte_processada(c) then
                    if cfg.sumir and em_cima(c) then -- v115: agarrado em voce: espera soltar
                    elseif cfg.sumir then junta.apagar(id, s, c) end
                else caidos = caidos + 1; s.resolvido = true end
            end
            if CONSERTOS.vazio and com_fases and coop_morto_olhar and not s.chefe and (s.mx or 0) < GRANDE and not minha_cena and not minha_pausa then
                local tr = corpo_tr(c)
                local okm, em = pcall(coop_morto_olhar, id, s, c, v, agora, tr and tr_pos(tr))
                if not okm then coop_inimigos_erro = tostring(em) end
            end
        else
            vivos = vivos + 1
            local dc
            s.preso, dc = em_cima(c)
            if s.preso and dc < colado_d then colado_novo, colado_d = id, dc end
            s.h = (s.preso or s.segura and agora < s.segura) and 2 or (s.hit_t and agora - s.hit_t < 1.5 and 1) or nil
            if eu and (not s.dono or s.preso or (frame + i) % 6 == 0) then
                local pe = ler_pos(c)
                if pe then decidir_dono(id, s, pe, agora) end
            end
            if not s.dono then s.dono, s.dono_t = "eu", agora end
            if s.dono == "eu" then meus = meus + 1 else dele = dele + 1 end
            if cfg.vida then
                local pe = ler_pos(c)
                local t = pe and draw.world_to_screen(Vector3f.new(pe.x, pe.y + 1.9, pe.z))
                if t then draw.text(tostring(coop_dificuldade_vida and coop_dificuldade_vida(c, v) or v), t.x - 10, t.y, s.dono == "eu" and 0xAA5555FF or 0xAAFFAA55) end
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

-- ===== v113: o corpo de verdade =====
-- O jogo guarda o lugar do inimigo em dois pontos: na imagem (Transform) e no corpo fisico (CharacterController + GroundAdsorber). Ate a
-- v112 o script so mudava a imagem. O corpo ficava para tras, preso numa parede, cerca ou desnivel, e o jogo sempre volta para ele: era
-- por isso que o inimigo do outro sumia ou pulava longe quando voce atirava (na hora em que o seu jogo assumia), e que gente ficava
-- pendurada no ar do lado de fora do caminho. EnemyBodyUpdater.warpPosition e o jeito do proprio jogo de levar os dois juntos.
local MA, lev_q, lev_n = 0, -1, 0
local function chao_de(bu) -- o GroundAdsorber deste corpo, ja pronto para usar; false = este tipo nao tem; nil = ainda nao da
    local g = bu:call("get_GroundAdsorber")
    if not g then return false end
    if g:call("get_RecoveryInfo") == nil or g:call("get_GroundInfo") == nil then return nil end
    return g
end
local tem_warp = {} -- por tipo de corpo
local function levar_corpo(s, c, x, y, z, agora, ja)
    if s.sem_corpo or not CONSERTOS.corpo or agora - (s.desde or agora) < NASCENDO or corpo_espera(s, c, agora) or s.desl_em then return false end
    if lev_q ~= frame then lev_q, lev_n = frame, 0 end
    if lev_n >= 6 and not ja then return false end -- area cheia que acabou de carregar: o resto vai nos quadros seguintes
    lev_n = lev_n + 1
    local ok, feito = pcall(function()
        local bu = c:get_field("_BodyUpdater")
        local go = ler_go(c)
        if not bu or not go or not go_vivo(go) then return false end
        local td = bu:get_type_definition()
        local n = td:get_full_name()
        if tem_warp[n] == nil then tem_warp[n] = td:get_method("warpPosition") ~= nil end
        if not tem_warp[n] then s.sem_corpo = true; return false end
        if chao_de(bu) == nil then return false end
        bu:call("warpPosition(via.vec3)", Vector3f.new(x, y, z))
        return true
    end)
    if not ok then
        s.sem_corpo = true
        pcall(function() log.info("[coop_inimigos] corpo: " .. tostring(feito)) end)
        return false
    end
    if feito then s.lev_t = agora; MA = MA + 1 end
    return feito
end
function coop_inimigos_levados() return MA end -- para teste
-- deixou de seguir (assumi, morreu, trocou de fase): o corpo fica onde voce esta vendo
local function soltar_corpo(s, c, agora)
    local x, y, z = s.wx, s.wy, s.wz
    if not x then return end
    local velho = frame - (s.w_q or -100) > 3
    s.wx, s.wy, s.wz, s.w_q = nil, nil, nil, nil
    if s.chefe or pendurado(s, c, agora) or com_a_ashley(s, c) then return end
    local tr = corpo_tr(c)
    local p = tr and tr_pos(tr)
    if not p then return end
    local longe = longe2(p, x, y, z) > 0.25
    if longe and (velho or s.preso or em_cima(c)) then return end -- no agarrao quem poe ele no lugar e o jogo
    if CONSERTOS.vazio and coop_morto_lugar and (ler_vida(c:call("get_HitPoint")) or 1) <= 0 then -- v121: morreu: so vai para onde ha chao
        if not longe then x, y, z = p.x, p.y, p.z end
        x, y, z = coop_morto_lugar(c, x, y, z)
        if x then levar_corpo(s, c, x, y, z, agora, true) end
        return
    end
    if longe then levar_corpo(s, c, x, y, z, agora, true) else levar_corpo(s, c, p.x, p.y, p.z, agora, true) end
end

-- seguir: o inimigo e de outro jogador e ha amostras (do dono, ou do dono anterior enquanto as do novo nao chegam)
local function pode_seguir(id, s, agora, c)
    return s.dono ~= "eu" and s.b and s.b_em and rede[s.b_de].off and agora - s.b_em < silencio(s) and not s.morto_em and not s.preso and not s.chefe
        and not repetidos[id] and not s.trocando and not (s.trocou_em and agora - s.trocou_em < 0.5) -- v6: trocando de fase, quem anima e o jogo daqui
        and not em_cima(c) and not s.b_pend and not pendurado(s, c, agora) and not corpo_espera(s, c, agora) and not s.desl_em and not com_a_ashley(s, c)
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
    -- v113: quanto o jogo daqui tirou ele do lugar em que o script deixou no quadro passado: o corpo esta preso noutro ponto
    local arrasta = s.novo_corpo
    if s.wx and frame - s.w_q <= 2 then
        local lim = 0.3 + 12 * dt
        if longe2(p, s.wx, s.wy, s.wz) > lim * lim then arrasta = true end
    elseif not s.wx then arrasta = true end -- comecou a seguir agora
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
    -- v113: no ar, a altura sai da linha do parceiro (o que falta some aos poucos) e nao do corpo daqui, que esta caindo: era o que
    -- fazia ele piscar entre o alto e o chao. So volta para a altura daqui quando o corpo daqui esta mesmo no chao
    if not CONSERTOS.altura then
        if s.y_ate and frame <= s.y_ate and math.abs(dy) > 0.02 then ny = p.y + dy * sobe end
    elseif s.y_ate then
        if frame > s.y_ate then
            local no_chao = true
            pcall(function()
                local g = chao_de(c:get_field("_BodyUpdater"))
                if g then no_chao = g:call("get_Ground") == true end
            end)
            if no_chao then s.y_ate, s.ey = nil, nil else s.y_ate = frame + 12 end
        end
        if s.y_ate then
            s.ey = (s.ey or (s.wy or p.y) - ty) * (1 - sobe)
            ny = ty + s.ey
        end
    end
    local passo = math.abs(nx - p.x) + math.abs(nz - p.z) + math.abs(ny - p.y)
    if passo > 0.004 then
        if (arrasta or passo > 1) and agora - (s.lev_t or -1) > 0.25 and not s.chefao and levar_corpo(s, c, nx, ny, nz, agora) then s.novo_corpo = nil
        else
            s.novo_corpo = arrasta or nil
            p.x, p.y, p.z = nx, ny, nz
            tr:call("set_Position", p)
        end
    end
    s.wx, s.wy, s.wz, s.w_q = nx, ny, nz, frame
    if q then
        local r = tr_rot(tr)
        if math.abs(r.x * q[1] + r.y * q[2] + r.z * q[3] + r.w * q[4]) < 0.99998 then tr:call("set_Rotation", nlerp(r, q[1], q[2], q[3], q[4], gira)) end
    end
end

-- antes de o jogo andar com os corpos: quem saiu das maos do outro neste quadro fica com o corpo no lugar em que aparece
re.on_pre_application_entry("UpdateBehavior", function()
    if minha_pausa or minha_cena then return end
    local agora
    for _, x in ipairs(vivos_agora) do
        local s = x.s
        if s and s.wx then
            agora = agora or os.clock()
            local ok, segue = pcall(pode_seguir, x.id, s, agora, x.c)
            if not ok or not segue then pcall(soltar_corpo, s, x.c, agora) end
        end
    end
end)

re.on_pre_application_entry("LateUpdateBehavior", function()
    if minha_pausa or minha_cena then return end
    local agora = os.clock()
    local dt = ultimo_t and (agora - ultimo_t) or 0.016
    ultimo_t = agora
    if dt <= 0 or dt > 0.1 then dt = 0.016 end
    local some, gira, sobe = math.exp(-dt / 0.12), 1 - math.exp(-dt * (CONSERTOS.giro and 45 or 22)), 1 - math.exp(-dt * 14)
    for _, x in ipairs(vivos_agora) do
        local s = x.s
        -- v121: morreu neste mesmo quadro: o lugar do dono nao entra mais por cima (o corpo e solto no proximo, com chao conferido)
        if s and CONSERTOS.vazio and not s.morto_em and x.hp and (ler_vida(x.hp) or 1) <= 0 then s.segue = false
        elseif s and pode_seguir(x.id, s, agora, x.c) then
            local ok, e = pcall(seguir_lugar, x, s, agora, dt, some, gira, sobe)
            if not ok then coop_inimigos_erro = tostring(e) end
        elseif s then
            s.segue = false
            if s.wx then pcall(soltar_corpo, s, x.c, agora) end
        end
    end
end)

-- animacao: o inimigo em que o parceiro manda toca a mesma coisa aqui, no mesmo ponto
-- v113: a IA daqui pediu uma animacao, e o script pos a do outro por cima. Quando o outro deixa de mandar (ou a animacao dele nao existe
-- neste jogo), a IA continua achando que a dela esta tocando e nao pede de novo: o inimigo ficava duro na ultima pose, deslizando.
-- Entao a dela volta, no ponto em que estaria.
local function guardar_local(s, lay, b, m, agora)
    if s.dev_q or vazio(b) or vazio(m) or b * 65536 + m == s.posta then return end
    local l = s.loc
    if l and l.b == b and l.m == m then l.f, l.t = ler_quadro(lay) or 0, agora else s.loc = { b = b, m = m, f = ler_quadro(lay) or 0, t = agora } end
end
local function devolver_animacao(s, c, agora)
    local l = s.loc
    local lay = s.posta and camada(s, c)
    if not lay then s.posta, s.dev_q = nil, nil; return end
    local b, m = ler_banco(lay), ler_mot(lay)
    if s.dev_q then -- ja voltou: agora que o tamanho dela e conhecido, vai para o ponto certo
        if b == l.b and m == l.m then
            local fim, f = lay:call("get_EndFrame") or 0, l.f + (agora - l.t) * 60
            if fim > 1 then
                if lay:call("get_Loop") == true then f = f % fim else f = math.min(f, fim - 1) end
                lay:call("set_Frame", f)
            end
        end
        s.posta, s.dev_q, s.loc, s.dev_t = nil, nil, nil, nil
        return
    end
    if b * 65536 + m ~= s.posta then s.posta, s.dev_t = nil, nil; return end -- a IA daqui ja pediu outra
    s.dev_t = s.dev_t or agora
    if agora - s.dev_t > 3 then s.posta, s.dev_t = nil, nil; return end
    local acabou = lay:call("get_Loop") ~= true and (ler_quadro(lay) or 0) >= (lay:call("get_EndFrame") or 0) - 1.5
    -- agarrando voce: o golpe e do jogo daqui, inteiro. E o pedido que a IA fez neste quadro so aparece no proximo: espera uns quadros
    if em_cima(c) then s.posta, s.dev_t = nil, nil; return end
    s.dev_f = s.dev_t == agora and frame or s.dev_f or frame
    if frame - s.dev_f < 3 or not acabou and agora - s.dev_t < 0.35 then return end
    if l and (l.b ~= b or l.m ~= m) and trocar(s, lay, l.b, l.m, 0.0, 10.0) then s.dev_q = frame else s.posta, s.dev_t = nil, nil end
end
local function seguir_animacao(s, c, agora)
    do_quadro(s, agora)
    local an, f = s.an, s.af
    if not an or not an.b or (s.reage_ate and agora < s.reage_ate) then return end
    local lay = camada(s, c)
    if not lay then return end
    local b, m = ler_banco(lay), ler_mot(lay)
    local chave = an.b * 65536 + an.m
    if b ~= an.b or m ~= an.m then
        if CONSERTOS.pose then guardar_local(s, lay, b, m, agora) end
        if s.nao_tem == chave and (not CONSERTOS.pose or agora - (s.nao_t or 0) < 1) then if CONSERTOS.pose then devolver_animacao(s, c, agora) end return end
        local nova = s.tocando ~= chave
        -- a IA daqui tentou outra coisa: volta no mesmo quadro, antes de aparecer. Se ela insistir muito, espera entre
        -- uma volta e outra (cada troca pode repetir um som)
        if agora - (s.ins_t or 0) > 1 then s.ins_t, s.ins_n = agora, 0 end
        local espera = (s.ins_n < 5 and 1) or (s.ins_n < 12 and 3) or 8
        if s.chefao then espera = s.ins_n < 5 and 3 or 10 end
        if nova or frame - (s.troca_em or -100) >= espera then
            if not trocar(s, lay, an.b, an.m, math.max(0, f), nova and (s.chefao and 8.0 or 5.0) or (s.chefao and 4.0 or 2.0)) then s.nao_tem, s.nao_t = chave, agora; return end
            s.posta, s.dev_t, s.dev_q = chave, nil, nil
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

-- v112: ja no chao, o jogo daqui comecava a morte dele do zero: o corpo levantava e caia de novo. A segunda queda vai direto para o fim
local function fica_no_chao(s, c, agora)
    local ini = s.caiu or s.queda_ini
    if not ini or agora - ini > 8 then return end
    local lay = camada(s, c)
    if not lay then return end
    local b, m, f = ler_banco(lay), ler_mot(lay), ler_quadro(lay) or 0
    if vazio(b) or vazio(m) then s.cq_chao = true; s.cq_k = nil; return end
    if not banco_morte(b, quedas[tipo_de(s, c)]) then return end
    local fim, k = lay:call("get_EndFrame") or 0, b * 65536 + m
    local de_novo = s.cq_k ~= nil and k ~= s.cq_k or s.cq_k == nil and s.cq_chao or s.cq_f ~= nil and f < s.cq_f - 15
    if s.cq_chao and de_novo and fim > 4 and f < fim * 0.6 then
        lay:call("set_Frame", fim - 2)
        f = fim - 2
        s.mexido = true -- v121: o item dele e conferido depois
    end
    if agora - ini > 1.0 and (fim <= 4 or f >= fim * 0.6) then s.cq_chao = true end
    s.cq_k, s.cq_f = k, f
end
-- v113: a animacao e copiada inimigo por inimigo, sempre que os dois jogos tem o mesmo tipo nele. Ate a v112, UM inimigo diferente (ou
-- marcado assim por engano depois de um Reset scripts) desligava a copia de TODOS: so o lugar vinha, e eles deslizavam com outra animacao
local function mesma_especie(s)
    if not CONSERTOS.especie then return not (coop_aleatorio_dif and coop_aleatorio_dif[s.b_de]) and (not s.k_de[s.b_de] or s.k_de[s.b_de] == s.k) end
    local k = s.k_de[s.b_de]
    if k then return k == s.k end
    return not (coop_aleatorio_dif and coop_aleatorio_dif[s.b_de])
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
        if s.mp_golpe and not s.queda_ini and not s.queda_ok then -- o tiro que mata ja foi dado: a queda e a do jogo
            if morrendo(s, c) or morte_processada(c) then s.queda_ok, s.caiu = true, s.caiu or agora
            elseif agora - s.mp_golpe < 0.35 then return end
        end
        if CONSERTOS.morte and s.queda_ok then fica_no_chao(s, c, agora) end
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
    -- v117: morreu neste mesmo quadro (a conta dos mortos so e feita no proximo): por a animacao do dono por cima apagava a queda, e ele
    -- ficava no chao repetindo o que o outro ainda fazia
    elseif not (x.hp and (ler_vida(x.hp) or 1) <= 0) and pode_seguir(id, s, agora, c) and mesma_especie(s) then
        seguir_animacao(s, c, agora)
    elseif CONSERTOS.pose and s.posta and not s.morto_em and not s.trocando and not s.chefe then devolver_animacao(s, c, agora)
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
    foguete, no_golpe = {}, nil
    fichas, modelo_por_go, modelo_geral, modelo_tipo, vivos_agora, mortos = {}, {}, nil, {}, {}, {}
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
        s.f_de[k], s.dif_em[k], s.fila[k] = nil, nil, nil
        if s.b_de == k then s.b, s.segue = nil, false end
    end
end
-- o MEU numero mudou (entrei numa sessao, saiu quem hospedava): o que era meu continua meu
coop_ao_mudar_lugar = coop_ao_mudar_lugar or {}
coop_ao_mudar_lugar[#coop_ao_mudar_lugar + 1] = function(_, novo)
    for _, s in pairs(S) do if s.dono == novo then definir(s, "eu", os.clock()) end end
end
