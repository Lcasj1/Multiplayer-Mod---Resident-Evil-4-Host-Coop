-- RE4 Coop v112: mais do mundo igual para todos. O mesmo arquivo nas versoes de 2 e de 4 (usa as pecas do coop_mundo.lua).
-- 1) Parede do guindaste (capitulo 14): a vida dela e o dano dos tiros sao de todos. Quebrou no jogo de um, quebra no dos outros.
-- 2) Contagem de inimigos mortos que chama a proxima onda: vale a maior. Um inimigo que sumiu sem "morrer" aqui nao segura mais a historia.
-- 3) Relogio da fuga: todos com o mesmo tempo (o maior).
-- 4) Bondinho de carga e carrinho de mina: so partem com todos em cima (F6 vai sem esperar; depois de 5 min vai sozinho).
-- 5) Bondinho de uma pessoa: o carrinho anda junto com o parceiro na sua tela.
-- Campos do pacote: pw (parede), rl (relogio), bo (em qual bondinho estou), bw (estou esperando nele), gd (bondinho de uma pessoa).
local M = coop_mundo_lib
if not M then return end
local L, tentar, outros, codigo, jogador, mandar, gancho, faixa = M.L, M.tentar, M.outros, M.codigo, M.jogador, M.mandar, M.gancho, M.faixa
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local function num(v) return type(v) == "number" end
local ESPERA_MAX = 300

-- ===== quem esta carregado: uma classe por vez, para nao pesar =====
local TIPOS = { "GmBreakWall", "DeadEnemyCounter", "GmCargoGondola", "GmGondola" }
local tem, vez_tipo, visto_em = {}, 0, -10
for _, t in ipairs(TIPOS) do tem[t] = {} end
local function na_sala() return next(tem.GmBreakWall) ~= nil end -- a sala do guindaste (capitulo 14)
function coop_mundo2_objetos() return na_sala() or next(tem.GmCargoGondola) ~= nil or next(tem.GmGondola) ~= nil end -- para o coop_inimigos.lua: aqui ha objeto que leva gente
local function vivo(o)
    local ok, v = pcall(function() return sdk.is_managed_object(o) and o:call("get_Valid") ~= false and o:call("get_GameObject") ~= nil end)
    return ok and v
end
local function procurar(t)
    local r = {}
    local cena = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
    local comps = cena and cena:call("findComponents(System.Type)", sdk.typeof("chainsaw." .. t))
    for _, g in ipairs(comps and comps:get_elements() or {}) do
        local ok, cod = pcall(function()
            if t == "DeadEnemyCounter" then return g:call("get_GUID"):call("ToString()") end
            return g:call("get_HasInitialized") == true and codigo(g)
        end)
        if ok and cod then r[cod] = g end
    end
    tem[t] = r
end

-- ===== 1) parede =====
local parede = {} -- codigo -> { meu = dano dos meus tiros, ult = total que eu vi por ultimo, desde }
local pw = nil
local campo_arma = nil
local function por_arma(g, v)
    if not campo_arma then campo_arma = g:get_type_definition():get_field("_TotalScaledDamageFromWeapon"):get_offset_from_base() end
    g:write_qword(campo_arma, math.floor(v))
end
local function paredes(agora)
    pw = nil
    for cod, g in pairs(tem.GmBreakWall) do
        if not vivo(g) then tem.GmBreakWall[cod] = nil
        else
            local P = parede[cod] or { meu = 0, ult = 0 }
            parede[cod] = P
            local hp, arma = g:get_field("_NowWallScaledHP") or 0, g:get_field("_TotalScaledDamageFromWeapon") or 0
            local quebrou = g:get_field("_IsBroken") == true or g:get_field("_AlreadyBroken") == true
            if arma > P.ult then P.meu = P.meu + (arma - P.ult) end
            P.ult = arma
            local soma, menor, foi, perto = P.meu, nil, false, false
            for _, J in ipairs(outros(2)) do
                local r = J.r.pw
                if type(r) == "table" and r[1] == cod and num(r[2]) and num(r[3]) and coop_jogo_estavel and coop_jogo_estavel(J.r, 80) then
                    soma, perto = soma + math.max(r[3], 0), true
                    if r[4] == 1 then foi = true else menor = math.min(menor or r[2], r[2]) end
                end
            end
            if perto and not quebrou then
                if soma > arma then por_arma(g, soma); P.ult = soma end
                -- la a bola ja bateu e aqui nao: espera um pouco (a daqui pode estar batendo agora) e iguala
                local falta = foi and hp or (menor and menor < hp - 50 and hp - menor) or nil
                if not falta then P.desde = nil
                else
                    P.desde = P.desde or agora
                    if agora - P.desde > 2.5 then
                        P.desde = nil
                        if foi then g:call("set_ApprovedBreakDownByCrane", true); por_arma(g, math.max(soma, 100000000)); P.ult = math.max(soma, 100000000) end
                        g:call("addDamage", math.floor(math.max(falta, 1)), nil)
                        L("parede " .. cod .. (foi and ": quebrou no jogo do outro, quebrando aqui" or ": igualada (" .. math.floor(falta / 100) .. " de dano)"))
                    end
                end
            end
            if not pw or quebrou == false then pw = { cod, math.floor(hp), math.floor(P.meu), quebrou and 1 or 0 } end
        end
    end
