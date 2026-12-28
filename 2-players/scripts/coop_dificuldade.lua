-- RE4 Coop: dificuldade dos inimigos (v117). Vida, dano e firmeza dos inimigos, com valores proprios para chefes e minichefes.
-- Desligado de fabrica: em 100% (ou desligado) nenhum gancho e posto e o jogo fica como sempre foi. So quem hospeda escolhe, e vale para
-- todos. Este arquivo e igual na versao de 2 e na de 4 jogadores.
-- COMO FUNCIONA. A vida dos inimigos NUNCA e mexida: ela e dividida entre os jogos, passa de um dono para outro, troca de fase e volta em
-- save, e multiplicar ali contaria duas vezes. Quem muda e o GOLPE, no unico lugar por onde o jogo passa cada acerto de verdade, uma vez
-- por acerto, no jogo de quem deu ou levou. Inimigo com 200% de vida = cada acerto tira metade. O dano que vai para os outros no pacote
-- ja e o final, e o golpe que o script copia (golpear) nao passa por aqui. Por isso vale uma vez so, em qualquer troca de dono, inimigo
-- sorteado, transformacao, chefe de varias fases ou barra de vida.
-- v118: no inimigo, o golpe muda em HitManager.hitSetting, com o dano JA pronto (arma, pontos fracos, dificuldade do jogo), logo antes de o
-- jogo ver se ele morre; e quem levou e perguntado ao proprio controle de dano. No jogador continua em HitManager.calcInfo, antes da conta
-- do jogo, porque e la dentro que o jogo decide a ultima chance (ficar com 1 de vida).
-- A vida que o mod escreve em cima dos inimigos (F10) mostra quanto ele aguenta na dificuldade de agora (coop_dificuldade_vida).
-- Campo do pacote: df = { versao, nivel, vida, dano, firmeza, vida_chefe, dano_chefe, firmeza_chefe } em por cento; nivel 0 = desligado.
local ARQ, VERSAO = "coop/dificuldade.json", 1
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
-- ordem dos valores: vida, dano e firmeza dos comuns; vida, dano e firmeza dos chefes e minichefes
local NIVEIS = {
    { "normal", "Normal", "Normal", { 100, 100, 100, 100, 100, 100 } },
    { "dificil", "Difícil", "Hard", { 125, 125, 110, 115, 115, 100 } },
    { "muito", "Muito difícil", "Very hard", { 150, 150, 125, 130, 130, 110 } },
    { "pesadelo", "Pesadelo", "Nightmare", { 200, 200, 150, 160, 160, 125 } },
}
local LIVRE = 5 -- numero do nivel "ajuste proprio"
local LIMITE = { { 50, 500 }, { 50, 300 }, { 50, 300 }, { 50, 300 }, { 50, 300 }, { 50, 300 } }
local function valor(i, x)
    x = tonumber(x)
    if not x or x ~= x then return 100 end
    return math.floor(math.max(LIMITE[i][1], math.min(LIMITE[i][2], x)) + 0.5)
end
local function valores(t) local r = {}; for i = 1, 6 do r[i] = valor(i, type(t) == "table" and t[i]) end; return r end

local cfg = { nivel = 1, v = valores(), campanha = false } -- v = o ajuste proprio; campanha = vale tambem sem inimigos aleatorios
pcall(function()
    local c = json.load_file(ARQ)
    if type(c) ~= "table" then return end
    if c.nivel == 1 or c.nivel == 2 or c.nivel == 3 or c.nivel == 4 or c.nivel == LIVRE then cfg.nivel = c.nivel end
    if type(c.v) == "table" then cfg.v = valores(c.v) end
    cfg.campanha = c.campanha == true
end)
local salvar_em = nil -- arrastar a barra muda o valor a cada quadro: grava 1 s depois da ultima mudanca
local function mudou() salvar_em = os.clock() + 1 end
local function v_de(n) return n == LIVRE and cfg.v or NIVEIS[n][4] end
local function tudo_100(t) for i = 1, 6 do if t[i] ~= 100 then return false end end return true end

-- ===== quem manda =====
local modo, modo_em = "parado", -10
local function sessao()
    if coop_sessao then return coop_sessao() end
    if os.clock() - modo_em > 2 then -- versao de 2 jogadores
        modo_em = os.clock()
        pcall(function() modo = (json.load_file("coop/status.json") or {}).modo or "parado" end)
    end
    return modo
