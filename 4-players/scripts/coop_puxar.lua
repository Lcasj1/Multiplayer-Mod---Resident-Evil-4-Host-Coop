-- RE4 Coop 4P: puxar os outros jogadores para perto de voce, ou ir ate um deles.
-- v79: registros (logs) gravados no maximo a cada 2 s, todos juntos, em vez de a cada linha nova (cada gravacao
-- de arquivo custa ~1 ms no quadro; no meio do tiroteio eram varias por segundo)
local jogador_eu = coop_eu or function() local cm = sdk.get_managed_singleton("chainsaw.CharacterManager"); return cm and cm:call("getPlayerContextRef") or nil end -- v120: coop_0_pecas.lua
local corpo_eu = coop_eu_corpo or function() local c = jogador_eu(); return c and c:call("get_BodyGameObject") or nil end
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
-- F5 (ou F10 > Jogadores > Puxar todos) puxa todos os que estao longe; o F10 tambem puxa um de cada vez. O pedido vai no pacote:
--   pu = { n, { jogador, x, y, z }, ... }: um ponto diferente para cada um, no caminho por onde voce acabou de andar.
-- No PC de quem foi puxado, este mesmo script le o pedido e leva o Leon DELE para o ponto. A resposta volta em
--   pe = { { n, estado }, ... }: "r" recebeu (esperando a cena ou a porta acabar), "i" indo, "c" carregando a area, "ok",
--   "x" nao deu, "j" outro jogador ja estava puxando.
-- Dois puxando ao mesmo tempo: vale o de menor numero (o host primeiro), e o pedido do outro e largado.
-- "Ir ate" (so no F10) faz o contrario, so no seu PC: leva o seu Leon ate o jogador.
local TECLA = 0x74 -- F5
local antes_tecla = false
local frame = 0
local caminho = {}          -- ultimos pontos por onde voce andou
local pedido = nil          -- { n, alvos = { [jogador] = {x,y,z} }, est = { [jogador] = estado }, ate, em }
local vistos = {}           -- jogador -> numero do ultimo pedido dele que ja tratei
local respostas = {}        -- o que respondo aos pedidos: { n, estado, em }
local aviso, aviso_ate, aviso_cor = nil, 0, 0xFF66DD66
local teleporte = nil       -- { x, y, z, origem, desde, quadros, firme, volta }
local puxao = nil           -- pedido de alguem esperando a hora certa: { n, k, x, y, z, ate }
local ultimo = nil          -- { k, em }: quem me puxou por ultimo
local indo_por = nil        -- { n, k } do puxao que esta me levando agora
local log_linhas = {}