end

-- ===== 2) contagem de mortos =====
local conta = {}   -- guid -> { n = o que eu avisei, deles = maior contagem dos outros, desde, sobra, sobra_ate }
local function contagens(agora)
    if not na_sala() then return end -- v114: so no guindaste. No resto da campanha cada jogo conta os seus, como na v111
    for id, g in pairs(tem.DeadEnemyCounter) do
        if not vivo(g) then tem.DeadEnemyCounter[id] = nil
        else
            local C = conta[id] or {}
            conta[id] = C
            local n = g:call("get_CurrentCount") or 0
            local rodando = g:call("get_IsRunning") == true
            if rodando and n > 0 and C.n ~= n then C.n = n; mandar("dc", id, n) end
            if rodando and C.deles and C.deles > n and agora - (C.deles_em or 0) < 300 then
                C.desde = C.desde or agora
                if agora - C.desde > 4 then
                    local falta = C.deles - n
                    C.desde, C.sobra, C.sobra_ate, C.n = nil, (C.sobra or 0) + falta, agora + 20, C.deles
                    g:call("set_CurrentCount", C.deles)
                    local mgr = sdk.get_managed_singleton("chainsaw.ScenarioFlagManager")
                    local l = g:get_field("_DataList")
                    for i = 0, (l and l:call("get_Count") or 0) - 1 do
                        local d = l:call("get_Item", i)
                        local q = d and d:call("get_Num")
                        if num(q) and q > n and q <= C.deles then mgr:call("requestSetFlag(System.Guid, System.Boolean)", d:call("get_Flag"), true) end
                    end
                    L("contagem de mortos igualada: " .. n .. " -> " .. C.deles)
                end
            else C.desde = nil end
        end
    end
end
coop_evento_ao.dc = function(id, n)
    if type(id) ~= "string" or not num(n) or n < 0 or n > 500 then return end
    local C = conta[id] or {}
    conta[id] = C
    if n > (C.deles or 0) then C.deles, C.deles_em = n, os.clock() end
end
-- a morte que ja contei adiantado nao conta de novo quando ela acontece aqui
gancho("DeadEnemyCounter", "notifyDead", function(args)
    if M.parado() then return end
    local pula = false
    pcall(function()
        local id = sdk.to_managed_object(args[2]):call("get_GUID"):call("ToString()")
        local C = conta[id]
        if C and (C.sobra or 0) > 0 then
            if os.clock() < (C.sobra_ate or 0) then C.sobra, pula = C.sobra - 1, true else C.sobra = 0 end
        end
    end)
    if pula then return sdk.PreHookResult.SKIP_ORIGINAL end
end)

-- ===== 3) relogio da fuga =====
local rl = nil
local function relogio()
    rl = nil
    local t = sdk.get_managed_singleton("chainsaw.TimerManager")
    if not t or t:get_field("_CurrentState") ~= 1 then return end
    local s = t:call("get_CurrentSecond")
    if not num(s) then return end
    rl = math.floor(s * 10 + 0.5) / 10
    for _, J in ipairs(outros(1)) do
        local d = J.r.rl
        if num(d) and d > s + 1 and d < s + 600 then
            t:call("set_CurrentSecond", d + 0.0)
            L(string.format("relogio igualado: %.0f s -> %.0f s", s, d))
            s, rl = d, d
        end
    end
end

