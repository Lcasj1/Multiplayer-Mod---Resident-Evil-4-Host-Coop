-- RE4 Coop v53: granadas do parceiro. Quando voce joga uma granada, o ponto e a direcao do arremesso vao no pacote.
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
-- No outro PC o jogo joga uma granada de verdade do mesmo tipo, do mesmo ponto e na mesma direcao,
-- entao ela voa, quica e explode no mesmo lugar, com o mesmo som e o mesmo efeito.
-- A animacao de jogar ja vem pela pose do parceiro.
-- Precisa ter pelo menos uma granada no inventario para o jogo conseguir montar a granada do parceiro.
local SIG_FOGO = "requestFire(via.vec3, via.Quaternion)"
local SIG_PREPARA = "requestSetupAdvance(chainsaw.ShellGeneratorBase.GenerateInfoBase, chainsaw.IShellGeneratorOwner)"
local ligado = true
local seq, saida = os.time() * 10, {}   -- { n, w, p, q, t }; comeca pela hora, para um script recarregado nunca repetir numero
local replicando = false
local ultimo_n, vistos = {}, {} -- por jogador
local fila_jogar, prox_jogar = {}, 0 -- granadas dos outros a jogar aqui, uma a cada 0,15 s
local feitas, falhas = 0, 0
local eco_ligado, eco_n = false, 0
local txt = "granadas: aguardando"
local log = {}
local function L(t) log[#log + 1] = os.date("%H:%M:%S ") .. t; if #log > 60 then table.remove(log, 1) end; coop_log_gravar("coop/granadas_log.json", log) end

function coop_granadas_ligado(v) if v ~= nil then ligado = v end; return ligado end

local function meu_corpo()
    local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
    local ctx = cm and cm:call("getPlayerContextRef")
    return ctx and ctx:call("get_BodyGameObject")
end
local function cena() return sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()") end

-- v92: a granada copiada explode de verdade aqui e tambem no jogo de quem jogou, e os dois danos eram somados: o inimigo
-- perdia o dobro. Agora so conta o dano do jogo de quem jogou. Para saber de quem e a explosao, cada granada no ar e
-- acompanhada do arremesso ate sumir; a explosao (BombShell) nasce onde ela sumiu. O coop_inimigos pergunta aqui.
local function sh_acabou(sh) return sh:call("get_IsFinished") == true end
local no_ar = {}            -- { dele, p = saida, em, sh = granada do jogo, a = endereco, pos = ultimo ponto visto, fim }
local function vivo(o) local ok, v = pcall(function() return o:read_qword(0x10) ~= 0 end); return ok and v end
local function d2(a, b) return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2 end
local function anotar_arremesso(dele, p, n) no_ar[#no_ar + 1] = { dele = dele, n = n, p = { x = p.x, y = p.y, z = p.z }, em = os.clock() } end

-- v112: o voo ja era igual (o arco vai junto), mas depois do primeiro quique a fisica de cada PC levava a granada para um lado, e se num
-- dos jogos ela batia num inimigo, ia parar em outro lugar. Agora quem jogou manda por onde a dele esta rolando e onde ela explodiu, e a
-- copia vai atras: um empurrao pequeno por pacote, ou direto para la se estiver longe.
-- As duas contam o tempo desde que sairam da mao, entao o ponto que chega e o da mesma idade da copia: nao precisa descontar o atraso.
local ajustes, maior_erro = 0, 0
local function solta(sh) -- corpo da granada quando ela ja quicou e quem manda nela e a fisica; nil no voo
    local rb = sh:get_field("_RigidBody")
    if not rb then return nil end
    local din = sh:get_field("STATE_DYNAMIC") -- o jogo guarda o nome do estado em numero
    return (rb:call("get_StateNameHash") == din or rb:call("get_State") == din) and rb or nil
end
local function a3(x) return math.floor(x * 1000 + 0.5) / 1000 end
local function lista_rolando()
    local l, agora = {}, os.clock()
    for _, g in ipairs(no_ar) do
        if g.dele == false and g.n and g.pos and (g.v or g.fim) and not (g.fim and agora - g.fim > 1) then
            local v = not g.fim and g.v or { 0, 0, 0 }
            l[#l + 1] = { g.n, a3(g.pos.x), a3(g.pos.y), a3(g.pos.z), a3(v[1]), a3(v[2]), a3(v[3]), g.fim and 1 or 0 }
        end
    end
    return #l > 0 and l or nil
end
local function corrigir(k, l)
    if type(l) ~= "table" then return end
    for _, d in ipairs(l) do
        for _, g in ipairs(no_ar) do
            if g.dele == k and g.n == d[1] and g.sh and not g.fim and not g.chegou and vivo(g.sh) then
                local rb = solta(g.sh)
                if rb then
                    local tr = g.sh:call("get_GameObject"):call("get_Transform")
                    local p, r = tr:call("get_Position"), rb:call("getPosition", 0)
                    local dx, dy, dz = d[2] - p.x, d[3] - p.y, d[4] - p.z
                    local erro = math.sqrt(dx * dx + dy * dy + dz * dz)
                    local f = (d[8] == 1 or erro > 1.5) and 1 or erro > 0.05 and 0.4 or 0
                    if f > 0 then
                        r.x, r.y, r.z = r.x + dx * f, r.y + dy * f, r.z + dz * f
                        rb:call("setPosition", 0, r)
                    end
                    rb:call("setLinearVelocity", 0, Vector3f.new(d[5], d[6], d[7]))
                    ajustes = ajustes + 1
                    if erro > maior_erro then maior_erro = erro end
                    if not g.erro1 then g.erro1 = true; L(string.format("granada %s: a copia estava a %.2f m da original depois do quique", tostring(d[1]), erro)) end
                    if d[8] == 1 then g.chegou = true end
                end
            end
        end
    end
end
local procurei_em = -1
local function acompanhar()
    if #no_ar == 0 then return end
    local agora, resta, usadas, procurar = os.clock(), {}, {}, false
    for _, g in ipairs(no_ar) do
        if agora - (g.fim or g.em) < (g.fim and 3 or 12) then resta[#resta + 1] = g end
        -- ela costuma aparecer no quadro seguinte; se demorar, procura 20 vezes por segundo, e nao em todo quadro
        if g.a then usadas[g.a] = true elseif agora - g.em < 0.1 or (agora - g.em < 2 and agora - procurei_em >= 0.05) then procurar = true end
    end
    no_ar = resta
    if procurar then
        procurei_em = agora
        local l = cena():call("findComponents(System.Type)", sdk.typeof("chainsaw.GrenadeShell"))
        for _, sh in ipairs(l and l:get_elements() or {}) do
            local a = sh:get_address()
            -- _State 5 = granada na mao, ainda nao jogada
            if not usadas[a] and sh:call("get_IsFinished") == false and sh:get_field("_State") ~= 5 then
                local gp, melhor = sh:call("get_GeneratePos"), nil
                for _, g in ipairs(no_ar) do
                    if not g.a and d2(gp, g.p) < 1 and (not melhor or d2(gp, g.p) < d2(gp, melhor.p)) then melhor = g end
                end
                if melhor then melhor.sh, melhor.a, melhor.pos, usadas[a] = sh:add_ref(), a, { x = gp.x, y = gp.y, z = gp.z }, true end
            end
        end
    end
    for _, g in ipairs(no_ar) do
        if g.sh and not g.fim then
            if not vivo(g.sh) or sh_acabou(g.sh) then g.fim, g.sh = agora, nil
            else local p = g.sh:call("get_GameObject"):call("get_Transform"):call("get_Position"); g.pos = { x = p.x, y = p.y, z = p.z }
                if g.dele == false then
                    g.v = nil
                    pcall(function() local rb = solta(g.sh); if rb then local v = rb:call("getLinearVelocity", 0); g.v = { v.x, v.y, v.z } end end)
                end
            end
        end
    end
end
coop_explosoes_dele = coop_explosoes_dele or {} -- bombas de laser que o coop_armadilhas explodiu por causa do parceiro: endereco -> { t = hora, k = jogador }
local bomba_de = {}         -- explosao ja reconhecida: endereco -> { dele, em, x, z }
-- numero do jogador = esta explosao e a copia de uma dele; false = e sua; nil = nao e granada nem bomba, ou nao deu para saber
function coop_explosao_dele(info)
    local go = info:call("get_AttackGameObject")
    if not go then return nil end
    local agora, a = os.clock(), go:get_address()
    local arm = coop_explosoes_dele[a]
    if arm and agora - arm.t < 3 then return arm.k end
    if #no_ar == 0 then return nil end
    local b = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.BombShell"))
    if not b then return nil end
    local p = b:call("get_GeneratePos")
    local c = bomba_de[a]
    if c and agora - c.em < 1 and math.abs(c.x - p.x) + math.abs(c.z - p.z) < 0.1 then return c.dele end
    -- medido no jogo: cada granada vira 5 explosoes juntas, espalhadas em ate 0,4 s, a uns 0,6 m de onde ela parou. Entao a
    -- mesma granada vale por 1 s; entre duas parecidas, ganha a mais perto e a que acabou de sumir
    local melhor, nota = nil, 99
    for _, g in ipairs(no_ar) do
        local d = g.pos and math.sqrt(d2(p, g.pos)) or 99
        if d < 1.8 and not (g.usada and agora - g.usada > 1) then
            local n = d + (g.fim and agora - g.fim or g.sh and not sh_acabou(g.sh) and 1 or 0)
            if n < nota then melhor, nota = g, n end
        end
    end
    if not melhor then return nil end
    local primeira = not melhor.usada
    melhor.usada = melhor.usada or agora
    bomba_de[a] = { dele = melhor.dele, em = agora, x = p.x, z = p.z }
    if primeira then L("explosao " .. (melhor.dele and "da granada do P" .. melhor.dele .. " (o dano vem do jogo dele)" or "da sua granada")) end
    return melhor.dele
end
function coop_granadas_log(t) L(t) end

-- suas armas que jogam granada: { gun, gerador, w }
local function minhas_granadas()
    local r = {}
    local corpo = meu_corpo()
    if not corpo then return r end
    local eu = corpo:get_address()
    local guns = cena():call("findComponents(System.Type)", sdk.typeof("chainsaw.Gun"))
    for _, g in ipairs(guns and guns:get_elements() or {}) do
        pcall(function()
            local dono = g:get_field("<OwnerGameObject>k__BackingField")
            local ger = g:get_field("<ShellGenerator>k__BackingField")
            if dono and dono:get_address() == eu and ger and ger:get_type_definition():get_full_name() == "chainsaw.ThrowingGrenadeGenerator" then
                r[#r + 1] = { gun = g, ger = ger, w = g:get_field("<WeaponID>k__BackingField") }
            end
        end)
    end
    return r
end

-- 1) voce jogou: anota tipo, ponto e direcao
local ok_gancho, erro_gancho = pcall(function()
    local m = sdk.find_type_definition("chainsaw.ThrowingGrenadeGenerator"):get_method(SIG_FOGO)
    sdk.hook(m, function(args)
        if replicando or not ligado then return end
        pcall(function()
            local this = sdk.to_managed_object(args[2])
            if not this then return end
            local w = nil
            for _, g in ipairs(minhas_granadas()) do
                if g.ger:get_address() == this:get_address() then w = g.w end
            end
            if not w then return end -- granada de outro (Ashley, inimigo)
            local p = sdk.to_valuetype(args[3], "via.vec3")
            local q = sdk.to_valuetype(args[4], "via.Quaternion")
            -- v74: o arco da granada vem da mira de quem joga (PredictionResult). Antes o outro PC usava a mira dele,
            -- entao a granada caia em outro lugar. Agora o arco vai junto e o outro PC usa o mesmo.
            local pd = nil
            pcall(function()
                local pr = this:get_field("PredictionResult")
                if pr then
                    local hp = pr:get_field("HitPos")
                    pd = { pr:get_field("IsValid") and 1 or 0, pr:get_field("VelocityY"), pr:get_field("Gravity"), pr:get_field("HitTime"),
                        pr:get_field("DistanceXZ"), hp.x, hp.y, hp.z, this:get_field("_IsLowThrow") and 1 or 0 }
                end
            end)
            seq = seq + 1
            anotar_arremesso(false, p, seq)
            saida[#saida + 1] = { n = seq, w = w, p = { p.x, p.y, p.z }, q = { q.x, q.y, q.z, q.w }, t = os.clock(), pd = pd }
            L(string.format("voce jogou %d em %.2f %.2f %.2f", w, p.x, p.y, p.z))
        end)
    end, function(r) return r end)
end)

L("script carregado, gancho do arremesso: " .. (ok_gancho and "ok" or ("erro " .. tostring(erro_gancho))))

-- vai no pacote por 2 segundos (o outro lado ignora repetidas)
function coop_lista_granadas()
    local agora, l, nova = os.clock(), {}, {}
    for _, e in ipairs(saida) do
        if agora - e.t < 2.0 then nova[#nova + 1] = e; l[#l + 1] = { e.n, e.w, e.p, e.q, e.pd } end
    end
    saida = nova
    return l
end

-- v74: coloca no seu gerador de granada o arco que o parceiro mirou, e segura esse arco por meio segundo
-- (o jogo recalcula o arco pela SUA mira a cada quadro; nesse tempo o recalculo fica parado so nesse gerador)
local forcar = nil   -- { a = endereco do gerador, pd = arco, ate = os.clock() }
local function aplicar_arco(ger, pd)
    local pr = ger:get_field("PredictionResult")
    if not pr then return end
    pr:set_field("IsValid", pd[1] == 1)
    pr:set_field("VelocityY", pd[2])
    pr:set_field("Gravity", pd[3])
    pr:set_field("HitTime", pd[4])
    pr:set_field("DistanceXZ", pd[5])
    pr:set_field("HitPos", Vector3f.new(pd[6], pd[7], pd[8]))
    pcall(function() pr:set_field("ShowLine", false) end)
    pcall(function() ger:set_field("PredictionResult", pr) end) -- se for valor (struct), grava de volta
    pcall(function() ger:set_field("_IsLowThrow", pd[9] == 1) end)
end
local function hook_arco(nome, pular)
    pcall(function()
        local m = sdk.find_type_definition("chainsaw.ThrowingGrenadeGenerator"):get_method(nome)
        sdk.hook(m, function(args)
            local f = forcar
            if not f then return end
            if os.clock() > f.ate then forcar = nil; return end
            if sdk.to_int64(args[2]) ~= f.a then return end
            pcall(function() aplicar_arco(sdk.to_managed_object(args[2]), f.pd) end)
            if pular then return sdk.PreHookResult.SKIP_ORIGINAL end
        end, function(r) return r end)
    end)
end
hook_arco("updateTargetPrediction()", true)
hook_arco("lateUpdate()", false)
hook_arco("update()", false)

-- 2) o parceiro jogou: o seu jogo joga a mesma granada
local function jogar(ev, k)
    local w, p, q = ev[2], ev[3], ev[4]
    local lista = minhas_granadas()
    local g = nil
    for _, x in ipairs(lista) do if x.w == w then g = x end end
    if not g then
        for _, x in ipairs(lista) do if x.w == 5400 then g = x end end
        g = g or lista[1]
        if g then L("voce nao tem a granada " .. tostring(w) .. ", usando a " .. tostring(g.w)) end
    end
    if not g then falhas = falhas + 1; L("P" .. k .. " jogou " .. tostring(w) .. ", mas voce nao tem granada no inventario"); return end
    local corpo = meu_corpo()
    local rot = corpo:call("get_Transform"):call("get_Rotation")
    rot.x, rot.y, rot.z, rot.w = q[1], q[2], q[3], q[4]
    replicando = true
    local pd = ev[5]
    local tem_arco = type(pd) == "table" and #pd >= 9
    local ok, e = pcall(function()
        if tem_arco then
            pcall(aplicar_arco, g.ger, pd)
            forcar = { a = g.ger:get_address(), pd = pd, ate = os.clock() + 0.5 }
        end
        local info = g.ger:call("getGenerateInfo()")
        g.ger:call(SIG_PREPARA, info, g.gun)
        g.ger:call(SIG_FOGO, Vector3f.new(p[1], p[2], p[3]), rot)
    end)
    replicando = false
    if ok then anotar_arremesso(k, { x = p[1], y = p[2], z = p[3] }, ev[1]) end
    if ok then feitas = feitas + 1 else falhas = falhas + 1 end
    L(string.format("P" .. k .. " jogou %s em %.2f %.2f %.2f%s: %s", tostring(w), p[1], p[2], p[3],
        tem_arco and string.format(" (arco ate %.1f %.1f %.1f)", pd[6], pd[7], pd[8]) or " (sem arco: parceiro com versao antiga)", ok and "ok" or ("erro " .. tostring(e))))
end

re.on_frame(function()
    pcall(acompanhar)
    local ok, e = pcall(function()
        if not meu_corpo() then return end
        -- teste sozinho (F4 do coop_som): cada granada sua e jogada de novo, do mesmo ponto, 1,5 s depois
        if coop_eco or coop_parceiro_teste ~= nil then
            if not eco_ligado then eco_ligado, eco_n = true, seq end
            for _, ev in ipairs(saida) do
                if ev.n > eco_n and os.clock() - ev.t >= 1.5 then eco_n = ev.n; jogar({ ev.n, ev.w, ev.p, ev.q, ev.pd }, coop_slot_teste()) end
            end
            txt = string.format("granadas TESTE: %d jogadas de novo, %d falharam", feitas, falhas)
            return
        end
        eco_ligado = false
        if coop_novos then
            coop_novos(vistos, function(k, r)
                if ligado and r.gv then pcall(corrigir, k, r.gv) end
                coop_eventos(ultimo_n, k, r.gr, function(ev)
                    if ligado and type(ev[3]) == "table" and type(ev[4]) == "table" and #fila_jogar < 12 then fila_jogar[#fila_jogar + 1] = { ev, k, os.clock() } end
                end)
            end)
        end
        -- todas saem do mesmo gerador do jogo (o seu), que guarda o arco da ultima: com duas ao mesmo tempo, uma espera a outra
        if #fila_jogar > 0 and os.clock() >= prox_jogar then
            local x = table.remove(fila_jogar, 1)
            prox_jogar = os.clock() + 0.15
            if os.clock() - x[3] < 3 then jogar(x[1], x[2]) end
        end
        txt = string.format("granadas dos outros: %d jogadas aqui, %d falharam", feitas, falhas)
    end)
    if not ok then txt = "granadas erro: " .. tostring(e) end
end)

re.on_frame(function()
    if not coop_hud_limpo then draw.text(txt, 20, 204, 0xFFFFC070) end
end)

coop_extras = coop_extras or {}
coop_extras.gr = coop_lista_granadas
coop_extras.gv = function() return ligado and lista_rolando() or nil end

-- v80: save carregado (o posicao.lua chama uns 2 s depois): esquece o que era da partida anterior,
-- como o Reset scripts fazia. Opcoes e escolhas do menu ficam.
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    forcar, no_ar, bomba_de, coop_explosoes_dele, fila_jogar = nil, {}, {}, {}, {}
end
coop_ao_trocar_jogador = coop_ao_trocar_jogador or {}
coop_ao_trocar_jogador[#coop_ao_trocar_jogador + 1] = function(k) ultimo_n[k] = nil end