end
local function do_host() -- o pacote de quem hospeda, se chegou ha pouco
    if coop_do_host then return coop_do_host(3) end
    local r = coop_ler_remoto and coop_ler_remoto()
    -- o primeiro pacote depois de abrir o mod e o que ficou no disco da ultima sessao: so vale a partir do segundo
    if r and coop_remoto_chegou and (coop_remoto_seq or 2) >= 2 and os.clock() - coop_remoto_chegou < 3 then return r end
end
local function sorteado_aqui() -- este jogo esta com inimigos aleatorios?
    local f = coop_extras and coop_extras.al
    local ok, x = pcall(function() return f and f() end)
    return ok and type(x) == "table" and (tonumber(x[3]) or 0) > 0
end
local aqui = false          -- este jogo esta no modo aleatorio (olhado 1 vez por segundo)
local do_dono, dono_em = nil, -100 -- o que quem hospeda mandou por ultimo
-- o que vale agora: { n = nivel, v = valores } ou nil. O convidado so obedece a quem hospeda; na queda de sinal ou no carregamento dele
-- continua o ultimo valor, por ate 60 s
local function calcular()
    local n, v
    if sessao() == "entrar" then
        local r = do_host()
        if r then
            local d = type(r.df) == "table" and tonumber(r.df[1]) == VERSAO and r.df or nil
            local k = d and tonumber(d[2]) or 0
            do_dono = k >= 1 and k <= LIVRE and { n = math.floor(k), v = valores({ d[3], d[4], d[5], d[6], d[7], d[8] }) } or nil
            dono_em = os.clock()
        elseif os.clock() - dono_em > 60 then do_dono = nil end
        if not do_dono then return nil end
        n, v = do_dono.n, do_dono.v
    else
        do_dono, dono_em = nil, -100
        if not (cfg.campanha or aqui) then return nil end
        n, v = cfg.nivel, v_de(cfg.nivel)
    end
    if tudo_100(v) then return nil end
    return { n = n, v = v }
end
local agora_vale = nil
coop_extras = coop_extras or {}
coop_extras.df = function()
    if sessao() ~= "hospedar" then return nil end
    local a = agora_vale
    if not a then return { VERSAO, 0 } end
    return { VERSAO, a.n, a.v[1], a.v[2], a.v[3], a.v[4], a.v[5], a.v[6] }
end

-- ===== quem e quem =====
-- comuns: aldeao, zelote, soldado, o do parasita na cabeca, novistador e aranha. Todo o resto de 200000 a 200099 e chefe ou minichefe.
-- Cobra, galinha, peixe e outros bichos (81xxx) ficam de fora
local COMUM = { [200000] = true, [200001] = true, [200002] = true, [200004] = true, [200005] = true, [200009] = true }
local MINI = { B = true, H = true, K = true, G = true, J = true, R = true, M = true, D = true, L = true, P = true, I = true, F = true } -- letras do coop_aleatorio
-- regenerador e Verdugo recuperam vida ou foram feitos para quase nao morrer: a vida deles para em 150%, senao virariam impossiveis
local TETO_VIDA = { [200012] = 150, [200015] = 150 }
local function tipo_de(c, id) -- { b = 0 (comum) ou 3 (chefe), k = numero do tipo, mx = vida cheia }; false = nao mexe
    local k = c:call("get_KindID")
    if type(k) ~= "number" or not (k >= 200000 and k < 200100 or k == 81109) then return false end
    local hp = c:call("get_HitPoint")
    local mx = hp and hp:call("get_DefaultHitPoint") or 0
    local chefe = not COMUM[k] or mx >= 3000
    if not chefe and coop_aleatorio_classe then
        pcall(function() local l = coop_aleatorio_classe(c:call("get_SpawnerID"):call("ToString()")); chefe = l ~= nil and MINI[l] == true end)
    end
    return { b = chefe and 3 or 0, k = k, mx = mx }
end
local vida_do_tipo -- a mesma conta para o golpe e para a vida escrita em cima dele
local function gerente() return sdk.get_managed_singleton("chainsaw.CharacterManager") end
local frame, lista_q, lista = 0, -1, {} -- endereco do corpo -> contexto dos inimigos deste quadro (so montada quando ha acerto)
local eu_end = nil
local function inimigos()
    if lista_q == frame then return lista end
    lista_q, lista, eu_end = frame, {}, nil
    local cm = gerente()
    local eu = cm and cm:call("getPlayerContextRef")
    local corpo = eu and eu:call("get_BodyGameObject")
    eu_end = corpo and corpo:get_address() or nil
    local l = cm and cm:call("get_EnemyContextList")
    for i = 0, (l and l:call("get_Count") or 0) - 1 do
        local c = l:call("get_Item", i)
        local go = c and c:call("get_BodyGameObject")
        local a = go and go:get_address()
        if a then lista[a] = { c = c } end
    end
    return lista