-- ===== 4) partir juntos =====
local E = nil           -- { cod, cods, g, t, ir, nome }: estou esperando os outros subirem
local permitido = false
local solto = {}        -- carrinho -> { em = quando foi liberado, visto = ultima vez que perguntou }
local a_bordo = nil     -- codigo do bondinho em que estou
local function fora(cods) -- quem ainda nao subiu
    local n, total = 0, 0
    local mina = nil -- v119: no carrinho de mina, quem esta em outro capitulo ou ja fez esta viagem nao conta
    for c in pairs(cods) do if coop_juntos_carrinho and coop_juntos_carrinho(c) then mina = c end end
    for _, J in ipairs(outros(3)) do
        local dentro = type(J.r.bo) == "string" and cods[J.r.bo]
        if dentro or not mina or coop_juntos_no_carrinho(J, mina) then total = total + 1; if not dentro then n = n + 1 end end
    end
    return n, total
end
local function espera_max(e, agora) return e.carro and coop_juntos_carrinho_max and coop_juntos_carrinho_max(e.cod, agora - e.t) or ESPERA_MAX end
local function perto_de(g, p, raio)
    local q = g:call("get_GondolaPos")
    return q and (q.x - p.x) ^ 2 + (q.z - p.z) ^ 2 < raio * raio and math.abs(q.y - p.y) < 4
end
local function familia(g) -- o bondinho e os que andam junto com ele
    local r = {}
    local c = codigo(g)
    if c then r[c] = g end
    pcall(function() for _, f in ipairs(g:get_field("_Children"):get_elements()) do local k = codigo(f); if k then r[k] = f end end end)
    return r
end
local function mover(g)
    permitido = true
    local ok, e = pcall(function() g:call("requestMove") end)
    permitido = false
    if not ok then L("bondinho nao partiu: " .. tostring(e)) end
end
gancho("GmCargoGondola", "requestMove", function(args)
    if permitido or M.parado() then return end
    local ok, segura = pcall(function()
        local g = sdk.to_managed_object(args[2])
        local eu = jogador()
        local p = eu and eu:call("get_Position")
        if not p or g:get_field("_Routine") ~= 1 then return false end
        local cods, dentro = familia(g), nil
        for c, f in pairs(cods) do if perto_de(f, p, 4) then dentro = c end end
        if not dentro then return false end -- a historia mexendo num em que nao estou
        a_bordo = dentro
        if not M.op.esperar or fora(cods) == 0 then L("bondinho " .. dentro .. " partindo"); mandar("bp", dentro); return false end
        if not E then L("bondinho " .. dentro .. ": esperando os outros subirem") end
        E = E or { t = os.clock() }
        E.cod, E.cods, E.ir, E.saiu = dentro, cods, function() mover(g) end, function() local q = jogador(); q = q and q:call("get_Position"); return not (q and perto_de(cods[dentro], q, 6)) end
        return true
    end)
    if not ok then L("erro no bondinho: " .. tostring(segura):sub(1, 200)); return end
    if segura then return sdk.PreHookResult.SKIP_ORIGINAL end
end)
local carro = nil -- { cod, em }: o carrinho de mina em que estou
-- v119: o stepRideOnWaiting esta embutido no updateGimmick, e o gancho nele nunca rodava. Com o jogador ja sentado (passo 5), o jogo chama
-- setStep(6) para partir. Sem essa chamada ele fica parado e pede de novo no quadro seguinte
gancho("GmRailCar", "setStep", function(args)
    if M.parado() or (sdk.to_int64(args[3]) & 0xFFFFFFFF) ~= 6 then return end
    local ok, segura = pcall(function()
        local g = sdk.to_managed_object(args[2])
        if g:get_field("_CurrentStep") ~= 5 or g:get_field("_TargetEnemy") == true or not g:get_field("<Crew>k__BackingField") then return false end
        local cod, agora = codigo(g), os.clock()
        if not cod then return false end
        carro = { cod = cod, em = agora }
        local S = solto[cod]
        if S and agora - S.visto > 5 then S = nil end -- outra viagem
        if S then S.visto = agora; return false end
        local cods = { [cod] = g }
        if fora(cods) == 0 or (E and E.cod == cod and agora - E.t > espera_max(E, agora)) then
            solto[cod] = { visto = agora }
            if E and E.cod == cod then E = nil end
            L("carrinho " .. cod .. " partindo"); mandar("bp", cod)
            return false
        end
        if not E or E.cod ~= cod then L("carrinho " .. cod .. ": esperando os outros"); E = { t = agora, carro = true } end
        E.cod, E.cods, E.visto = cod, cods, agora
        E.ir = function() solto[cod] = { visto = os.clock() } end
        E.saiu = function() return os.clock() - E.visto > 2 end
        return true
    end)
    if not ok then L("erro no carrinho: " .. tostring(segura):sub(1, 200)); return end
    if segura then return sdk.PreHookResult.SKIP_ORIGINAL end
end)
local function partir(porque) -- quem espera decide ir
    local e = E
    E = nil
    if not e then return end
    L("bondinho " .. e.cod .. ": " .. porque)
    mandar("bp", e.cod)
    tentar("partir", e.ir)
