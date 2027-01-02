-- RE4 Coop: animais iguais nos dois jogos.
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
-- Corvo, galinha, morcego, rato e peixe sao "gimmicks" do jogo (chainsaw.GmAnimal), fora da lista de inimigos,
-- entao o coop_inimigos nao via eles. Aqui: quando um morre no jogo de um, morre tambem no jogo do outro,
-- com um golpe igual ao de um tiro de verdade (cai e solta o item sorteado dele, como se voce tivesse matado).
-- O golpe e copiado do ultimo tiro que voce deu em qualquer coisa (bicho, inimigo, barril); antes do primeiro tiro,
-- ou se o golpe falhar, o bicho so some (rotina Dead + marca de morto + escondido). Se o animal nao estiver carregado no outro PC (longe),
-- o registro dele no GimmickManager recebe a marca de morto, e ele ja nao aparece quando voce chegar la.
-- Os animais que o jogo trata como inimigo (tipos ch8, KindID 811xx) ja vao pelo coop_inimigos (vida e morte).
-- Animal sem codigo do jogo (varios corvos, galinhas e ratos): chave = hash da pasta + nome do objeto, e so vale
-- se o animal estiver a ate 30 m do ponto onde morreu no outro PC.
-- No pacote: campo "an" = { {n, chave, x, z}, ... } por 2 s (v120: e de novo para quem volta de uma queda, ver coop_repetir).
local ligado = true
local quadro = 0
local seq = os.time() * 10
local saida = {}            -- eventos seus { n, id, t }
local anterior = {}         -- id -> true (morto) / false (vivo)
local visto_vivo = {}       -- id -> hora em que foi visto vivo pela primeira vez (so manda morte depois de 5 s vivo)
local aplicado = {}         -- id -> os.clock() de quando aplicamos uma morte do parceiro (nao reenviar)
local pendentes = {}        -- id -> { x, z, t }: mortes do parceiro ainda nao aplicadas
local conferir = {}         -- mortes aplicadas: se em 1 s o animal ainda nao conta como morto, esconde de novo
local cache, cache_q = {}, -9999
local ultimo_n, ultimo_seq_remoto = nil, -1
local feitas, enviadas = 0, 0
local txt = "animais: aguardando"
local log = {}
local function L(t) log[#log + 1] = os.date("%H:%M:%S ") .. t; if #log > 80 then table.remove(log, 1) end; coop_log_gravar("coop/animais_log.json", log) end

-- rotina "Die" e "Dead" de cada tipo (enum RoutineType de cada classe)
local ROTINA = {
    GmCrow = { 7, 8 }, GmChicken = { 6, 7 }, GmBat = { 2, 3 }, GmMouse = { 6, 7 }, GmFish = { 4, 5 },
}

function coop_animais_ligado(v) if v ~= nil then ligado = v end; return ligado end

-- v4: modelo de golpe. Copia (na hora) o DamageInfo de um tiro de verdade: primeiro de um bicho, senao de qualquer coisa.
local modelo, modelo_de, modelo_area = nil, nil, nil
local function guardar_modelo(ptr, de)
    local info = sdk.to_managed_object(ptr)
    if not info then return end
    local novo = sdk.create_instance("chainsaw.HitController.DamageInfo")
    if not novo then return end
    novo = novo:add_ref()
    novo:call("copy(chainsaw.HitController.DamageInfo)", info)
    if (novo:call("get_Damage") or 0) <= 0 then return end
    modelo, modelo_de, modelo_area = novo, de, coop_area_n
end
-- v94: tiro guardado em outra area aponta para objetos que ja sumiram: nao serve mais
local function modelo_velho() return modelo ~= nil and modelo_area ~= coop_area_n end
function coop_animais_esquecer_modelo() modelo, modelo_de = nil, nil end -- para teste
function coop_animais_modelo() return modelo_de end
pcall(function()
    local m = sdk.find_type_definition("chainsaw.GmAnimal"):get_method("onHitDamage(chainsaw.HitController.DamageInfo)")
    sdk.hook(m, function(args)
        if modelo_de == "bicho" and not modelo_velho() then return end
        pcall(guardar_modelo, args[3], "bicho")
    end, function(r) return r end)
end)
pcall(function()
    local m = sdk.find_type_definition("chainsaw.HitController"):get_method("callbackDamageHit(chainsaw.HitController.DamageInfo)")
    sdk.hook(m, function(args)
        if modelo and not modelo_velho() then return end
        pcall(guardar_modelo, args[3], "outro")
    end, function(r) return r end)
end)

local function cena() return sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()") end
local function id_de(o) local ok, s = pcall(function() return o:call("get_ID"):call("ToString()") end); return ok and s or nil end
local function hash(t)
    local h = 5381
    for i = 1, #t do h = (h * 33 + t:byte(i)) % 4294967296 end
    return string.format("h%08X", h)
end
-- chave sem codigo: pasta + nome do objeto (iguais nos dois PCs), em hash para ir so com letras e numeros
local function chave_sem_id(o)
    local ok, k = pcall(function()
        local g = o:call("get_GameObject")
        local f = g:call("get_Folder")
        return (f and f:call("get_Path") or "") .. "/" .. g:call("get_Name")
    end)
    return ok and k and hash(k) or nil
end

-- animais carregados agora: { o, id, tipo }
local function animais()
    if quadro - cache_q < 60 then return cache end
    if cache_q >= 0 and coop_vez and not coop_vez() then return cache end -- outra busca neste quadro: fica para a proxima
    cache_q = quadro
    local r = {}
    local comps = cena():call("findComponents(System.Type)", sdk.typeof("chainsaw.GmAnimal"))
    local vistos = {}
    for _, c in ipairs(comps and comps:get_elements() or {}) do
        local id = id_de(c)
        local sem = false
        if not id then
            id, sem = chave_sem_id(c), true
            if id then
                vistos[id] = (vistos[id] or 0) + 1
                if vistos[id] > 1 then id = id .. "_" .. vistos[id] end
            end
        end
        if id then
            local tipo = "?"
            pcall(function() tipo = c:get_type_definition():get_name() end)
            r[#r + 1] = { o = c, id = id, tipo = tipo, sem = sem }
        end
    end
    cache = r
    return r
end

local function morto(a)
    local ok, v = pcall(function() return a.o:call("get_IsDead") end)
    if ok and v ~= nil then return v == true end
    return a.o:call("getGmFlag") == true
end

local function pos(a)
    local ok, q = pcall(function() return a.o:call("get_GameObject"):call("get_Transform"):call("get_Position") end)
    if ok and q then return q.x, q.z end
end

local function mandar(a)
    local id, tipo = a.id, a.tipo
    local x, z = pos(a)
    seq = seq + 1
    saida[#saida + 1] = { n = seq, id = id, t = os.clock(), x = x and math.floor(x * 10) / 10, z = z and math.floor(z * 10) / 10 }
    enviadas = enviadas + 1
    L("voce: " .. id .. " " .. tipo .. " morreu")
end

function coop_lista_animais()
    local agora, l, nova = os.clock(), {}, {}
    for _, e in ipairs(saida) do
        if coop_repetir(e.t) then nova[#nova + 1] = e; l[#l + 1] = { e.n, e.id, e.x, e.z } end -- v120
    end
    while #l > 30 do table.remove(l, 1); table.remove(nova, 1) end
    saida = nova
    return #l > 0 and l or nil
end

-- registro do GimmickManager (animal que nao esta carregado aqui)
local function marcar_registro(id)
    local gm = sdk.get_managed_singleton("chainsaw.GimmickManager")
    local col = gm and gm:get_field("_Context")
    local ok, en = pcall(function() return col:call("get_Values"):call("GetEnumerator") end)
    local i = 0
    while ok and en and en:call("MoveNext") and i < 8000 do
        i = i + 1
        local v = en:call("get_Current")
        if v and id_de(v) == id then
            if v:call("getGmFlag") then return "registro ja marcado" end
            v:call("setGmFlag", true)
            return "registro marcado"
        end
    end
    return nil
end

-- v119: o componente do bicho ainda existe? A lista vale por 1 s, e a area pode ter saido da memoria no meio. Mandar a rotina para um corvo
-- que ja nao existia deu 14 acessos invalidos dentro do jogo em 29/12 as 02:03 (o REFramework segurou). false aqui: como na v118.
local VELHO = true
local function existe(a) return not VELHO or not coop_comp_vivo or coop_comp_vivo(a.o) end
local function por_rotina(a, qual)
    local r = ROTINA[a.tipo]
    if not r then return false end
    local v = r[qual]
    pcall(function() a.o:call("set_Rno0", 0) end)
    if not pcall(function() a.o:call("set_Routine", v) end) then
        return pcall(function() a.o:set_field("_Routine", v) end)
    end
    return true
end

-- some com o animal direto (reserva): rotina Dead, marca de morto e esconde
local function sumir(a)
    if not existe(a) then -- v119: so a marca de morto
        cache_q = -9999
        if not a.sem then pcall(marcar_registro, a.id) end
        return
    end
    por_rotina(a, 2)
    if not a.sem then pcall(function() marcar_registro(a.id) end) end
    pcall(function() a.o:call("get_GameObject"):call("set_DrawSelf", false) end)
end

-- golpe igual a um tiro: o bicho morre pelo proprio jogo (queda, som, item sorteado)
local function golpear(a)
    if modelo_velho() then modelo, modelo_de = nil, nil end
    if not modelo then return false end
    if coop_corpo_estado and coop_corpo_estado(a.o:call("get_GameObject"), true) == "cru" then return false end -- v117: ainda nao comecou: nada de golpe
    return pcall(function()
        local info = sdk.create_instance("chainsaw.HitController.DamageInfo"):add_ref()
        info:call("copy(chainsaw.HitController.DamageInfo)", modelo)
        if not coop_tiro_conferir or not coop_tiro_conferir(info) then error("tiro velho") end
        pcall(function() info:call("set_ChildHitController", nil) end) -- v115: e do corpo que levou o tiro copiado
        if coop_tiro_completo and not coop_tiro_completo(info) then modelo, modelo_de = nil, nil; error("tiro sem dados") end
        pcall(function() info:call("set_Damage", math.max(info:call("get_Damage") or 0, 999)) end)
        pcall(function() info:call("set_IsKill", true) end)
        pcall(function() info:set_field("<DamageGameObject>k__BackingField", a.o:call("get_GameObject")) end)
        a.o:call("onHitDamage(chainsaw.HitController.DamageInfo)", info)
    end)
end

local function aplicar(id, x, z)
    for _, a in ipairs(animais()) do
        if a.id == id and existe(a) then
            if a.sem and x and z then
                local ax, az = pos(a)
                if ax and (ax - x) ^ 2 + (az - z) ^ 2 > 900 then return nil end -- outro animal com o mesmo nome: espera
            end
            aplicado[id] = os.clock()
            if morto(a) then return "ja estava morto" end
            anterior[id] = true
            -- v4: golpe igual a um tiro (morre e solta o item sorteado). Sem modelo ou se falhar: some direto.
            -- (a rotina Die sozinha fazia o corvo levantar voo; por isso nao e usada)
            if golpear(a) then
                conferir[#conferir + 1] = { a = a, ate = os.clock() + 1.5 }
                return "morreu pelo golpe (" .. a.tipo .. ", modelo " .. tostring(modelo_de) .. ")"
            end
            sumir(a)
            conferir[#conferir + 1] = { a = a, ate = os.clock() + 1.0 }
            return "sumiu (" .. a.tipo .. ", sem golpe; modelo " .. tostring(modelo_de) .. ")"
        end
    end
    if id:sub(1, 1) == "h" then return nil end -- sem codigo: nao tem registro, espera carregar
    local r = marcar_registro(id)
    if r then return r end
    return nil -- nao achei: fica pendente
end
function coop_animais_aplicar(id, x, z) return aplicar(id, x, z) end -- para teste

-- v115: cobra (Ch8g2z0, KindID 81107). O jogo trata ela como inimigo, e ate a v71 o coop_inimigos zerava a vida dela no outro jogo e
-- ficava forcando uma animacao de queda de gente a cada 10 quadros. So zerar a vida nao faz a cobra morrer (ela so morre recebendo um
-- golpe), entao ela continuava viva por dentro, a animacao recomecava sem parar e o som junto. Por isso ela saiu do co-op na v72.
-- Agora ela continua fora do coop_inimigos (posicao, acao e vida sao de cada jogo) e so a MORTE vem para ca, como a dos ratos: um golpe de
-- verdade, uma vez, pelo caminho do jogo. Nunca mexe na vida nem na animacao dela. O corpo vira o item dela em cada jogo.
local COBRA = 81107
local cobras, cobra_golpe = {}, {} -- codigo -> { c, desde, viva }; codigo -> golpes que ela ja levou daqui
local T_HIT, cobra_erro
local function ler_cobras()
    local l = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("get_EnemyContextList")
    local agora, tem = os.clock(), {}
    for i = 0, (l and l:call("get_Count") or 0) - 1 do
        local c = l:call("get_Item", i)
        if c and c:call("get_KindID") == COBRA then
            local id = c:call("get_SpawnerID")
            id = id and "c:" .. id:call("ToString()")
            local hp = id and c:call("get_HitPoint")
            if hp then
                local viva = (hp:call("get_CurrentHitPoint") or 0) > 0
                local e = cobras[id]
                if not e or e.c:get_address() ~= c:get_address() or viva and not e.viva then e = { desde = agora, viva = viva, inicio = viva } end
                e.c, e.hp = c, hp
                if e.viva and not viva then -- morreu agora
                    e.viva = false
                    if e.inicio and not (aplicado[id] and agora - aplicado[id] < 5) then
                        seq = seq + 1
                        saida[#saida + 1] = { n = seq, id = id, t = agora }
                        enviadas = enviadas + 1
                        L("voce: cobra " .. id .. " morreu")
                    end
                    if ligado then pendentes[id] = nil end
                end
                tem[id] = e
            end
        end
    end
    cobras = tem
end
local function preso() -- agarrado ou no meio de uma cena: a cobra espera
    local ok, v = pcall(function()
        local p = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef")
        return p:call("get_IsJacked") == true or ((not coop_ctx_inteiro or coop_ctx_inteiro(p)) and p:call("get_IsEventLocked") == true) or sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true
    end)
    return not ok or v
end
-- nil = ainda nao deu (fica pendente e tenta de novo a cada 2 s)
local function matar_cobra(id)
    local e = cobras[id]
    if not e then return nil end
    if not e.viva then return "ja estava morta" end
    if os.clock() - e.desde < 1.5 or preso() then return nil end
    if (cobra_golpe[id] or 0) >= 3 then return "nao aceitou o golpe: fica como esta" end
    if modelo_velho() then modelo, modelo_de = nil, nil end
    if not modelo then return nil end -- ainda nao houve nenhum tiro aqui para copiar
    local go = e.c:call("get_BodyGameObject")
    if not go or coop_go_vivo and not coop_go_vivo(go) then return nil end
    T_HIT = T_HIT or sdk.typeof("chainsaw.HitController")
    local hit = go:call("getComponent(System.Type)", T_HIT)
    if not hit or hit:call("get_Setuped") ~= true or hit:call("get_Delegate") == nil then return nil end -- ainda nascendo
    if coop_corpo_estado and coop_corpo_estado(go, true) ~= "pronto" then return nil end -- v117: corpo desligado ou que ainda nao comecou
    local info = sdk.create_instance("chainsaw.HitController.DamageInfo"):add_ref()
    info:call("copy(chainsaw.HitController.DamageInfo)", modelo)
    if not coop_tiro_conferir or not coop_tiro_conferir(info) or coop_tiro_completo and not coop_tiro_completo(info) then modelo, modelo_de = nil, nil; return nil end
    pcall(function() info:call("set_ChildHitController", nil) end)
    info:call("set_Damage", math.max(info:call("get_Damage") or 0, 999))
    pcall(function() info:call("set_IsKill", true) end)
    pcall(function() info:set_field("<DamageGameObject>k__BackingField", go) end)
    aplicado[id], cobra_golpe[id] = os.clock(), (cobra_golpe[id] or 0) + 1
    hit:call("callbackDamageHit(chainsaw.HitController.DamageInfo)", info)
    if (e.hp:call("get_CurrentHitPoint") or 0) > 0 then aplicado[id] = nil; return nil end
    e.viva = false
    return "cobra morreu pelo golpe"
end

local function receber(id, x, z)
    local ok, r = pcall(id:sub(1, 2) == "c:" and matar_cobra or aplicar, id, x, z)
    if ok and r then feitas = feitas + 1; L("parceiro: " .. id .. " -> " .. r)
    else pendentes[id] = { x, z, os.clock() }; L("parceiro: " .. id .. " -> pendente " .. (ok and "" or tostring(r))) end
end

-- v115: rato de missao do mercador. Cada um tem uma marca da historia que liga quando ele morre, e e ela que conta na missao. O estado das
-- missoes vale para todos (coop_missoes.lua), entao quem entra depois ou volta de um save mais antigo pode ter a marca ligada e o rato vivo:
-- depois de 6 s assim ele some, sem soltar item (a morte ao vivo chega antes, pelo aviso, e continua igual).
local marca_do, marca_desde, marca_olhada = {}, {}, -99
local function ratos_ja_contados()
    if not ligado or os.clock() - marca_olhada < 1 then return end
    marca_olhada = os.clock()
    local sf = sdk.get_managed_singleton("chainsaw.ScenarioFlagManager")
    for _, a in ipairs(animais()) do
        if a.tipo == "GmMouse" and sf then
            local ok, sim = pcall(function()
                local g = marca_do[a.id]
                if g == nil then
                    g = a.o:call("get_DeadSetFlag")
                    if not g or g:call("ToString()"):find("^0+%-0+%-") then g = false end
                    marca_do[a.id] = g
                end
                return g and not morto(a) and sf:call("checkFlag(System.Guid)", g) == true
            end)
            if ok and sim then
                marca_desde[a.id] = marca_desde[a.id] or os.clock()
                if os.clock() - marca_desde[a.id] > 6 then
                    marca_desde[a.id], anterior[a.id], aplicado[a.id] = nil, true, os.clock()
                    sumir(a)
                    L("rato " .. a.id .. " ja contava na missao: sumiu aqui tambem")
                end
            else marca_desde[a.id] = nil end
        end
    end
end

local function olhar()
    local agora = os.clock()
    for _, a in ipairs(animais()) do
        local ok, m = false, nil
        if not coop_comp_vivo or coop_comp_vivo(a.o) then ok, m = pcall(morto, a) end
        if ok then
            local antes = anterior[a.id]
            if m == false and not visto_vivo[a.id] then visto_vivo[a.id] = agora end
            -- v3: ao carregar a area o jogo mostra o animal "vivo" por um instante antes de ler a marca de morto;
            -- so conta como morte nova se ele ficou vivo pelo menos 5 s
            if antes == false and m == true and not (aplicado[a.id] and agora - aplicado[a.id] < 5)
                and visto_vivo[a.id] and agora - visto_vivo[a.id] > 5 then -- v95: pelo relogio (a 144 fps eram 2 s)
                mandar(a)
            end
            anterior[a.id] = m
        else
            cache_q = -9999 -- objeto sumiu: refaz a lista
        end
    end
end

re.on_frame(function()
    quadro = quadro + 1
    if quadro % 10 ~= 7 then return end
    local ok, e = pcall(function()
        local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
        if not (cm and cm:call("getPlayerContextRef")) then anterior = {}; visto_vivo = {}; cache_q = -9999; cobras = {}; return end
        olhar()
        ratos_ja_contados()
        local okc, ec = pcall(ler_cobras)
        if not okc and ec ~= cobra_erro then cobra_erro = ec; L("cobra: " .. tostring(ec)) end
        if #conferir > 0 then
            local resta = {}
            for _, c in ipairs(conferir) do
                if coop_comp_vivo and not coop_comp_vivo(c.a.o) then -- v119: foi embora com a area: nao ha mais o que conferir
                elseif os.clock() >= c.ate then
                    local okm, m = pcall(morto, c.a)
                    if okm and not m then pcall(sumir, c.a); L("reserva: " .. c.a.id .. " nao morreu, sumiu direto") end
                else resta[#resta + 1] = c end
            end
            conferir = resta
        end
        -- mortes novas do parceiro
        if ligado and coop_ler_remoto and coop_remoto_seq and coop_remoto_seq ~= ultimo_seq_remoto then
            ultimo_seq_remoto = coop_remoto_seq
            local r = coop_ler_remoto()
            local lista = r and r.an
            if type(lista) == "table" and #lista > 0 then
                local maior = (type(lista[#lista]) == "table" and lista[#lista][1]) or 0
                if not ultimo_n or maior < ultimo_n then ultimo_n = 0 end
                for _, ev in ipairs(lista) do
                    if type(ev) == "table" and type(ev[1]) == "number" and ev[1] > ultimo_n and type(ev[2]) == "string" then
                        ultimo_n = ev[1]
                        receber(ev[2], tonumber(ev[3]), tonumber(ev[4]))
                    end
                end
            end
        end
        -- pendentes: tenta de novo a cada 2 s (animal pode ter carregado)
        if quadro % 120 == 7 then
            for id, pe in pairs(pendentes) do
                local ok2, r = pcall(id:sub(1, 2) == "c:" and matar_cobra or aplicar, id, pe[1], pe[2])
                if ok2 and r then pendentes[id] = nil; feitas = feitas + 1; L("pendente " .. id .. " -> " .. r)
                elseif os.clock() - pe[3] > 900 then pendentes[id] = nil end -- desiste depois de 15 min
            end
        end
        txt = string.format("animais: %d mortes enviadas, %d do parceiro aplicadas", enviadas, feitas)
    end)
    if not ok then txt = "animais erro: " .. tostring(e) end
end)

re.on_frame(function()
    if not coop_hud_limpo then draw.text(txt, 20, 242, 0xFF9AE6B4) end
end)

-- teste sozinho: coop_animais_teste() mata o animal vivo mais perto do Leon (ate 25 m) como se o parceiro tivesse matado
function coop_animais_teste()
    local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
    local p = cm:call("getPlayerContextRef"):call("get_Position")
    cache_q = -9999
    local melhor, md = nil, 625
    for _, a in ipairs(animais()) do
        local okm, m = pcall(morto, a)
        if okm and not m then
            local q = a.o:call("get_GameObject"):call("get_Transform"):call("get_Position")
            local d = (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 + (q.z - p.z) ^ 2
            if d < md then melhor, md = a, d end
        end
    end
    if not melhor then return "nenhum animal vivo a menos de 25 m" end
    local r = aplicar(melhor.id)
    L("teste: " .. melhor.id .. " " .. melhor.tipo .. string.format(" a %.1f m -> ", math.sqrt(md)) .. tostring(r))
    return melhor.tipo .. string.format(" a %.1f m: ", math.sqrt(md)) .. tostring(r)
end

coop_extras = coop_extras or {}
coop_extras.an = coop_lista_animais
L("script carregado")

-- v80: save carregado (o posicao.lua chama uns 2 s depois): esquece o que era da partida anterior,
-- como o Reset scripts fazia. Opcoes e escolhas do menu ficam.
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    anterior, visto_vivo, aplicado, pendentes, conferir, saida = {}, {}, {}, {}, {}, {}
    marca_do, marca_desde = {}, {}
    cobras, cobra_golpe = {}, {}
    modelo, modelo_de = nil, nil -- o tiro guardado aponta para objetos da partida anterior
    cache, cache_q = {}, -9999
end