local function L(m)
    log_linhas[#log_linhas + 1] = os.date("%H:%M:%S") .. " " .. m
    if #log_linhas > 30 then table.remove(log_linhas, 1) end
    coop_log_gravar("coop/puxar_log.json", log_linhas)
end

local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end local function avisar(t, seg, cor)
    aviso, aviso_ate, aviso_cor = t, os.clock() + (seg or 3), cor or 0xFF66DD66
end

local function meu_corpo()
    local corpo = corpo_eu()
    return corpo, corpo and corpo:call("get_Transform")
end

local function dist2(a, b) return (a.x - b.x) ^ 2 + (a.z - b.z) ^ 2 end

local function responder(n, estado)
    for _, x in ipairs(respostas) do if x.n == n then x.e, x.em = estado, os.clock(); return end end
    respostas[#respostas + 1] = { n = n, e = estado, em = os.clock() }
    if #respostas > 6 then table.remove(respostas, 1) end
end

-- quantos lugares diferentes: no caminho por onde voce andou, de 1,2 m a 6 m atras, um longe do outro pelo menos 0,8 m; se nao
-- der, em volta de voce onde tem chao na mesma altura; em ultimo caso, o seu proprio lugar
local function lugares_para(p, quantos)
    local l = {}
    local function serve(c, d2max)
        local d = dist2(c, p)
        if d < 1.0 or d > d2max or math.abs(c.y - p.y) > 1.5 then return false end
        for _, o in ipairs(l) do if dist2(c, o) < 0.64 then return false end end
        return true
    end
    for i = #caminho, 1, -1 do
        if #l >= quantos then break end
        local c = caminho[i]
        if dist2(c, p) >= 1.44 and serve(c, 36) then l[#l + 1] = c end
    end
    for a = 0, 7 do
        if #l >= quantos or not coop_chao then break end
        local x, z = p.x + math.cos(a * math.pi / 4) * 1.3, p.z + math.sin(a * math.pi / 4) * 1.3
        local y = coop_chao(x, p.y, z, 1)
        if y and math.abs(y - p.y) < 0.4 then
            local c = { x = x, y = y + 0.02, z = z }
            if serve(c, 4) then l[#l + 1] = c end
        end
    end
    while #l < quantos do l[#l + 1] = { x = p.x, y = p.y, z = p.z } end
    return l
end

-- quem = numero do jogador, ou nada para puxar todos os que nao estao perto
function coop_puxar(quem)
    local nao = coop_dellago_sem_puxar and coop_dellago_sem_puxar(quem) -- v117: barco e luta do lago
    if nao then avisar(nao, 4, 0xFF66CCEE); return end
    local _, tr = meu_corpo()
    if not tr then avisar(TR("Puxar: seu Leon não está carregado", "Pull: your Leon isn't loaded"), 3, 0xFF5A5AE6); return end
    local p = tr:call("get_Position")
    p = { x = p.x, y = p.y, z = p.z }
    local vao, perto = {}, 0
    for _, J in ipairs(coop_outros(3)) do
        if not quem or J.k == quem then
            local r = J.r
            local longe = not r.x or dist2(r, p) > 5 * 5 or math.abs(r.y - p.y) > 2
            if not quem and longe and coop_dellago_sem_puxar and coop_dellago_sem_puxar(J.k) then -- v117: esse fica (barco, luta do lago)
            elseif quem or longe then vao[#vao + 1] = J.k else perto = perto + 1 end
        end
    end
    if #vao == 0 then
        avisar(perto > 0 and TR("Todos já estão perto de você", "Everyone is already near you") or TR("Ninguém conectado para puxar", "No one connected to pull"), 3, 0xFF66CCEE)
        return
    end
    local l = lugares_para(p, #vao)
    pedido = { n = (os.time() % 100000) * 100 + math.random(0, 99), alvos = {}, est = {}, em = os.clock(), ate = os.clock() + 2.5 }
    for i, k in ipairs(vao) do pedido.alvos[k] = l[i] end
    avisar(#vao == 1 and TR("Puxando ", "Pulling ") .. coop_nome_de(vao[1]) .. "..." or TR("Puxando todos...", "Pulling everyone..."), 3)
    L("pedi puxar n=" .. pedido.n .. " P" .. table.concat(vao, " P"))
end

-- v81: tem chao aqui? Lanca um raio para baixo com o mesmo filtro que o corpo do Leon usa para pisar.
-- Volta a altura do chao, nil se nao tem nada, ou false se nao deu para medir. Area que o jogo ainda nao carregou
-- nao tem chao: era por isso que, depois de uma porta dupla que troca de area, quem era puxado caia no limbo.
local raio_m, raio_q, raio_r = nil, nil, nil
function coop_chao(x, y, z, baixo)
    local ok, r = pcall(function()
        if not raio_m then
            raio_q = sdk.create_instance("via.physics.CastRayQuery", true):add_ref()
            raio_r = sdk.create_instance("via.physics.CastRayResult", true):add_ref()
            raio_m = sdk.find_type_definition("via.physics.System"):get_method("castRay(via.physics.CastRayQuery, via.physics.CastRayResult)")
        end
        local corpo = meu_corpo()
        local cc = corpo:call("getComponent(System.Type)", sdk.typeof("via.physics.CharacterController"))
        raio_q:call("clearOptions"); raio_q:call("enableAllHits"); raio_q:call("enableNearSort")
        raio_q:call("setRay(via.vec3, via.vec3)", Vector3f.new(x, y + 1.0, z), Vector3f.new(x, y - (baixo or 3), z))
        raio_q:call("set_FilterInfo", cc:call("get_FilterInfo"))
        raio_r:call("clear")
        raio_m:call(nil, raio_q, raio_r)
        if raio_r:call("get_NumContactPoints") == 0 then return "nada" end
        return raio_r:call("getContactPoint", 0):get_field("Position").y
    end)
    if not ok then return false end
    if r == "nada" then return nil end
    return r
end
-- as areas em volta do Leon terminaram de carregar?
local function areas_prontas()
    local ok, v = pcall(function() return sdk.get_managed_singleton("chainsaw.SceneLoadZoneManager"):call("isLoaded") end)
    return not ok or v ~= false
end
coop_areas_prontas = areas_prontas

-- v81: o Leon vai para o ponto e fica SEGURO la (sem cair) ate o jogo carregar a area e existir chao. O jogo escolhe
-- as areas pela posicao do jogador, entao so de ficar no lugar a area comeca a carregar. Se em 25 s nao tiver chao,
-- volta para onde estava.
local ESPERA_MAX = 25
function coop_teleportando() return teleporte ~= nil end
-- limite: segundos de espera (padrao 25). sem_volta: se nao der, nao volta para onde estava (quem chamou resolve no ao_fim)
function coop_teleportar(x, y, z, motivo, ao_fim, limite, sem_volta)
    local _, tr = meu_corpo()
    local p = tr and tr:call("get_Position")
    if not p then return false end
    local antes = coop_cena_antes and coop_cena_antes(x, y, z) -- v121: dentro da cabana do Luis sem ter visto a cena: vai para onde ela comeca
    if antes then L(motivo .. ": a cena de la ainda nao passou aqui, indo para o comeco dela"); x, y, z = antes.x, antes.y, antes.z end
    teleporte = { x = x, y = y, z = z, quadros = 0, firme = 0, desde = os.clock(), motivo = motivo, ao_fim = ao_fim,
        limite = limite or ESPERA_MAX, sem_volta = sem_volta,
        origem = { x = p.x, y = p.y, z = p.z } }
    L(string.format("%s: de %.2f %.2f %.2f para %.2f %.2f %.2f", motivo, p.x, p.y, p.z, x, y, z))
    return true
end
-- cutscene, escada, barco, porta...: nao mexe no Leon agora
local function ocupado()
    local ok, r = pcall(function()
        local ctx = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef")
        if coop_leon_pronto and not coop_leon_pronto(ctx) then return true end
        for _, m in ipairs({ "get_IsEventLocked", "get_IsLadder", "get_IsBoat", "get_IsMoveGimmickRide", "get_IsInsideElevator", "get_IsDoorPass", "get_IsJacked", "get_IsHookShot" }) do
            if ctx:call(m) == true then return true end
        end
        return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true
    end)
    return ok and r
end
coop_leon_ocupado = ocupado

function coop_ir_ate(k)
    local nao = coop_dellago_sem_puxar and coop_dellago_sem_puxar(k) -- v117: barco e luta do lago
    if nao then avisar(nao, 4, 0xFF66CCEE); return end
    local r = coop_jogador and coop_jogador(k) and coop_jogador(k).r
    if not (r and r.x) then avisar(TR("Sem dados desse jogador", "No data from that player"), 3, 0xFF5A5AE6); return end
    if ocupado() then avisar(TR("Espere a cena, porta ou escada terminar", "Wait for the scene, door or ladder to finish"), 3, 0xFF66CCEE); return end
    if indo_por then responder(indo_por.n, "x"); indo_por = nil end
    coop_teleportar(r.x, r.y, r.z, "fui ate o P" .. k)
    avisar(TR("Indo até ", "Going to ") .. coop_nome_de(k), 3)
end

coop_extras = coop_extras or {}
coop_extras.pu = function()
    if not (pedido and os.clock() < pedido.ate) then return nil end
    local function r3(v) return math.floor(v * 1000 + 0.5) / 1000 end
    local l = { pedido.n }
    for k = 1, 4 do local a = pedido.alvos[k]; if a then l[#l + 1] = { k, r3(a.x), r3(a.y), r3(a.z) } end end
    return l
end
coop_extras.pe = function()
    local l, agora = {}, os.clock()
    for _, x in ipairs(respostas) do if agora - x.em < 30 then l[#l + 1] = { x.n, x.e } end end
    return #l > 0 and l or nil
end

local function por_no_lugar(corpo, tr, x, y, z)
    pcall(function() tr:call("set_Position", Vector3f.new(x, y, z)) end)
    pcall(function()
        local cc = corpo:call("getComponent(System.Type)", sdk.typeof("via.physics.CharacterController"))
        if cc then cc:call("warp") end
    end)
end
local function aplicar_teleporte(conferir)
    local t = teleporte
    if not t then return end
    local corpo, tr = meu_corpo()
    if not tr then teleporte = nil; return end
    por_no_lugar(corpo, tr, t.x, t.y, t.z)
    if not conferir then return end -- so segura (segunda vez no mesmo quadro)
    t.quadros = t.quadros + 1
    local passou = os.clock() - t.desde
    if t.quadros % 3 == 0 then
        local chao = coop_chao(t.x, t.y, t.z, 4)
        if chao == false then t.firme = t.quadros >= 15 and 9 or 0 -- nao deu para medir: como antes, 15 quadros e solta
        elseif chao and (areas_prontas() or passou > 8) then
            t.firme = t.firme + 1
            if chao > t.y and chao - t.y < 1 then t.y = chao + 0.02 end
        else t.firme = 0 end
    end
    if t.firme >= 4 and t.quadros >= 12 then
        L(string.format("chegou em %.2f %.2f %.2f depois de %.1f s", t.x, t.y, t.z, passou))
        teleporte = nil
        if t.volta then avisar(TR("Essa área não carregou no seu jogo. Voltei você para onde estava.", "That area didn't load in your game. You're back where you were."), 6, 0xFF66CCEE)
        elseif passou > 1.5 then avisar(TR("Área carregada", "Area loaded"), 2) end
        if indo_por then responder(indo_por.n, t.volta and "x" or "ok"); indo_por = nil end
        if t.ao_fim then pcall(t.ao_fim, not t.volta) end
        return
    end
    if passou > 1.2 then
        avisar(TR("Carregando a área... ", "Loading the area... ") .. math.floor(passou) .. " s", 0.5, 0xFF66CCEE)
        if indo_por and not t.volta then responder(indo_por.n, "c") end
    end
    if passou > t.limite then
        if t.volta or t.sem_volta then
            -- nem esse lugar tem chao: solta (o coop_limbo.lua cuida se cair)
            L("esse lugar nao tem chao, soltei")
            teleporte = nil
            if indo_por then responder(indo_por.n, "x"); indo_por = nil end
            if t.ao_fim then pcall(t.ao_fim, false) end
        else
            L("sem chao depois de " .. t.limite .. " s, voltando")
            t.volta, t.x, t.y, t.z, t.desde, t.quadros, t.firme = true, t.origem.x, t.origem.y, t.origem.z, os.clock(), 0, 0
            if indo_por then responder(indo_por.n, "x") end
        end
    end
end
re.on_pre_application_entry("LateUpdateBehavior", function() pcall(aplicar_teleporte, false) end)

re.on_frame(function()
    frame = frame + 1
    pcall(aplicar_teleporte, true)
    pcall(function()
        local agora = reframework:is_key_down(TECLA)
        if agora and not antes_tecla and not coop_menu_aberto then coop_puxar() end
        antes_tecla = agora

        local _, tr = meu_corpo()
        local p = tr and tr:call("get_Position")
        -- guarda o caminho a cada 10 quadros, um ponto a cada 0,4 m
        if p and frame % 10 == 0 then
            local u = caminho[#caminho]
            if not u or dist2(u, p) > 0.16 or math.abs(u.y - p.y) > 0.5 then
                caminho[#caminho + 1] = { x = p.x, y = p.y, z = p.z }
                if #caminho > 40 then table.remove(caminho, 1) end
            end
        end

        if frame % 2 == 0 then
            -- alguem pediu para puxar voce
            for _, J in ipairs(coop_outros(3)) do
                local pu, k = J.r.pu, J.k
                if type(pu) == "table" and type(pu[1]) == "number" and pu[1] ~= vistos[k] then
                    vistos[k] = pu[1]
                    local a = nil
                    for i = 2, #pu do if type(pu[i]) == "table" and pu[i][1] == coop_eu_slot then a = pu[i] end end
                    if a and type(a[2]) == "number" and type(a[3]) == "number" and type(a[4]) == "number" then
                        local x, y, z = a[2], a[3], a[4]
                        -- dois puxando ao mesmo tempo: vale o de menor numero
                        local outro = puxao and puxao.k or indo_por and indo_por.k or (pedido and os.clock() < pedido.ate and coop_eu_slot)
                            or ultimo and os.clock() - ultimo.em < 3 and ultimo.k or nil
                        if not p or dist2({ x = x, z = z }, p) >= 2000 * 2000 then
                            responder(pu[1], "x"); L("pedido de puxar ignorado (longe demais ou sem posicao)")
                        elseif outro and outro < k then
                            responder(pu[1], "j"); L("P" .. k .. " quis me puxar, mas o P" .. outro .. " ja estava puxando")
                        else
                            if puxao then responder(puxao.n, "j") end
                            if pedido and os.clock() < pedido.ate then pedido = nil end -- eu tambem estava puxando: larga o meu
                            puxao = { n = pu[1], k = k, x = x, y = y, z = z, ate = os.clock() + 15 }
                            responder(pu[1], "r")
                        end
                    end
                end
            end
            -- v81: no meio de cutscene, porta, escada ou barco espera terminar (ate 15 s)
            if puxao and p then
                if not ocupado() and not (teleporte and not indo_por) then
                    local q = puxao; puxao = nil
                    if indo_por then responder(indo_por.n, "j") end
                    coop_teleportar(q.x, q.y, q.z, "P" .. q.k .. " me puxou n=" .. tostring(q.n))
                    indo_por = { n = q.n, k = q.k }
                    ultimo = { k = q.k, em = os.clock() }
                    responder(q.n, "i")
                    caminho = {}
                    avisar(coop_nome_de(q.k) .. TR(" puxou você para perto", " pulled you over"), 3)
                elseif os.clock() > puxao.ate then
                    responder(puxao.n, "x")
                    L("puxao n=" .. tostring(puxao.n) .. " desistiu: ocupado por 15 s")
                    puxao = nil
                end
            end
            -- como esta indo cada um dos que eu puxei
            if pedido then
                local todos, falta = {}, false
                local passou = os.clock() - pedido.em
                for k = 1, 4 do
                    if pedido.alvos[k] then
                        local J = coop_jogador(k)
                        for _, x in ipairs(J and J.r and type(J.r.pe) == "table" and J.r.pe or {}) do
                            if type(x) == "table" and x[1] == pedido.n then pedido.est[k] = x[2] end
                        end
                        local e = pedido.est[k]
                        if not e and passou > 4 then e = "?" end
                        if e == nil or e == "r" or e == "i" or e == "c" then falta = true end
                        local t = e == "ok" and TR("chegou", "is here") or e == "c" and TR("carregando a área", "loading the area") or e == "x" and TR("não deu para trazer", "couldn't come")
                            or e == "j" and TR("outro já estava puxando", "someone else was already pulling") or e == "?" and TR("não respondeu", "didn't respond") or TR("vindo", "on the way")
                        todos[#todos + 1] = coop_nome_de(k) .. ": " .. t
                    end
                end
                if passou > 0.6 then
                    local linha = table.concat(todos, "   ")
                    if linha ~= pedido.linha then L("n=" .. pedido.n .. " " .. linha); pedido.linha = linha end
                    if not pedido.acabou then avisar(linha, falta and 1 or 5, falta and 0xFF66CCEE or 0xFF66DD66) end
                    if not falta then pedido.acabou = true end
                    if passou > 45 then pedido = nil end
                end
            end
        end
    end)
    if aviso and os.clock() < aviso_ate then draw.text(aviso, 20, 370, aviso_cor) end
end)
coop_ao_trocar_jogador = coop_ao_trocar_jogador or {}
coop_ao_trocar_jogador[#coop_ao_trocar_jogador + 1] = function(k) vistos[k] = nil end