end
local pedido = {} -- codigo -> ate quando: o outro partiu
coop_evento_ao.bp = function(cod) if type(cod) == "string" then pedido[cod] = os.clock() + 6 end end
local function bondinhos(agora)
    local eu = jogador()
    local p = eu and eu:call("get_Position")
    a_bordo = nil
    if carro and agora - carro.em > 1 and not (E and E.cod == carro.cod) then
        -- depois da partida a pergunta para de vir: enquanto o jogo disser que estou andando de carrinho, continuo nele
        local ok, v = pcall(function() return sdk.get_managed_singleton("chainsaw.RailCarManager"):call("get_IsRunning") == true end)
        if ok and v then carro.em = agora - 1 else carro = nil end
    end
    if carro then a_bordo = carro.cod end
    for cod, g in pairs(tem.GmCargoGondola) do
        if not vivo(g) then tem.GmCargoGondola[cod] = nil elseif p and perto_de(g, p, 4) then a_bordo = cod end
    end
    for cod, ate in pairs(pedido) do
        if agora > ate then pedido[cod] = nil
        elseif E and (E.cod == cod or E.cods[cod]) then
            pedido[cod] = nil
            local e = E; E = nil
            L("bondinho " .. cod .. ": partindo junto com o outro")
            tentar("partir junto", e.ir)
        elseif a_bordo == cod and tem.GmCargoGondola[cod] and tem.GmCargoGondola[cod]:get_field("_Routine") == 1 then
            pedido[cod] = nil
            L("bondinho " .. cod .. ": o outro deu a partida")
            local g = tem.GmCargoGondola[cod]
            local dono = g:get_field("_Owner")
            mover(dono or g)
        end
    end
    if E then
        if E.saiu() then L("bondinho " .. E.cod .. ": voce saiu, cancelado"); E = nil
        elseif agora - E.t > espera_max(E, agora) then partir("ninguem mais subiu, indo")
        elseif fora(E.cods) == 0 then partir("todos em cima") end
    end
end

