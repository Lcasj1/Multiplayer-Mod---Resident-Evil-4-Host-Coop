-- v58: puxar o parceiro travado para perto de voce.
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
-- F5 (ou F10 > Parceiro > Puxar): manda um pedido no pacote (campo pu).
-- No PC do parceiro, este mesmo script le o pedido e leva o Leon DELE para um ponto
-- do caminho por onde voce acabou de andar (chao que com certeza existe), 1 a 2 m atras de voce.
-- Quem foi puxado devolve "pa" no pacote, e voce ve na tela se ele recebeu.
-- "Ir ate o parceiro" (so no F10) faz o contrario, so no seu PC: leva o seu Leon ate ele.
local TECLA = 0x74 -- F5
local antes_tecla = false
local frame = 0
local caminho = {}          -- ultimos pontos por onde voce andou
local pedido = nil          -- { n, x, y, z, ate }
local ultimo_recebido = nil -- n do ultimo pedido do parceiro que ja foi atendido
local confirmado = nil      -- n do pedido que o parceiro avisou que recebeu
local aviso, aviso_ate, aviso_cor = nil, 0, 0xFF66DD66
local teleporte = nil       -- { x, y, z, origem, desde, quadros, firme, volta }
-- como esta o meu teleporte (pe): quem puxou ve "carregando" ou "nao deu" na tela dele
local meu_estado = nil      -- { n, "i" indo | "c" carregando | "ok" | "x" nao deu }
local puxao = nil           -- pedido do parceiro esperando a hora certa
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
    local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
    local ctx = cm and cm:call("getPlayerContextRef")
    local corpo = ctx and ctx:call("get_BodyGameObject")
    return corpo, corpo and corpo:call("get_Transform")
end

local function dist2(a, b) return (a.x - b.x) ^ 2 + (a.z - b.z) ^ 2 end

-- ponto do seu caminho de 1,2 m a 4 m atras de voce; sem isso, o seu proprio lugar
local function ponto_atras(p)
    for i = #caminho, 1, -1 do
        local c = caminho[i]
        local d = dist2(c, p)
        if d >= 1.2 * 1.2 and d <= 16 and math.abs(c.y - p.y) < 1.5 then return c end
    end
    return { x = p.x, y = p.y, z = p.z }
end

function coop_puxar_parceiro()
    local _, tr = meu_corpo()
    if not tr then avisar(TR("Puxar: seu Leon não está carregado", "Pull: your Leon isn't loaded"), 3, 0xFF5A5AE6); return end
    local p = tr:call("get_Position")
    local alvo = ponto_atras({ x = p.x, y = p.y, z = p.z })
    pedido = { n = (os.time() % 100000) * 100 + math.random(0, 99), x = alvo.x, y = alvo.y, z = alvo.z, ate = os.clock() + 2.5 }
    avisar(TR("Puxando o parceiro...", "Pulling your partner..."), 3)
    L(string.format("pedi puxar n=%d para %.2f %.2f %.2f", pedido.n, alvo.x, alvo.y, alvo.z))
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
        for _, m in ipairs({ "get_IsEventLocked", "get_IsLadder", "get_IsBoat", "get_IsMoveGimmickRide", "get_IsInsideElevator", "get_IsDoorPass", "get_IsJacked", "get_IsHookShot" }) do
            if ctx:call(m) == true then return true end
        end
        return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true
    end)
    return ok and r
end
coop_leon_ocupado = ocupado

function coop_ir_ate_parceiro()
    local r = coop_ler_remoto and coop_ler_remoto()
    -- correcao auditoria: x/y/z precisam ser numeros (Vector3f.new estouraria dentro do pcall do teleportar)
    if not (r and type(r.x) == "number" and type(r.y) == "number" and type(r.z) == "number") then
        avisar(TR("Ir até o parceiro: sem dados dele", "Go to partner: no data from your partner"), 3, 0xFF5A5AE6); return
    end
    -- correcao auditoria (M5): visto_em so muda quando chega um pacote com t novo (posicao.lua);
    -- remote.json congelado ha 3 s = exe ou parceiro parados, teleportar para posicao velha errado
    if not (visto_em and os.clock() - visto_em < 3) then
        if visto_em then L(string.format("ir ate o parceiro: sem pacote novo ha %.1f s", os.clock() - visto_em)) end
        avisar(TR("Ir até o parceiro: sem dados novos do parceiro", "Go to partner: no fresh partner data"), 3, 0xFF5A5AE6)
        return
    end
    if ocupado() then avisar(TR("Espere a cena, porta ou escada terminar", "Wait for the scene, door or ladder to finish"), 3, 0xFF66CCEE); return end
    meu_estado = nil
    coop_teleportar(r.x, r.y, r.z, "fui ate o parceiro")
    avisar(TR("Indo até o parceiro", "Going to your partner"), 3)
end

-- manda o pedido (pu) e a confirmacao (pa) junto com o pacote do posicao.lua
coop_extras = coop_extras or {}
coop_extras.pu = function()
    if pedido and os.clock() < pedido.ate then
        local function r3(v) return math.floor(v * 1000 + 0.5) / 1000 end
        return { pedido.n, r3(pedido.x), r3(pedido.y), r3(pedido.z) }
    end
    return nil
end
coop_extras.pa = function() return ultimo_recebido end