end
local function ficha(a) -- a = endereco do corpo; nil = nao e inimigo
    local x = a and inimigos()[a]
    if not x then return nil end
    if x.t == nil then x.t = tipo_de(x.c) end
    return x.t or nil
end
local function conta(n, f) -- multiplica sem nunca zerar um golpe que tirava alguma coisa
    return math.max(1, math.min(2000000000, math.floor(n * f + 0.5)))
end
-- quanto sobra de um golpe em um inimigo. Um golpe que ja e 3 vezes a vida cheia dele e para matar (faca pelas costas, foguete): fica igual
local function golpe_no_inimigo(v, t, dano)
    if dano <= 0 or t.mx > 0 and dano >= 3 * t.mx then return dano end
    local vida = vida_do_tipo(v, t)
    return vida == 100 and dano or conta(dano, 100 / vida)
end
vida_do_tipo = function(v, t) return TETO_VIDA[t.k] and math.min(v[1 + t.b], TETO_VIDA[t.k]) or v[1 + t.b] end

-- ===== os ganchos (so entram quando a dificuldade vale pela primeira vez) =====
local olhei_em = -10
local erros, contas = 0, { inimigo = 0, jogador = 0, agarrao = 0 }
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 120 then table.remove(linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/dificuldade_log.json", linhas) end
end
local function falhou(onde, e)
    erros = erros + 1
    if erros <= 5 then L("erro em " .. onde .. ": " .. tostring(e):sub(1, 200)) end
end
local function endereco(o) return o and o:get_address() or nil end
-- v118: de quem e este controle de dano (HitController)? Devolve o contexto do personagem, perguntado ao proprio jogo
local T_HIT = nil
local function dono_do_controle(hc)
    if not hc then return nil end
    local ok, c = pcall(function() return hc:call("get_Context") end)
    return ok and c or nil
end
local function controle(p) -- p = argumento do gancho
    local ok, hc = pcall(function()
        local o = sdk.to_managed_object(p)
        return o and o:get_type_definition():is_a("chainsaw.HitController") and o or nil
    end)
    return ok and hc or nil
end
local function controle_de(go)
    if not go then return nil end
    T_HIT = T_HIT or sdk.typeof("chainsaw.HitController")
    local ok, hc = pcall(function() return go:call("getComponent(System.Type)", T_HIT) end)
    return ok and hc or nil
end
local tipos, tipos_n = {}, 0 -- endereco do contexto -> { q = quadro, t = tipo_de }; perguntado de novo a cada 30 quadros
local function tipo_do_contexto(c)
    if not c then return nil end
    local a = c:get_address()
    local x = tipos[a]
    if not x or frame - x.q >= 30 then
        if not x then tipos_n = tipos_n + 1 end
        if tipos_n > 150 then tipos, tipos_n = {}, 1 end
        local td = c:get_type_definition()
        x = { q = frame, t = td ~= nil and td:is_a("chainsaw.EnemyBaseContext") and tipo_de(c) or false }
        tipos[a] = x
    end
    return x.t or nil
end
-- inimigo que levou: 1 = pelo controle que o jogo passou; 2 = pelo controle do corpo atingido; 3 = pelo endereco do corpo
local function achar_alvo(info, p)
    local go = info:call("get_DamageGameObject")
    local c = dono_do_controle(controle(p))
    if c then return tipo_do_contexto(c), c, 1 end
    c = dono_do_controle(controle_de(go))
    if c then return tipo_do_contexto(c), c, 2 end
    local a = endereco(go)
    local t = ficha(a)
    return t, t and lista[a].c, 3
end

-- os primeiros acertos depois de cada mudanca de nivel vao para o registro, com a vida antes e depois: e a prova de que esta valendo
local provas, falta_inimigo, falta_jogador, falta_nada = {}, 15, 8, 3
local function nome_tipo(c) local ok, n = pcall(function() return c:get_type_definition():get_name():gsub("Context$", "") end); return ok and n or "?" end
local function provar(que, c, antes, depois)
    pcall(function()
        local hp = c:call("get_HitPoint")
        local vida = hp:call("get_CurrentHitPoint") or 0
        provas[#provas + 1] = { q = frame + 3, hp = hp, v = vida, m = string.format("%s: dano %d virou %d", que, antes, depois) }
    end)
end
local function conferir_provas()
    if #provas == 0 then return end
    local ficam = {}
    for _, p in ipairs(provas) do
        if frame < p.q then ficam[#ficam + 1] = p
        else
            local ok, v = pcall(function() return p.hp:call("get_CurrentHitPoint") end)
            L(p.m .. string.format("; vida %d ficou %s", p.v, ok and tostring(v) or "?"))
        end
    end
    provas = ficam
end

-- acerto em inimigo: dano ja calculado pelo jogo, antes de ele ver se mata
local function no_inimigo(info, p)
    local v = agora_vale.v
    local d = info:call("get_Damage") or 0
    local t, c, via = achar_alvo(info, p)
    if not t then
        if not c and d > 0 and falta_nada > 0 then falta_nada = falta_nada - 1; L("acerto de " .. d .. " sem achar quem levou (jogador, objeto ou bicho)") end
        return
    end
    local n = golpe_no_inimigo(v, t, d)
    if n ~= d then info:call("set_Damage", n) end
    local f = v[3 + t.b]
    if f ~= 100 then -- firmeza: quanto custa fazer ele cambalear (Wince) ou parar (Stopping). Quebrar partes (Break) fica como no jogo
        info:call("set_Wince", (info:call("get_Wince") or 0) * 100 / f)
        info:call("set_Stopping", (info:call("get_Stopping") or 0) * 100 / f)
    end
    contas.inimigo = contas.inimigo + 1
    if d > 0 and falta_inimigo > 0 and (c:call("get_HitPoint"):call("get_CurrentHitPoint") or 0) > 0 then
        falta_inimigo = falta_inimigo - 1
        provar(string.format("inimigo %s/%s (%s, caminho %d)", nome_tipo(c), tostring(t.k), t.b == 0 and "comum" or "chefe ou minichefe", via), c, d, n)
    end
end
-- acerto em mim: antes da conta do jogo
local function no_jogador(info, p)
    local v = agora_vale.v
    local d = info:call("get_Damage") or 0
    if d <= 0 then return end
    inimigos() -- tambem atualiza o meu corpo (eu_end)
    if not eu_end or endereco(info:call("get_DamageGameObject")) ~= eu_end then return end
    -- so golpe de inimigo: armadilha, fogo do cenario e a sua propria granada ficam como no jogo. So os enderecos sao comparados
    local q = ficha(endereco(info:call("get_AttackOwnerObject"))) or ficha(endereco(info:call("get_AttackGameObject")))
        or tipo_do_contexto(dono_do_controle(controle(p)))
    if not q or v[2 + q.b] == 100 then return end
    local n = conta(d, v[2 + q.b] / 100)
    info:call("set_Damage", n)
    contas.jogador = contas.jogador + 1
    if falta_jogador > 0 then
        falta_jogador = falta_jogador - 1
        pcall(function() provar("voce, de " .. tostring(q.k) .. " (antes das contas do jogo)", gerente():call("getPlayerContextRef"), d, n) end)
    end
end
local postos = false
local function por_ganchos()
    if postos then return end
    postos = true
    local ok, e = pcall(function()
        local m = sdk.find_type_definition("chainsaw.HitManager"):get_method("calcInfo")
        sdk.hook(m, function(args)
            if not agora_vale then return end
            local certo, err = pcall(function() no_jogador(sdk.to_managed_object(args[3]), args[4]) end)
            if not certo then falhou("golpe no jogador", err) end
        end, function(r) return r end)
    end)
    L("gancho do golpe no jogador: " .. (ok and "ok" or tostring(e)))
    ok, e = pcall(function()
        local m = sdk.find_type_definition("chainsaw.HitManager"):get_method("hitSetting")
        sdk.hook(m, function(args)
            if not agora_vale then return end
            local certo, err = pcall(function() no_inimigo(sdk.to_managed_object(args[3]), args[5]) end)
            if not certo then falhou("golpe no inimigo", err) end
        end, function(r) return r end)
    end)
    L("gancho do golpe no inimigo: " .. (ok and "ok" or tostring(e)))
    -- o agarrao que mata: o inimigo faz a conta antes, para escolher a animacao. Sem isto ele soltaria voce e voce cairia morto logo depois
    ok, e = pcall(function()
        local dele = nil
        local m = sdk.find_type_definition("chainsaw.EnemyBehaviorTreeCondition_MFSM_CheckKillPlayer"):get_method("getDamage")
        sdk.hook(m, function(args)
            dele = nil
            if agora_vale then pcall(function() dele = sdk.to_managed_object(args[2]) end) end
        end, function(r)
            local x = dele; dele = nil
            if not x or not agora_vale then return r end
            local certo, novo = pcall(function()
                local c = x:call("get_Context")
                local t = c and tipo_de(c)
                local n = sdk.to_int64(r) & 0xFFFFFFFF
                if not t or n == 0 or n >= 0x7FFFFFFF or agora_vale.v[2 + t.b] == 100 then return nil end
                contas.agarrao = contas.agarrao + 1
                return sdk.to_ptr(conta(n, agora_vale.v[2 + t.b] / 100))
            end)
            if not certo then falhou("agarrao", novo); return r end
            return novo or r
        end)
    end)
    L("gancho do agarrao: " .. (ok and "ok" or tostring(e)))
end

-- para os outros arquivos do mod: um dano que o script tira direto da vida de um inimigo (sem passar por um acerto do jogo) passa por aqui
-- ANTES de ser tirado, uma vez so, no jogo de quem deu o golpe. Dano que chegou no pacote de outro jogador NAO: ele ja vem pronto
function coop_dificuldade_no_inimigo(c, dano)
    if not agora_vale or type(dano) ~= "number" then return dano end
    local ok, n = pcall(function() local t = tipo_de(c); return t and golpe_no_inimigo(agora_vale.v, t, dano) or dano end)
    return ok and n or dano
end
-- v118: a vida para escrever em cima do inimigo: quanto ele aguenta na dificuldade de agora (a do jogo nao muda)
function coop_dificuldade_vida(c, vida)
    if not agora_vale or type(vida) ~= "number" or vida <= 0 then return vida end
    local ok, n = pcall(function() local t = tipo_do_contexto(c); return t and math.max(1, math.floor(vida * vida_do_tipo(agora_vale.v, t) / 100 + 0.5)) end)
    return ok and n or vida
end
function coop_dificuldade_estado() return { vale = agora_vale, cfg = cfg, contas = contas, erros = erros, postos = postos, aqui = aqui } end -- para teste

local disse = nil
re.on_frame(function()
    frame = frame + 1
    local t = os.clock()
    conferir_provas()
    if salvar_em and t >= salvar_em then salvar_em = nil; pcall(json.dump_file, ARQ, cfg) end
    if t - olhei_em < 0.2 and t >= olhei_em then return end
    if math.floor(t) ~= math.floor(olhei_em) then aqui = sorteado_aqui() end
    olhei_em = t
    agora_vale = calcular()
    if agora_vale then por_ganchos() end
    local s = agora_vale and "valendo: " .. table.concat(agora_vale.v, "/") or "desligada"
    if s ~= disse then disse, falta_inimigo, falta_jogador, falta_nada = s, 15, 8, 3; if postos then L(s) end end
end)

-- ===== F10 =====
local function nome(n) if n == LIVRE then return TR("Ajuste próprio", "Custom") end return TR(NIVEIS[n][2], NIVEIS[n][3]) end
local function pct(p, mais, menos, igual) -- "25% a mais de vida"
    if p == 100 then return igual end
    return string.format(p > 100 and mais or menos, math.abs(p - 100))
end
local function resumo(v, i) -- vida, dano e firmeza de um grupo, em palavras
    local l = {
        pct(v[i], TR("%d%% mais vida", "%d%% more health"), TR("%d%% menos vida", "%d%% less health"), TR("vida normal", "normal health")),
        pct(v[i + 1], TR("%d%% mais dano", "%d%% more damage"), TR("%d%% menos dano", "%d%% less damage"), TR("dano normal", "normal damage")),
    }
    if v[i + 2] ~= 100 then l[3] = v[i + 2] > 100 and TR("mais difíceis de atordoar", "harder to stagger") or TR("mais fáceis de atordoar", "easier to stagger") end
    return table.concat(l, ", ")
end
local function explicar(U, v)
    if tudo_100(v) then U.info(TR("Os inimigos ficam como no jogo.", "Enemies stay as they are in the game.")); return end
    U.info(TR("Comuns: ", "Regular: ") .. resumo(v, 1) .. ".")
    U.info(TR("Chefes e minichefes: ", "Bosses and mini-bosses: ") .. resumo(v, 4) .. ".")
    U.info(string.format(TR("Na prática: quem caía com 10 tiros agora leva %d, e um golpe que tirava 10%% da sua vida agora tira %d%%.",
        "In practice: an enemy that took 10 shots now takes %d, and a hit that took 10%% of your health now takes %d%%."), math.ceil(v[1] / 10), math.floor(v[2] / 10 + 0.5)), U.AMARELO)
end
local function em_jogo() local ok, c = pcall(function() return gerente():call("getPlayerContextRef"):call("get_BodyGameObject") end); return ok and c ~= nil end
-- v118: escolher um nivel com um jogo aberto vale na hora, tambem se este jogo nao tem inimigos aleatorios (liga o "campanha normal" sozinho)
local function escolher(n)
    cfg.nivel = n
    if n ~= 1 and not cfg.campanha and em_jogo() and not sorteado_aqui() then cfg.campanha = true end
    olhei_em = -10
    mudou()
end
local BARRAS = {
    { "vida", "Vida", "Health", 10 }, { "dano", "Dano que causam", "Damage they deal", 5 }, { "firme", "Resistência a atordoar", "Stagger resistance", 5 },
}
local function barras(U)
    local v, mexeu = {}, false
    for i = 1, 6 do v[i] = v_de(cfg.nivel)[i] end
    for g = 0, 3, 3 do
        U.info(g == 0 and TR("Inimigos comuns", "Regular enemies") or TR("Chefes e minichefes", "Bosses and mini-bosses"), U.TEXTO)
        for i, b in ipairs(BARRAS) do
            local lim = LIMITE[g + i]
            local m, x = U.barra("dif_" .. b[1] .. g, TR(b[2], b[3]), v[g + i], lim[1], lim[2], b[4], "%")
            if m then v[g + i] = valor(g + i, x); mexeu = true end
        end
    end
    if mexeu then cfg.v = v; escolher(LIVRE) end
end
local fino = false
local function janela(U)
    if fino then
        U.info(TR("100% é o jogo normal. 200% de vida quer dizer o dobro de tiros.", "100% is the normal game. 200% health means twice as many shots."))
        barras(U)
        U.info(TR("Regenerador e Verdugo param em 150% de vida, para continuar dando para matar.", "The Regenerador and Verdugo stop at 150% health, so they can still be killed."))
        local c = U.botoes({ { "dif_volta", TR("Voltar aos níveis", "Back to the levels") }, { "dif_ok", TR("Pronto", "Done"), "cheio" } }, 2, 34)
        if c == "dif_volta" then fino = false elseif c == "dif_ok" then U.popup(nil) end
        return
    end
    U.info(TR("Quanto mais difícil os inimigos ficam?", "How much harder should the enemies be?"), U.TEXTO)
    local l = {}
    for i in ipairs(NIVEIS) do l[i] = { "dif_n" .. i, nome(i), cfg.nivel == i and "marcado" or nil } end
    local c = U.botoes(l, 2, 40)
    for i in ipairs(NIVEIS) do if c == "dif_n" .. i then escolher(i) end end
    if cfg.nivel == LIVRE then U.info(TR("Está com o seu ajuste próprio.", "Using your custom settings."), U.VERDE) end
    explicar(U, v_de(cfg.nivel))
    if not agora_vale and not tudo_100(v_de(cfg.nivel)) and olhei_em > 0 then
        U.info(nome(cfg.nivel) .. ": " .. TR("começa a valer num jogo com inimigos aleatórios.", "it starts in a game with random enemies."), U.AMARELO)
    end
    U.info(TR("Vale para todos e pode mudar no meio do jogo.", "It applies to everyone, and you can change it mid-game."))
    c = U.botoes({ { "dif_fino", TR("Ajustar cada valor", "Adjust each value") }, { "dif_ok", TR("Pronto", "Done"), "cheio" } }, 2, 34)
    if c == "dif_fino" then fino = true elseif c == "dif_ok" then U.popup(nil) end
end
function coop_dificuldade_janela(U) -- o coop_aleatorio.lua abre quando quem hospeda liga os inimigos aleatorios
    if not U.popup then return end
    fino = false
    U.popup(TR("Dificuldade dos inimigos", "Enemy difficulty"), function() janela(U) end)
end
function coop_dificuldade_menu(U) -- F10 > Inimigos, logo depois dos inimigos aleatorios
    U.cartao("ini_dif", TR("Dificuldade dos inimigos", "Enemy difficulty"), function()
        local a = agora_vale
        if sessao() == "entrar" then
            U.info(TR("Só quem hospeda escolhe, e vale para todos.", "Only the host chooses, and it applies to everyone."))
            if a then U.info(TR("Valendo agora: ", "Active now: ") .. nome(a.n), U.VERDE); explicar(U, a.v)
            else U.info(TR("Os inimigos ficam como no jogo.", "Enemies stay as they are in the game.")) end
            return
        end
        local v = v_de(cfg.nivel)
        if a then U.info(TR("Valendo agora: ", "Active now: ") .. nome(a.n), U.VERDE)
        elseif not tudo_100(v) then U.info(nome(cfg.nivel) .. ": " .. TR("começa a valer num jogo com inimigos aleatórios.", "it starts in a game with random enemies."), U.AMARELO) end
        explicar(U, v)
        if U.botoes({ { "dif_abrir", TR("Escolher a dificuldade", "Choose the difficulty") } }, 1, 34) then coop_dificuldade_janela(U) end
        local m, x = U.chave("dif_camp", TR("Usar também na campanha normal", "Use it in the normal campaign too"),
            TR("Desligado: só vale em jogo com inimigos aleatórios.", "Off: it only works in games with random enemies."), cfg.campanha)
        if m then cfg.campanha = x; mudou() end
    end)
end

-- textos nos outros idiomas (o coop_idiomas.lua carrega depois deste): es, fr, de, it, ru
local IDI = {
    ["Hard"] = { "Difícil", "Difficile", "Schwer", "Difficile", "Сложно" },
    ["Very hard"] = { "Muy difícil", "Très difficile", "Sehr schwer", "Molto difficile", "Очень сложно" },
    ["Nightmare"] = { "Pesadilla", "Cauchemar", "Albtraum", "Incubo", "Кошмар" },
    ["Normal"] = { "Normal", "Normal", "Normal", "Normale", "Обычно" },
    ["Custom"] = { "Ajuste propio", "Personnalisé", "Eigene Werte", "Personalizzata", "Свои настройки" },
    ["%d%% more health"] = { "%d%% más de vida", "%d%% de vie en plus", "%d%% mehr Leben", "%d%% di vita in più", "здоровье +%d%%" },
    ["%d%% less health"] = { "%d%% menos de vida", "%d%% de vie en moins", "%d%% weniger Leben", "%d%% di vita in meno", "здоровье −%d%%" },
    ["normal health"] = { "vida normal", "vie normale", "normales Leben", "vita normale", "обычное здоровье" },
    ["%d%% more damage"] = { "%d%% más de daño", "%d%% de dégâts en plus", "%d%% mehr Schaden", "%d%% di danni in più", "урон +%d%%" },
    ["%d%% less damage"] = { "%d%% menos de daño", "%d%% de dégâts en moins", "%d%% weniger Schaden", "%d%% di danni in meno", "урон −%d%%" },
    ["normal damage"] = { "daño normal", "dégâts normaux", "normaler Schaden", "danni normali", "обычный урон" },
    ["harder to stagger"] = { "más difíciles de aturdir", "plus durs à faire chanceler", "schwerer ins Wanken zu bringen", "più difficili da far barcollare", "труднее оглушить" },
    ["easier to stagger"] = { "más fáciles de aturdir", "plus faciles à faire chanceler", "leichter ins Wanken zu bringen", "più facili da far barcollare", "легче оглушить" },
    ["Enemies stay as they are in the game."] = { "Los enemigos quedan como en el juego.", "Les ennemis restent comme dans le jeu.", "Die Gegner bleiben wie im Spiel.", "I nemici restano come nel gioco.", "Враги остаются такими, как в игре." },
    ["Regular: "] = { "Comunes: ", "Ordinaires : ", "Normale: ", "Comuni: ", "Обычные: " },
    ["Bosses and mini-bosses: "] = { "Jefes y minijefes: ", "Boss et mini-boss : ", "Bosse und Minibosse: ", "Boss e mini-boss: ", "Боссы и мини-боссы: " },
    ["In practice: an enemy that took 10 shots now takes %d, and a hit that took 10%% of your health now takes %d%%."] = {
        "En la práctica: quien caía con 10 disparos ahora necesita %d, y un golpe que quitaba el 10%% de tu vida ahora quita el %d%%.",
        "En pratique : un ennemi qui tombait en 10 tirs en demande %d, et un coup qui enlevait 10%% de ta vie en enlève %d%%.",
        "Praktisch: Wer nach 10 Schüssen fiel, braucht jetzt %d, und ein Treffer, der 10%% deines Lebens nahm, nimmt jetzt %d%%.",
        "In pratica: chi cadeva con 10 colpi ora ne richiede %d, e un colpo che toglieva il 10%% della tua vita ora toglie il %d%%.",
        "На деле: враг, которому хватало 10 выстрелов, теперь выдержит %d, а удар, снимавший 10%% здоровья, теперь снимает %d%%." },
    ["Health"] = { "Vida", "Vie", "Leben", "Vita", "Здоровье" },
    ["Damage they deal"] = { "Daño que hacen", "Dégâts infligés", "Schaden, den sie machen", "Danni che infliggono", "Урон, который они наносят" },
    ["Stagger resistance"] = { "Resistencia a aturdirse", "Résistance au chancellement", "Widerstand gegen Wanken", "Resistenza al barcollamento", "Стойкость к оглушению" },
    ["Regular enemies"] = { "Enemigos comunes", "Ennemis ordinaires", "Normale Gegner", "Nemici comuni", "Обычные враги" },
    ["Bosses and mini-bosses"] = { "Jefes y minijefes", "Boss et mini-boss", "Bosse und Minibosse", "Boss e mini-boss", "Боссы и мини-боссы" },
    ["100% is the normal game. 200% health means twice as many shots."] = { "100% es el juego normal. 200% de vida quiere decir el doble de disparos.", "100% est le jeu normal. 200% de vie veut dire deux fois plus de tirs.", "100% ist das normale Spiel. 200% Leben heißt doppelt so viele Schüsse.", "100% è il gioco normale. 200% di vita vuol dire il doppio dei colpi.", "100% — обычная игра. 200% здоровья — вдвое больше выстрелов." },
    ["The Regenerador and Verdugo stop at 150% health, so they can still be killed."] = { "El Regenerador y Verdugo no pasan del 150% de vida, para que se puedan matar.", "Le Regenerador et Verdugo s'arrêtent à 150% de vie, pour rester tuables.", "Regenerador und Verdugo bleiben bei höchstens 150% Leben, damit man sie noch töten kann.", "Il Regenerador e Verdugo si fermano al 150% di vita, così si possono ancora uccidere.", "У Регенерадора и Вердуго не больше 150% здоровья, чтобы их можно было убить." },
    ["Back to the levels"] = { "Volver a los niveles", "Retour aux niveaux", "Zurück zu den Stufen", "Torna ai livelli", "Назад к уровням" },
    ["Done"] = { "Listo", "Terminé", "Fertig", "Fatto", "Готово" },
    ["How much harder should the enemies be?"] = { "¿Cuánto más difíciles quieres a los enemigos?", "À quel point les ennemis doivent-ils être plus durs ?", "Wie viel schwerer sollen die Gegner sein?", "Quanto devono essere più difficili i nemici?", "Насколько сложнее должны стать враги?" },
    ["Using your custom settings."] = { "Con tu ajuste propio.", "Avec tes propres réglages.", "Mit deinen eigenen Werten.", "Con le tue impostazioni.", "Включены ваши настройки." },
    ["It applies to everyone, and you can change it mid-game."] = { "Vale para todos y se puede cambiar en plena partida.", "Cela vaut pour tous et peut changer en pleine partie.", "Gilt für alle und lässt sich mitten im Spiel ändern.", "Vale per tutti e si può cambiare a partita in corso.", "Действует для всех, можно менять прямо в игре." },
    ["Adjust each value"] = { "Ajustar cada valor", "Régler chaque valeur", "Jeden Wert einstellen", "Regola ogni valore", "Настроить вручную" },
    ["Enemy difficulty"] = { "Dificultad de los enemigos", "Difficulté des ennemis", "Schwierigkeit der Gegner", "Difficoltà dei nemici", "Сложность врагов" },
    ["Only the host chooses, and it applies to everyone."] = { "Solo el anfitrión elige, y vale para todos.", "Seul l'hôte choisit, et cela vaut pour tous.", "Nur der Host wählt, und es gilt für alle.", "Sceglie solo l'host, e vale per tutti.", "Выбирает только хост, действует для всех." },
    ["Active now: "] = { "Activo ahora: ", "Actif maintenant : ", "Jetzt aktiv: ", "Attivo ora: ", "Сейчас действует: " },
    ["it starts in a game with random enemies."] = { "empieza a valer en una partida con enemigos aleatorios.", "s'applique dans une partie avec des ennemis aléatoires.", "gilt in einem Spiel mit zufälligen Gegnern.", "parte in una partita con nemici casuali.", "начнёт действовать в игре со случайными врагами." },
    ["Choose the difficulty"] = { "Elegir la dificultad", "Choisir la difficulté", "Schwierigkeit wählen", "Scegli la difficoltà", "Выбрать сложность" },
    ["Use it in the normal campaign too"] = { "Usar también en la campaña normal", "Utiliser aussi dans la campagne normale", "Auch in der normalen Kampagne nutzen", "Usa anche nella campagna normale", "Использовать и в обычной кампании" },
    ["Off: it only works in games with random enemies."] = { "Desactivado: solo vale en partidas con enemigos aleatorios.", "Désactivé : ne vaut que dans les parties avec ennemis aléatoires.", "Aus: gilt nur in Spielen mit zufälligen Gegnern.", "Disattivato: vale solo nelle partite con nemici casuali.", "Выключено: действует только в играх со случайными врагами." },
}
local idi_feito = false
re.on_frame(function()
    if idi_feito or type(coop_idiomas_txt) ~= "table" then return end
    idi_feito = true
    for k, v in pairs(IDI) do if not coop_idiomas_txt[k] then coop_idiomas_txt[k] = v end end
end)