-- ===== 5) bondinho de uma pessoa: so o que se ve =====
local gd, levado = nil, {} -- levado: codigo -> { tr, x, y, z, t }
local function posto(tr, x, y, z) local v = tr:call("get_Position"); v.x, v.y, v.z = x, y, z; tr:call("set_Position", v) end
local function bondinho_de_um(agora)
    gd = nil
    if next(tem.GmGondola) == nil then levado = {}; return end
    local eu = jogador()
    local p = eu and eu:call("get_Position")
    if not p then return end
    for cod, g in pairs(tem.GmGondola) do
        if not vivo(g) then tem.GmGondola[cod], levado[cod] = nil, nil
        else
            local passo = g:get_field("_CurrentStep")
            local caixa = g:get_field("_Box")
            local tr = caixa and caixa:call("get_Transform")
            local q = tr and tr:call("get_Position")
            local eu_nele = q and (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 + (q.z - p.z) ^ 2 < 9
            if q and passo == 2 and eu_nele and not levado[cod] then gd = { cod, math.floor(q.x * 100) / 100, math.floor(q.y * 100) / 100, math.floor(q.z * 100) / 100 } end
            local r = nil
            for _, J in ipairs(outros(0.7)) do if type(J.r.gd) == "table" and J.r.gd[1] == cod then r = J.r.gd end end
            local A = levado[cod]
            if r and num(r[2]) and num(r[3]) and num(r[4]) and passo == 1 and (A or not eu_nele) then
                if not A then A = { tr = tr, x = q.x, y = q.y, z = q.z }; levado[cod] = A end
                A.t = agora
                local d = math.sqrt((r[2] - q.x) ^ 2 + (r[3] - q.y) ^ 2 + (r[4] - q.z) ^ 2)
                local k = d > 5 and 1 or 0.2
                posto(tr, q.x + (r[2] - q.x) * k, q.y + (r[3] - q.y) * k, q.z + (r[4] - q.z) * k)
            elseif A and (passo ~= 1 or agora - A.t > 0.5) then -- acabou: volta para onde o jogo daqui tem ele
                levado[cod] = nil
                if passo == 1 then posto(tr, A.x, A.y, A.z) end
            end
        end
    end
end

-- ===== em todo quadro =====
local frame, F6, tecla_antes = 0, 0x75, false
re.on_pre_application_entry("UpdateBehavior", function()
    frame = frame + 1
    if frame < 60 or M.parado() then return end
    local agora = os.clock()
    if frame % 6 == 3 then
        local ok, eu = pcall(jogador)
        if not ok or not eu then E, a_bordo, pw, rl, gd = nil, nil, nil, nil, nil; return end
        if agora - visto_em > 1.2 then
            visto_em, vez_tipo = agora, vez_tipo % #TIPOS + 1
            tentar("procurar " .. TIPOS[vez_tipo], procurar, TIPOS[vez_tipo])
        end
        tentar("bondinhos", bondinhos, agora)
        if frame % 12 == 3 then tentar("paredes", paredes, agora); tentar("relogio", relogio) end
        if frame % 30 == 9 then tentar("contagens", contagens, agora) end
    end
    if next(tem.GmGondola) or next(levado) then tentar("bondinho de um", bondinho_de_um, agora) end
end)
re.on_frame(function()
    local tecla = reframework:is_key_down(F6)
    if tecla and not tecla_antes and E and not coop_menu_aberto then partir("F6, indo sem esperar") end
    tecla_antes = tecla
    if M.esperando() then return end
    pcall(function()
        if E then
            local n, total = fora(E.cods)
            faixa(E.carro and (M.GRUPO and TR("Carrinho: esperando jogadores ", "Minecart: waiting for players ") .. (1 + total - n) .. "/" .. (1 + total)
                    or TR("Carrinho: esperando o parceiro 1/2", "Minecart: waiting for player 1/2"))
                or M.GRUPO and TR("Bondinho: esperando jogadores ", "Cable car: waiting for players ") .. (1 + total - n) .. "/" .. (1 + total)
                or TR("Esperando o parceiro subir", "Waiting for your partner to get on"),
                TR("O jogo não travou. Sai sozinho em ", "The game isn't frozen. It leaves by itself in ") .. math.max(0, math.ceil(espera_max(E, os.clock()) - (os.clock() - E.t)))
                .. TR(" s, ou aperte F6 para ir agora", " s, or press F6 to go now"))
            return
        end
        for _, J in ipairs(outros(2)) do
            local mina = type(J.r.bw) == "string" and coop_juntos_carrinho and coop_juntos_carrinho(J.r.bw)
            if mina and J.r.bw ~= a_bordo and coop_juntos_espera_eu(J, J.r.bw) then
                faixa(M.GRUPO and coop_nome_de and coop_nome_de(J.k) .. TR(" está esperando você no carrinho", " is waiting for you at the minecart")
                    or TR("Seu parceiro está esperando você no carrinho", "Your partner is waiting for you at the minecart"), nil)
                return
            elseif not mina and type(J.r.bw) == "string" and J.r.bw ~= a_bordo then
                faixa(M.GRUPO and coop_nome_de and coop_nome_de(J.k) .. TR(" está esperando você no bondinho", " is waiting for you at the cable car")
                    or TR("Seu parceiro está esperando você no bondinho", "Your partner is waiting for you at the cable car"), nil)
                return
            end
        end
    end)
end)
coop_extras = coop_extras or {}
coop_extras.pw = function() return pw end
coop_extras.rl = function() return rl end
coop_extras.bo = function() return a_bordo end
coop_extras.bw = function() return E and E.cod or nil end
coop_extras.gd = function() return gd end
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    for _, t in ipairs(TIPOS) do tem[t] = {} end
    parede, conta, solto, pedido, levado = {}, {}, {}, {}, {}
    E, carro, a_bordo, pw, rl, gd = nil, nil, nil, nil, nil, nil
end
function coop_mundo2_estado() return { E = E, tem = tem, a_bordo = a_bordo, conta = conta, parede = parede, solto = solto, carro = carro } end
L("coop_mundo2 carregado")