coop_extras.pe = function() return meu_estado end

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
        if meu_estado then meu_estado = { meu_estado[1], t.volta and "x" or "ok" } end
        if t.ao_fim then pcall(t.ao_fim, not t.volta) end
        return
    end
    if passou > 1.2 then
        avisar(TR("Carregando a área... ", "Loading the area... ") .. math.floor(passou) .. " s", 0.5, 0xFF66CCEE)
        if meu_estado and meu_estado[2] ~= "c" and not t.volta then meu_estado = { meu_estado[1], "c" } end
    end
    if passou > t.limite then
        if t.volta or t.sem_volta then
            -- nem esse lugar tem chao: solta (o coop_limbo.lua cuida se cair)
            L("esse lugar nao tem chao, soltei")
            teleporte = nil
            if meu_estado then meu_estado = { meu_estado[1], "x" } end
            if t.ao_fim then pcall(t.ao_fim, false) end
        else
            L("sem chao depois de " .. t.limite .. " s, voltando")
            t.volta, t.x, t.y, t.z, t.desde, t.quadros, t.firme = true, t.origem.x, t.origem.y, t.origem.z, os.clock(), 0, 0
            if meu_estado then meu_estado = { meu_estado[1], "x" } end
        end
    end
end
re.on_pre_application_entry("LateUpdateBehavior", function() pcall(aplicar_teleporte, false) end)

re.on_frame(function()
    frame = frame + 1
    pcall(aplicar_teleporte, true)
    pcall(function()
        local agora = reframework:is_key_down(TECLA)
        if agora and not antes_tecla and not coop_menu_aberto then coop_puxar_parceiro() end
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
            local r = coop_ler_remoto and coop_ler_remoto()
            -- o parceiro pediu para puxar voce
            if r and type(r.pu) == "table" and type(r.pu[1]) == "number" and r.pu[1] ~= ultimo_recebido then
                -- pu = { n, x, y, z }; correcao auditoria: TODOS os campos conferidos (coordenadas, altura,
                -- distancia e nome) antes de qualquer escrita de teleporte; pedido torto nao vira puxao
                local n, x, y, z = r.pu[1], r.pu[2], r.pu[3], r.pu[4]
                local nm = (type(r.nm) == "string" and r.nm:sub(1, 16)) or nil
                -- altura: teto de sanidade alinhado ao alcance do v96 (puxar de outra area tem diferenca
                -- de altura legitima; o antigo 30 m era do teleporte direto de 400 m)
                local valido = type(x) == "number" and type(y) == "number" and type(z) == "number"
                    and p and math.abs(y - p.y) < 2000 and dist2({ x = x, z = z }, p) < 2000 * 2000
                ultimo_recebido = n -- numero ja conferido: marca o pedido como atendido (nao reprocessa)
                if valido then
                    puxao = { n = n, x = x, y = y, z = z, ate = os.clock() + 15, nome = nm }
                else
                    meu_estado = { n, "x" }
                    L("pedido de puxar ignorado (longe demais ou sem posicao)")
                end
            end
            -- v81: no meio de cutscene, porta, escada ou barco espera terminar (ate 15 s)
            if puxao and p then
                if not ocupado() and not teleporte then
                    local q = puxao; puxao = nil
                    meu_estado = { q.n, "i" }
                    coop_teleportar(q.x, q.y, q.z, "parceiro me puxou n=" .. tostring(q.n))
                    caminho = {}
                    local nome = (coop_nome_dele and #coop_nome_dele > 0 and coop_nome_dele) or q.nome or TR("O parceiro", "Your partner")
                    avisar(nome .. TR(" puxou você para perto", " pulled you over"), 3)
                elseif os.clock() > puxao.ate then
                    meu_estado = { puxao.n, "x" }
                    L("puxao n=" .. tostring(puxao.n) .. " desistiu: ocupado por 15 s")
                    puxao = nil
                end
            end
            -- o parceiro avisou que recebeu o seu pedido
            if pedido and r and r.pa == pedido.n and confirmado ~= pedido.n then
                confirmado = pedido.n
                avisar(TR("Parceiro puxado para perto de você", "Partner pulled over to you"), 3)
                L("parceiro confirmou n=" .. tostring(pedido.n))
            end
            -- v81: o que esta acontecendo no jogo dele
            if pedido and r and type(r.pe) == "table" and r.pe[1] == pedido.n and r.pe[2] ~= pedido.visto then
                pedido.visto = r.pe[2]
                if r.pe[2] == "c" then avisar(TR("O jogo dele está carregando esta área...", "Their game is loading this area..."), 26, 0xFF66CCEE)
                elseif r.pe[2] == "ok" then avisar(TR("Parceiro chegou", "Your partner is here"), 3)
                elseif r.pe[2] == "x" then avisar(TR("Não deu para trazer o parceiro. Espere ele na porta dupla e tente de novo.", "Couldn't bring your partner. Wait for them at the double door and try again."), 7, 0xFF66CCEE) end
            end
            if pedido and confirmado ~= pedido.n and os.clock() > pedido.ate + 1.5 and not pedido.sem_resposta then
                pedido.sem_resposta = true
                avisar(TR("O parceiro não respondeu. Ele precisa estar com o jogo aberto e na mesma versão.", "Your partner didn't respond. They need the game open and the same version."), 5, 0xFF66CCEE)
                L("sem resposta do parceiro n=" .. tostring(pedido.n))
            end
        end
    end)
    if aviso and os.clock() < aviso_ate then draw.text(aviso, 20, 370, aviso_cor) end
end)
