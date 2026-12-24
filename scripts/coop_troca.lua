-- coop_troca.lua: troca a APARENCIA do seu personagem no meio do jogo (F10 > Voce).
-- Voce continua se mexendo como o Leon (mesmas animacoes, armas e voz); so a roupa, a cabeca e o cabelo mudam.
-- As pecas novas ficam penduradas no corpo do Leon (mesmas juntas), entao o posicao.lua ja manda
-- elas para o parceiro e o boneco dele mostra o personagem novo. O nome do personagem vai na placa (campo pc).
-- Ideia: so malha (via.render.Mesh), nunca prefab de cabeca (prefab de cabeca solto fecha o jogo).
local PERS = {
    { id = "leon", nome = "Leon" },
    { id = "ashley", nome = "Ashley", raiz = "_Chainsaw", g = "cha1", b = "cha100", p = { "00", "01", "10", "20" } },
    { id = "luis", nome = "Luis", raiz = "_Chainsaw", g = "cha3", b = "cha300", p = { "00", "10", "20" } },
    { id = "ada", nome = "Ada", raiz = "_Mercenaries", g = "cha8", b = "cha800", p = { "00", "10", "20" } },
    { id = "krauser", nome = "Krauser", raiz = "_Mercenaries", g = "chi2", b = "chi200", p = { "00", "10", "21" }, fora = { "l_arm_mat", "r_arm_mat", "body00_mat", "film2_mat", "film_mat" } },
    { id = "hunk", nome = "HUNK", raiz = "_Mercenaries", g = "chi3", b = "chi300", p = { "00", "10" } },
    -- v90: a roupa do Wesker no Mercenarios (prefabs chi500) usa as malhas da pasta chj0 (feitas para o Separate Ways).
    -- A cabeca tem dois oculos: o grupo 1 e o normal; o grupo 2, de lente vermelha, ficaria por cima dele.
    { id = "wesker", nome = "Wesker", raiz = "_Mercenaries", g = "chj0", b = "chj000", p = { "00", "10", "20" }, partes_fora = { head = { 2 } } },
    -- v90: Salazar humano (o do chefe e outro, chf6). E bem mais baixo que o Leon (cabeca a 1,26 m, a do Leon a 1,64 m).
    { id = "salazar", nome = "Salazar", raiz = "_Chainsaw", g = "chb6", b = "chb600", p = { "00", "01", "10", "20" }, baixinho = true },
}
local POR_ID = {}
for _, p in ipairs(PERS) do POR_ID[p.id] = p end
-- nome da peca igual ao do Leon, para o boneco do parceiro montar do mesmo jeito
local function nome_peca(nn)
    if nn == "00" then return "body" elseif nn:sub(1, 1) == "0" then return "jacket" elseif nn:sub(1, 1) == "1" then return "head" end
    return "hair"
end

local escolhido = "leon"
pcall(function()
    local c = json.load_file("coop/troca.json")
    if c and type(c.id) == "string" and POR_ID[c.id] then escolhido = c.id end
end)
local frame = 0
local criadas = {}        -- { end_go, mesh, n, m, criado }
local montado_para = nil  -- id do personagem montado agora
local corpo_end, pasta_end = nil, nil
local escondidas = {}     -- endereco -> nome das pecas do Leon que este script escondeu (para mostrar de novo)
-- o que este script mudou no Leon fica tambem num arquivo: se os scripts forem reiniciados no meio,
-- a proxima vez desfaz (senao o Leon ficava invisivel e as armas fora do lugar)
local pendente = json.load_file("coop/troca_estado.json")
if type(pendente) ~= "table" or (not next(pendente.esc or {}) and not next(pendente.itens or {})) then pendente = nil end
local msg, msg_cor = nil, nil
local salvar_estado = nil
local falhou = {}         -- personagem que nao carregou neste jogo
local troca_v = nil       -- v84: andamento da troca (ver conferir)
local cache_res = {}

local function L(m) log.info("[coop_troca] " .. m) end

local function recurso(caminho, tipo)
    if cache_res[caminho] then return cache_res[caminho] end
    local ok, h = pcall(function()
        local r = sdk.create_resource(tipo, caminho)
        if not r then return nil end
        r = r:add_ref()
        local hh = r:create_holder(tipo .. "Holder")
        return hh and hh:add_ref()
    end)
    if ok and h then cache_res[caminho] = h; return h end
    return nil
end

local mk_fld = sdk.find_type_definition("via.GameObject"):get_method("create(System.String, via.Folder)")

-- So mexe em objetos que estao vivos agora: sempre percorre os filhos do corpo do Leon,
-- nunca guarda objeto velho para mexer depois (o jogo pode ter apagado ao trocar de area).
local BASES = {}
for _, p in ipairs(PERS) do if p.b then BASES[#BASES + 1] = "/" .. p.b .. "_" end end
local function caminho_malha(go)
    local m = go:call("getComponent(System.Type)", sdk.typeof("via.render.Mesh"))
    if not m then return nil end
    local p = nil
    pcall(function() p = m:call("getMesh"):call("get_ResourcePath") end)
    return p
end
local function e_de_troca(p)
    for _, b in ipairs(BASES) do if p:find(b, 1, true) then return true end end
    return false
end
local function enderecos_criadas()
    local s = {}
    for _, c in ipairs(criadas) do s[c.end_go] = true end
    return s
end
local function cada_filho(tr, fn)
    local f = tr:call("get_Child")
    while f do
        local go = f:call("get_GameObject")
        local prox = f:call("get_Next")
        if go then fn(go) end
        f = prox
    end
end

-- esconde as pecas de outro personagem que nao sao as de agora (ex.: sobra de antes de trocar de area)
local function limpar_extras(tr)
    local minhas = enderecos_criadas()
    cada_filho(tr, function(go)
        if not minhas[go:get_address()] and go:call("get_DrawSelf") then
            local p = caminho_malha(go)
            if p and e_de_troca(p) then
                go:call("set_DrawSelf", false)
                pcall(function() go:call("set_Name", "coop_apagado") end)
                cada_filho(go:call("get_Transform"), function(f) f:call("set_DrawSelf", false) end)
            end
        end
    end)
end

-- acessorio do Leon (oculos, chapeu...): malha "ac" + numero
function e_acessorio(p) return (p:match("([^/]+)$") or ""):match("^ac%d") ~= nil end
-- esconde as pecas de roupa do Leon (malhas da pasta ch/cha0) e os acessorios dele que estao no corpo
local function esconder_leon(tr)
    cada_filho(tr, function(go)
        if go:call("get_DrawSelf") then
            local p = caminho_malha(go)
            -- v73: so esconde acessorio VESTIDO (oculos etc., preso com as mesmas juntas do corpo).
            -- Acessorio segurado numa junta (lanterna ac0000 na mao esquerda, lanterna da Ashley ac03xx) fica:
            -- antes a lanterna sumia com os outros personagens e a luz dela apagava junto (partes escuras).
            if p and (p:find("/Character/ch/cha0/", 1, true)
                or (e_acessorio(p) and go:call("get_Transform"):call("get_SameJointsConstraint"))) then
                go:call("set_DrawSelf", false)
                escondidas[go:get_address()] = go:call("get_Name") or ""
                if salvar_estado then salvar_estado() end
            end
        end
    end)
end

-- mostra de novo so as pecas do Leon que este script escondeu
local function mostrar_leon(tr)
    if not next(escondidas) then return end
    cada_filho(tr, function(go)
        if escondidas[go:get_address()] and not go:call("get_DrawSelf") then go:call("set_DrawSelf", true) end
    end)
    escondidas = {}
    if salvar_estado then salvar_estado() end
end

-- segurança: se o Leon escolhido nao tem nenhuma peca de roupa aparecendo, mostra as dele que estao escondidas
local conferido_leon = nil
local function garantir_leon_visivel(tr, ce)
    if conferido_leon == ce then return end
    conferido_leon = ce
    local visiveis, escondidas_agora = 0, {}
    cada_filho(tr, function(go)
        local p = caminho_malha(go)
        if p and p:find("/Character/ch/cha0/", 1, true) then
            if go:call("get_DrawSelf") then visiveis = visiveis + 1 else escondidas_agora[#escondidas_agora + 1] = go end
        end
    end)
    if visiveis == 0 and #escondidas_agora > 0 then
        for _, go in ipairs(escondidas_agora) do go:call("set_DrawSelf", true) end
        L("Leon estava invisivel: mostrei " .. #escondidas_agora .. " pecas")
    end
end

-- v72: a troca so vale quando voce esta com o Leon. Na parte em que se controla a Ashley, o corpo do jogador e
-- outro (ch0a1z0, KindID 110000) e as pecas de verdade dela usam a mesma malha cha100 da troca: o limpar_extras
-- achava que eram sobra da troca e escondia todas (Ashley invisivel, so a lanterna e a sombra).
local LEON_KIND = 100000
local NOME_DO_JOGADOR = { [110000] = "Ashley" }
local jogador_leon, jogador_nome = true, nil
local devolvidas_log = nil
-- corpo que nao e o Leon: mostra de novo as pecas de verdade que versoes antigas esconderam (filhos diretos com
-- as mesmas juntas do corpo) e esconde o que sobrou da troca montada em cima dele (corpo solto, sem as mesmas juntas)
local function devolver_pecas_do_jogo(tr)
    local mostradas, tiradas = 0, 0
    cada_filho(tr, function(go)
        local p = caminho_malha(go)
        if not (p and e_de_troca(p)) then return end
        local t = go:call("get_Transform")
        if t:call("get_SameJointsConstraint") then
            if go:call("get_Name") == "coop_apagado" and not go:call("get_DrawSelf") then
                go:call("set_DrawSelf", true)
                cada_filho(t, function(f) f:call("set_DrawSelf", true) end)
                pcall(function() go:call("set_Name", nome_peca(p:match("_(%d%d)%.mesh$") or "00")) end)
                mostradas = mostradas + 1
            end
        elseif go:call("get_DrawSelf") then
            go:call("set_DrawSelf", false)
            pcall(function() go:call("set_Name", "coop_apagado") end)
            cada_filho(t, function(f) f:call("set_DrawSelf", false) end)
            tiradas = tiradas + 1
        end
    end)
    if mostradas + tiradas > 0 then
        devolvidas_log = mostradas .. " pecas do personagem mostradas de novo, " .. tiradas .. " sobras da troca tiradas"
        L(devolvidas_log)
    end
end

local function ler_malha(m)
    local r = {}
    for _, n in ipairs({ "get_MeshReady", "get_HasJoint", "get_LodCount", "get_ReadyToDraw", "get_MaterialReady", "get_Enabled" }) do
        local ok, v = pcall(function() return m:call(n) end)
        r[#r + 1] = n:gsub("get_", "") .. "=" .. (ok and tostring(v) or "erro")
    end
    local okd, d = pcall(function() return m:call("get_GameObject"):call("get_DrawSelf") end)
    r[#r + 1] = "DrawSelf=" .. (okd and tostring(d) or "erro")
    return table.concat(r, " ")
end
-- partes da malha que nao queremos (ex.: braco mutante do Krauser): esconde os materiais com estes nomes
local MATERIAIS_FORA = { "mut", "blade", "claw", "tentacle", "plaga", "parasite", "monster", "arm_b", "deform" }
local function limpar_materiais(m, base, fora)
    local nomes = {}
    local exatos = {}
    for _, f in ipairs(fora or {}) do exatos[f] = true end
    pcall(function()
        local n = m:call("get_MaterialNum") or 0
        for i = 0, n - 1 do
            local nome = tostring(m:call("getMaterialName", i))
            nomes[#nomes + 1] = i .. ":" .. nome
            local baixo = nome:lower()
            local tirar = exatos[baixo]
            for _, f in ipairs(MATERIAIS_FORA) do if baixo:find(f, 1, true) then tirar = true end end
            if tirar then m:call("setMaterialsEnable", i, false); nomes[#nomes] = nomes[#nomes] .. "(fora)" end
        end
    end)
    local partes = nil
    pcall(function() partes = m:call("getPartsEnableCount") end)
    L("materiais " .. base .. " partes=" .. tostring(partes) .. " : " .. table.concat(nomes, ", "))
end

-- v90: esconde grupos inteiros da malha (setPartsEnable usa o numero do grupo) e volta "110..." para o parceiro fazer igual
local function tirar_partes(m, lista)
    if not lista then return nil end
    local t, maior = {}, 0
    for _, i in ipairs(lista) do
        t[i] = true
        if i > maior then maior = i end
        pcall(function() m:call("setPartsEnable", i, false) end)
    end
    local s = {}
    for i = 0, maior do s[#s + 1] = t[i] and "0" or "1" end
    return table.concat(s)
end

local erro_maos = false
local corpo_novo = nil   -- { tr, end_go } do corpo do personagem novo (a pose dele e copiada do Leon)
local function montar(pers, corpo, pasta)
    local tr = corpo:call("get_Transform")
    corpo_novo = nil
    local tr_corpo_novo = nil
    for _, nn in ipairs(pers.p) do
        local base = pers.raiz .. "/Character/ch/" .. pers.g .. "/" .. pers.b .. "/" .. nn .. "/" .. pers.b .. "_" .. nn
        local h = recurso(base .. ".mesh", "via.render.MeshResource")
        if h then
            local ok, e = pcall(function()
                local nome = nome_peca(nn)
                local go = mk_fld:call(nil, nome, pasta):add_ref()
                go:call(".ctor")
                local m = go:call("createComponent(System.Type)", sdk.typeof("via.render.Mesh")):add_ref()
                m:call(".ctor()")
                m:call("setMesh", h)
                local mt = recurso(base .. ".mdf2", "via.render.MeshMaterialResource")
                if mt then m:call("set_Material", mt) end
                local t = go:call("get_Transform")
                if nome == "body" then
                    -- corpo novo: filho do Leon, sem copiar o tamanho dos ossos dele (senao fica esticado)
                    t:call("set_Parent", tr)
                    t:call("set_SameJointsConstraint", false)
                    t:call("set_LocalPosition", Vector3f.new(0, 0, 0))
                    -- sem giro proprio: ao pendurar, o jogo guardava o giro do Leon naquela hora (corpo ficava virado)
                    local lr = t:call("get_LocalRotation")
                    lr.x, lr.y, lr.z, lr.w = 0, 0, 0, 1
                    t:call("set_LocalRotation", lr)
                    tr_corpo_novo = t
                    corpo_novo = { tr = t, end_go = go:get_address(), pares = nil, criado = frame, mesh = m }
                else
                    -- cabeca e cabelo seguem o corpo NOVO (que ja tem o tamanho certo)
                    t:call("set_Parent", tr_corpo_novo or tr)
                    t:call("set_SameJointsConstraint", true)
                end
                criadas[#criadas + 1] = { end_go = go:get_address(), mesh = m, n = nome, m = base, mt = mt and (base .. ".mdf2"), criado = frame }
                L("peca " .. nome .. " material=" .. tostring(mt ~= nil) .. " " .. ler_malha(m))
                limpar_materiais(m, base, nome == "body" and pers.fora or nil)
                criadas[#criadas].pe = tirar_partes(m, pers.partes_fora and pers.partes_fora[nome])
            end)
            if not ok then L("peca " .. base .. " falhou: " .. tostring(e)) end
        end
    end
    montado_para = pers.id
    L("montado " .. pers.id .. " (" .. #criadas .. " pecas)")
end

-- liga as juntas do Leon as do corpo novo pelo nome; guarda a posicao "de fabrica" de cada junta do corpo novo
local leon_quadril_ref = nil
-- v77: juntas do braco e da mao (ombro ate a ponta dos dedos)
local function e_do_braco(n)
    if type(n) ~= "string" or not n:find("^[LR]_") then return false end
    for _, k in ipairs({ "Shoulder", "UpperArm", "Forearm", "Hand", "Wep", "Thumb", "IndexF", "MiddleF", "RingF", "PinkyF", "Palm" }) do
        if n:find(k, 3, true) then return true end
    end
    return false
end
-- opcoes da v77 (ficam em coop/troca_opcoes.json): braco igual ao do Leon e quanto abrir os bracos por personagem
local troca_op = { braco_leon = true, abrir = { krauser = 8 } }
pcall(function()
    local a = json.load_file("coop/troca_opcoes.json")
    if type(a) == "table" then
        if a.braco_leon ~= nil then troca_op.braco_leon = a.braco_leon and true or false end
        if type(a.abrir) == "table" then troca_op.abrir = a.abrir end
        if a.apoio ~= nil then troca_op.apoio = a.apoio and true or false end
    end
end)
local function salvar_troca_op() pcall(json.dump_file, "coop/troca_opcoes.json", troca_op) end
-- quaternion {x,y,z,w}: a * b
local function qm(a, b)
    return { a[4] * b[1] + a[1] * b[4] + a[2] * b[3] - a[3] * b[2],
        a[4] * b[2] - a[1] * b[3] + a[2] * b[4] + a[3] * b[1],
        a[4] * b[3] + a[1] * b[2] - a[2] * b[1] + a[3] * b[4],
        a[4] * b[4] - a[1] * b[1] - a[2] * b[2] - a[3] * b[3] }
end
local function qc(a) return { -a[1], -a[2], -a[3], a[4] } end
-- rotacao de cada junta em relacao ao corpo inteiro (sobe pelos pais), na pose em que esta agora
local function modelo(juntas)
    local loc, pai = {}, {}
    for _, j in ipairs(juntas) do
        local n = j:call("get_Name")
        local q = j:call("get_LocalRotation")
        loc[n] = { q.x, q.y, q.z, q.w }
        local pj = j:call("get_Parent")
        pai[n] = pj and pj:call("get_Name") or nil
    end
    local mod = {}
    local function m(n, d)
        if mod[n] then return mod[n] end
        local pn = pai[n]
        local r = (pn and loc[pn] and d < 80) and qm(m(pn, d + 1), loc[n]) or loc[n]
        mod[n] = r
        return r
    end
    for n in pairs(loc) do m(n, 0) end
    return mod, pai
end

local function achar_quadril_ref(tr_leon)
    if leon_quadril_ref then return end
    pcall(function()
        cada_filho(tr_leon, function(go)
            if go:call("get_Name") == "body" and not leon_quadril_ref then
                local p = caminho_malha(go)
                if p and p:find("/ch/cha0/", 1, true) then leon_quadril_ref = p end
            end
        end)
    end)
end
local function mapear(tr_leon)
    if not corpo_novo or corpo_novo.pares then return end
    local fj = tr_leon:call("get_Joints"); local dj = corpo_novo.tr:call("get_Joints")
    if not fj or not dj then return end
    local dn = {}
    for _, j in ipairs(dj:get_elements()) do dn[j:call("get_Name")] = j end
    if not next(dn) then return end
    local pares, por_indice, por_nome = {}, {}, {}
    for i, j in ipairs(fj:get_elements()) do
        local n = j:call("get_Name")
        local d = dn[n]
        if d then
            local p = d:call("get_LocalPosition")
            local q = d:call("get_LocalRotation")
            local par = { j, d, n == "Hip", { p.x, p.y, p.z }, { q.x, q.y, q.z, q.w }, n }
            pares[#pares + 1] = par
            por_indice[i] = par
            por_nome[n] = par
        end
    end
    corpo_novo.pares, corpo_novo.por_indice, corpo_novo.por_nome = pares, por_indice, por_nome
    -- pose de fabrica do corpo novo (ainda parado), para comparar com a do Leon
    local okm, e = pcall(function() corpo_novo.mod_novo, corpo_novo.pai_novo = modelo(dj:get_elements()) end)
    if not okm then L("modelo do corpo novo falhou: " .. tostring(e)) end
    -- altura do quadril do Leon parado: a malha do corpo do Leon na pose de fabrica
    achar_quadril_ref(tr_leon)
    L("juntas ligadas: " .. #pares)
end

-- escala do quadril: corpo novo / Leon (os dois na pose de fabrica)
local escala = nil
local ref_go = nil
local function calcular_escala(pasta, tr_leon)
    if escala or not corpo_novo or not corpo_novo.pares then return end
    local hip_novo = nil
    for _, p in ipairs(corpo_novo.pares) do if p[3] then hip_novo = p[4] end end
    if not hip_novo then escala = 1; return end
    -- v94: logo depois de carregar, o corpo do Leon as vezes ainda nao tem malha: a conta falhava e o personagem ficava sem o
    -- ajuste dos bracos e da altura ate trocar de novo. Agora procura de novo por ate uns 10 s
    if not ref_go and not leon_quadril_ref then
        achar_quadril_ref(tr_leon)
        corpo_novo.sem_ref = (corpo_novo.sem_ref or 0) + 1
        if not leon_quadril_ref and corpo_novo.sem_ref < 60 then return end
    end
    if not ref_go and leon_quadril_ref then
        pcall(function()
            local go = mk_fld:call(nil, "coop_troca_ref", pasta):add_ref()
            go:call(".ctor")
            go:call("set_DrawSelf", false)
            local m = go:call("createComponent(System.Type)", sdk.typeof("via.render.Mesh")):add_ref()
            m:call(".ctor()")
            m:call("setMesh", recurso(leon_quadril_ref, "via.render.MeshResource"))
            ref_go = go
        end)
        return
    end
    local y = nil
    local mod_leon = nil
    local okm, e = pcall(function()
        local js = ref_go:call("get_Transform"):call("get_Joints"):get_elements()
        for _, j in ipairs(js) do
            if j:call("get_Name") == "Hip" then y = j:call("get_LocalPosition").y end
        end
        mod_leon = modelo(js)
    end)
    if not okm then L("modelo do Leon falhou: " .. tostring(e)) end
    -- diferenca de giro de fabrica em cada junta: O = Leon^-1 * novo (no espaco do corpo)
    -- no jogo: novo_local = O_pai^-1 * leon_local * O  (assim a mao do personagem novo aponta como a do Leon)
    local mn, pai = corpo_novo.mod_novo, corpo_novo.pai_novo
    local n_bind, maior, maior_n = 0, 0, "-"
    if mod_leon and mn then
        local O = {}
        for n, a in pairs(mn) do if mod_leon[n] then O[n] = qm(qc(mod_leon[n]), a) end end
        for _, p in ipairs(corpo_novo.pares) do
            local o = O[p[6]]
            if o then
                p[7] = o
                p[8] = (pai[p[6]] and O[pai[p[6]]]) or { 0, 0, 0, 1 }
                -- v77: braco e mao copiam o giro do Leon direto (sem a pose de fabrica do personagem), senao a
                -- mao fica virada diferente da do Leon e a arma nao encaixa; e o Krauser fica de bracos colados
                p[9] = e_do_braco(p[6])
                p[10] = pai[p[6]] and e_do_braco(pai[p[6]]) or false
                n_bind = n_bind + 1
                local ang = 2 * math.deg(math.acos(math.min(1, math.abs(o[4]))))
                if ang > maior then maior, maior_n = ang, p[6] end
            end
        end
    end
    L(string.format("juntas com giro convertido: %d (maior diferenca %.0f graus em %s)", n_bind, maior, maior_n))
    if y and y > 0.1 then escala = hip_novo[2] / y else escala = 1 end
    L(string.format("escala do quadril %.3f (novo %.3f / Leon %s)", escala, hip_novo[2], tostring(y)))
end

-- gira o vetor v pelo inverso do quaternion q (passa do mundo para o espaco da junta)
local function girar_inverso(q, vx, vy, vz)
    local qx, qy, qz, qw = -q.x, -q.y, -q.z, q.w
    local tx, ty, tz = 2 * (qy * vz - qz * vy), 2 * (qz * vx - qx * vz), 2 * (qx * vy - qy * vx)
    return vx + qw * tx + (qy * tz - qz * ty), vy + qw * ty + (qz * tx - qx * tz), vz + qw * tz + (qx * ty - qy * tx)
end

-- armas, granadas e acessorios do Leon ficam presos nas juntas DELE (mais altas/largas).
-- Aqui cada um anda a diferenca entre a junta do Leon e a mesma junta do corpo novo.
local itens_base = {}   -- endereco do item -> { x, y, z } posicao local original (que o jogo usa)
local estado_sujo = false
salvar_estado = function() estado_sujo = true end
local function gravar_estado()
    estado_sujo = false
    local esc, it = {}, {}
    for _, n in pairs(escondidas) do esc[#esc + 1] = n end
    for _, b in pairs(itens_base) do
        if b.nome and b.visto then it[b.nome] = { b.x, b.y, b.z, b.r and b.r[1], b.r and b.r[2], b.r and b.r[3], b.r and b.r[4] } end
    end
    pcall(json.dump_file, "coop/troca_estado.json", { esc = esc, itens = it })
end
-- desfaz o que ficou de antes de reiniciar os scripts (pelo nome, so no corpo do Leon de agora)
local function restaurar_pendente(tr)
    local esc = {}
    for _, n in ipairs(pendente.esc or {}) do esc[n] = true end
    local it = pendente.itens or {}
    local n_esc, n_it = 0, 0
    cada_filho(tr, function(go)
        local nome = go:call("get_Name") or ""
        if esc[nome] and not go:call("get_DrawSelf") then
            local p = caminho_malha(go)
            if p and (p:find("/Character/ch/cha0/", 1, true) or e_acessorio(p)) then go:call("set_DrawSelf", true); n_esc = n_esc + 1 end
        end
        local b = it[nome]
        if b then
            local t = go:call("get_Transform")
            local lp = t:call("get_LocalPosition")
            lp.x, lp.y, lp.z = b[1], b[2], b[3]
            t:call("set_LocalPosition", lp)
            if b[7] then
                local lr = t:call("get_LocalRotation")
                lr.x, lr.y, lr.z, lr.w = b[4], b[5], b[6], b[7]
                t:call("set_LocalRotation", lr)
            end
            n_it = n_it + 1
        end
    end)
    L("desfeito o que ficou de antes: " .. n_esc .. " pecas do Leon, " .. n_it .. " itens")
    pendente = nil
    escondidas, itens_base = {}, {}
    salvar_estado()
end
MAO_DO_ENCAIXE = { R_Wep = "R_Hand", L_Wep = "L_Hand" }
-- v77: ajuste fino da arma na mao, por personagem (em cm, nos eixos da mao). A mao de cada um tem outro
-- tamanho que a do Leon, entao a arma pode ficar um pouco fora do cabo. Fica em coop/troca_ajuste.json.
local ajuste_mao = {}
pcall(function() local a = json.load_file("coop/troca_ajuste.json"); if type(a) == "table" then ajuste_mao = a end end)
local function ajuste_de(id)
    local a = ajuste_mao[id]
    if type(a) ~= "table" then return 0, 0, 0 end
    return (tonumber(a[1]) or 0) / 100, (tonumber(a[2]) or 0) / 100, (tonumber(a[3]) or 0) / 100
end
-- v82: quanto a arma da mao direita foi tirada do lugar do jogo no ultimo quadro (nos eixos do R_Wep do Leon)
local andou = { 0, 0, 0 }
-- v83: encaixe certo da arma, lido da tabela do proprio jogo (chainsaw.EquipmentManager). Antes o lugar original era
-- lido da arma na primeira vez que ela aparecia; se ela ja estava deslocada por nos (arma escondida e mostrada de
-- novo, scripts reiniciados, exe novo), o deslocamento entrava duas vezes e a arma ficava ate 9 cm acima da mao.
local function encaixe_do_jogo(go, pj)
    local ok, x, y, z = pcall(function()
        local id = tonumber((go:call("get_Name") or ""):match("^wp(%d%d%d%d)$"))
        local em = id and sdk.get_managed_singleton("chainsaw.EquipmentManager")
        if not em then return nil end
        -- peca instalada na arma (coronha, por exemplo) pode ter encaixe proprio
        local okc, c = pcall(function()
            local arma = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.Gun"))
            return arma and sdk.get_managed_singleton("chainsaw.WeaponCustomManager"):call("getEquipParam", arma)
        end)
        if okc and c and c:get_field("ParentJointName") == pj then
            local v = c:get_field("LocalPosition")
            return v.x, v.y, v.z
        end
        for _, m in ipairs({ "getWeaponEquipParam", "getWeaponStorageParam" }) do -- na mao; guardada no corpo
            local okp, p = pcall(em.call, em, m, id, LEON_KIND)
            if okp and p and p:get_field("ParentJointName") == pj then
                local v = p:get_field("LocalPosition")
                return v.x, v.y, v.z
            end
        end
    end)
    if ok and x then return x, y, z end
end
-- v83: o valor que apareceu na arma e um que NOS pusemos ha pouco (o jogo so devolveu uma copia)? Entao nao e o original
local function foi_nosso(b, lp)
    for _, v in ipairs(b.postos or {}) do
        if math.abs(v[1] - lp.x) + math.abs(v[2] - lp.y) + math.abs(v[3] - lp.z) < 0.0003 then return true end
    end
    return false
end
local function ajustar_itens(tr_leon, na_luneta)
    local agora = { 0, 0, 0 }
    local minhas = enderecos_criadas()
    local vistos = {}
    -- v77: olhando pela luneta (camera colada na mao do Leon) a arma fica EXATAMENTE onde o jogo pos,
    -- senao o tubo da luneta sai do centro e tampa a visao
    -- v81: quem mede e a copiar_pose (as maos usam a mesma resposta, no mesmo quadro)
    cada_filho(tr_leon, function(go)
        local a = go:get_address()
        if minhas[a] then return end
        if not go:call("get_DrawSelf") then
            -- v83: escondida: continua lembrando o lugar original (esquecer fazia ler o lugar ja deslocado depois)
            local g = itens_base[a]
            if g then vistos[a] = true; g.visto = false end
            return
        end
        local t = go:call("get_Transform")
        if t:call("get_SameJointsConstraint") then return end
        local pj = t:call("get_ParentJoint")
        local par = pj and pj ~= "" and corpo_novo.por_nome[pj]
        if not par then return end
        -- arma na mao: o encaixe (R_Wep) de cada personagem nao serve de guia; a MAO sim
        local ref = (MAO_DO_ENCAIXE[pj] and corpo_novo.por_nome[MAO_DO_ENCAIXE[pj]]) or par
        vistos[a] = true
        local lp = t:call("get_LocalPosition")
        local lr = t:call("get_LocalRotation")
        local b = itens_base[a]
        -- primeira vez, ou o proprio jogo mexeu no item (valor diferente do que pusemos): guarda de novo
        -- v75: posicao e giro conferidos SEPARADOS. Ao mirar com luneta o jogo mexe so no giro da arma; antes
        -- isso fazia guardar tambem a posicao que nos tinhamos deslocado, e a cada mira a arma (e a visao da
        -- luneta) descia mais um pouco, ate trocar de arma.
        if not b or b.pj ~= pj then
            b = { x = lp.x, y = lp.y, z = lp.z, r = { lr.x, lr.y, lr.z, lr.w }, nome = go:call("get_Name"), pj = pj }
            local x, y, z = encaixe_do_jogo(go, pj)
            if x then b.x, b.y, b.z = x, y, z end
            itens_base[a] = b
            salvar_estado()
        else
            local mudou = false
            if math.abs(lp.x - b.px) + math.abs(lp.y - b.py) + math.abs(lp.z - b.pz) > 0.0005 and not (MAO_DO_ENCAIXE[pj] and foi_nosso(b, lp)) then
                b.x, b.y, b.z = lp.x, lp.y, lp.z; mudou = true
            end
            if math.abs(lr.x - b.prx) + math.abs(lr.y - b.pry) + math.abs(lr.z - b.prz) + math.abs(lr.w - b.prw) > 0.0005 then
                b.r = { lr.x, lr.y, lr.z, lr.w }; mudou = true
            end
            if mudou or not b.visto then salvar_estado() end
        end
        b.visto = true
        -- o item fica na junta NOVA do mesmo jeito que estava na do Leon (a mao/encaixe de cada personagem
        -- aponta um pouco diferente, entao o item gira junto com ela)
        -- a malha da mao nova esta virada igual a do Leon (o giro ja foi convertido), entao o item
        -- mantem o giro e so anda a distancia entre a mao do Leon e a mao nova
        local lw = par[1]:call("get_Rotation")
        local pl, pn = ref[1]:call("get_Position"), ref[2]:call("get_Position")
        local dx, dy, dz = girar_inverso(lw, pn.x - pl.x, pn.y - pl.y, pn.z - pl.z)
        lp.x, lp.y, lp.z = b.x + dx, b.y + dy, b.z + dz
        if na_luneta and MAO_DO_ENCAIXE[pj] then
            lp.x, lp.y, lp.z = b.x, b.y, b.z
        elseif MAO_DO_ENCAIXE[pj] and montado_para then
            local ax, ay, az = ajuste_de(montado_para)
            lp.x, lp.y, lp.z = lp.x + ax, lp.y + ay, lp.z + az
        end
        t:call("set_LocalPosition", lp)
        if pj == "R_Wep" then agora = { lp.x - b.x, lp.y - b.y, lp.z - b.z } end
        lr.x, lr.y, lr.z, lr.w = b.r[1], b.r[2], b.r[3], b.r[4]
        t:call("set_LocalRotation", lr)
        b.px, b.py, b.pz = lp.x, lp.y, lp.z
        if MAO_DO_ENCAIXE[pj] then -- os ultimos 3000 quadros
            b.postos = b.postos or {}
            b.vez = (b.vez or 0) % 3000 + 1
            b.postos[b.vez] = { lp.x, lp.y, lp.z }
        end
        b.prx, b.pry, b.prz, b.prw = lr.x, lr.y, lr.z, lr.w
    end)
    for a in pairs(itens_base) do if not vistos[a] then itens_base[a] = nil end end
    andou = agora
end
-- devolve os itens para o lugar original (quando volta para o Leon)
local function soltar_itens(tr_leon)
    if not next(itens_base) then return end
    cada_filho(tr_leon, function(go)
        local b = itens_base[go:get_address()]
        if b then
            local t = go:call("get_Transform")
            local lp = t:call("get_LocalPosition")
            lp.x, lp.y, lp.z = b.x, b.y, b.z
            t:call("set_LocalPosition", lp)
            if b.r then
                local lr = t:call("get_LocalRotation")
                lr.x, lr.y, lr.z, lr.w = b.r[1], b.r[2], b.r[3], b.r[4]
                t:call("set_LocalRotation", lr)
            end
        end
    end)
    itens_base = {}
    andou = { 0, 0, 0 }
    salvar_estado()
end

-- quaternions como 4 numeros: a * b
local function qmul(ax, ay, az, aw, bx, by, bz, bw)
    return aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz
end
-- passa o giro do Leon para o esqueleto novo: novo = O_pai^-1 * leon_agora * O (O = diferenca de fabrica)
-- (assim, se os ossos dos dois personagens apontam para lados diferentes na pose de fabrica, nao entorta)
local Q_ID = { 0, 0, 0, 1 }
local function rot_novo(p, q)
    local o, op = p[7], p[8]
    if not o then return q.x, q.y, q.z, q.w end
    if troca_op.braco_leon then
        if p[9] then o = Q_ID end
        if p[10] then op = Q_ID end
    end
    local ax, ay, az, aw = qmul(-op[1], -op[2], -op[3], op[4], q.x, q.y, q.z, q.w)
    return qmul(ax, ay, az, aw, o[1], o[2], o[3], o[4])
end

-- v77: abre os bracos para os lados (o Krauser e mais largo que o Leon e os bracos entravam no corpo).
-- Gira o braco em volta do eixo da frente do corpo, no sentido que leva o braco caido para fora.
local function rodar_v(q, x, y, z)
    local tx, ty, tz = 2 * (q[2] * z - q[3] * y), 2 * (q[3] * x - q[1] * z), 2 * (q[1] * y - q[2] * x)
    return x + q[4] * tx + (q[2] * tz - q[3] * ty), y + q[4] * ty + (q[3] * tx - q[1] * tz), z + q[4] * tz + (q[1] * ty - q[2] * tx)
end
local function abrir_bracos(graus, tr_leon)
    local pn = corpo_novo.por_nome
    local pr, pl = pn["R_UpperArm"], pn["L_UpperArm"]
    if not pr or not pl then return end
    local a = tr_leon:call("get_Rotation")
    local fx, fy, fz = rodar_v({ a.x, a.y, a.z, a.w }, 0, 0, 1)
    local cx, cy, cz = fz, 0, -fx -- frente x baixo: para onde o "baixo" anda ao girar em volta da frente
    local ppr, ppl = pr[1]:call("get_Position"), pl[1]:call("get_Position")
    for lado, p in ipairs({ pr, pl }) do
        local sx, sy, sz = ppr.x - ppl.x, ppr.y - ppl.y, ppr.z - ppl.z
        if lado == 2 then sx, sy, sz = -sx, -sy, -sz end
        local ang = math.rad(graus)
        if cx * sx + cy * sy + cz * sz < 0 then ang = -ang end
        local s, c = math.sin(ang / 2), math.cos(ang / 2)
        local R = { fx * s, fy * s, fz * s, c }
        local lw = p[1]:call("get_Rotation")
        local W = { lw.x, lw.y, lw.z, lw.w }
        if not (troca_op.braco_leon and p[9]) and p[7] then W = qm(W, p[7]) end
        local D = qm(qm(qc(W), R), W)
        p[11] = D
        local q = p[2]:call("get_LocalRotation")
        q.x, q.y, q.z, q.w = qmul(q.x, q.y, q.z, q.w, D[1], D[2], D[3], D[4])
        p[2]:call("set_LocalRotation", q)
    end
end

-- v78: contas de vetor e giro para dobrar os bracos (IK de 2 ossos). O braco de cada personagem tem outro tamanho
-- que o do Leon, entao copiando so o giro a mao fica fora da arma.
local function q_de(v) return { v.x, v.y, v.z, v.w } end
local function vsub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function vadd(a, b) return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
local function vlen(a) return math.sqrt(a[1] * a[1] + a[2] * a[2] + a[3] * a[3]) end
local function vnorm(a) local l = vlen(a); if l < 1e-6 then return { 0, 0, 0 }, 0 end return { a[1] / l, a[2] / l, a[3] / l }, l end
local function vdot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function vcross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function rv(q, v) local x, y, z = rodar_v(q, v[1], v[2], v[3]); return { x, y, z } end
local function eixo_ang(e, ang) local s = math.sin(ang / 2); return { e[1] * s, e[2] * s, e[3] * s, math.cos(ang / 2) } end
local function cl1(x) if x > 1 then return 1 elseif x < -1 then return -1 end return x end
-- v81: as duas maos. Antes (v78) so a mao de apoio era levada para a arma, contando que a mao direita do
-- personagem estava com ela. Mirando de perto (mira de ferro ou luneta, camera colada na arma) a arma fica no lugar
-- exato do jogo, que e a mao do LEON; as maos do Krauser ficavam uns 8 cm para o lado (bracos abertos 8 graus e corpo
-- maior) e a mao de apoio passava por baixo da arma e aparecia aberta do outro lado. Agora:
--  * mirando de perto: as DUAS maos vao para onde estao as maos do Leon, na arma;
--  * no resto: a mao direita fica virada igual a do Leon (abrir os bracos entortava o pulso em relacao a arma) e a
--    de apoio vai para a arma, contando o ajuste fino X/Y/Z do menu.
local JUNTAS_BRACO = { R = { "R_Shoulder", "R_UpperArm", "R_Forearm", "R_Hand" }, L = { "L_Shoulder", "L_UpperArm", "L_Forearm", "L_Hand" } }
local function limpar_apoio()
    local pn = corpo_novo and corpo_novo.por_nome
    if not pn then return end
    for _, l in pairs(JUNTAS_BRACO) do for _, n in ipairs(l) do if pn[n] then pn[n][12] = nil end end end
end
local function jpos(j) local v = j:call("get_Position"); return { v.x, v.y, v.z } end
local function jgiro(j) return q_de(j:call("get_Rotation")) end
local function por_giro(p, q4)
    local q = p[2]:call("get_LocalRotation")
    q.x, q.y, q.z, q.w = q4[1], q4[2], q4[3], q4[4]
    p[2]:call("set_LocalRotation", q)
    p[12] = q4 -- vai tambem para o parceiro (jr_novo)
end
-- gira a junta no mundo por R (em volta dela mesma)
local function girar_mundo(p, R)
    local W = jgiro(p[2])
    por_giro(p, qm(q_de(p[2]:call("get_LocalRotation")), qm(qm(qc(W), R), W)))
end
-- giro que a mao do personagem tem que ter para ficar igual a do Leon
local function giro_da_mao(p)
    local W = jgiro(p[1])
    if not troca_op.braco_leon and p[7] then W = qm(W, p[7]) end
    return W
end
local function virar_mao(p, pai, W) por_giro(p, qm(qc(jgiro(pai[2])), W)) end
-- leva a mao ate T (mundo) dobrando ombro/cotovelo; W = giro final da mao no mundo
local function levar_mao(lado, T, W)
    local pn, l = corpo_novo.por_nome, JUNTAS_BRACO[lado]
    local ps, pu, pf, ph = pn[l[1]], pn[l[2]], pn[l[3]], pn[l[4]]
    local A, B, C = jpos(pu[2]), jpos(pf[2]), jpos(ph[2])
    local lab, lcb = vlen(vsub(B, A)), vlen(vsub(C, B))
    if lab < 0.01 or lcb < 0.01 then return end
    -- braco curto demais para chegar (Ada, Ashley): o ombro vai um pouco para frente, ate 20 graus
    local falta = vlen(vsub(T, A)) - (lab + lcb - 0.005)
    if falta > 0 then
        local Sx = jpos(ps[2])
        local u, lu = vnorm(vsub(A, Sx))
        local v = vnorm(vsub(T, Sx))
        local ex, lx = vnorm(vcross(u, v))
        if lx > 1e-5 and lu > 0.02 then
            girar_mundo(ps, eixo_ang(ex, math.min(math.acos(cl1(vdot(u, v))), math.rad(20), falta / lu)))
            A, B, C = jpos(pu[2]), jpos(pf[2]), jpos(ph[2])
        end
    end
    local lat = math.max(0.02, math.min(vlen(vsub(T, A)), lab + lcb - 0.002))
    local nca, nba = vnorm(vsub(C, A)), vnorm(vsub(B, A))
    local e0, l0 = vnorm(vcross(vsub(C, A), vsub(B, A)))
    if l0 >= 1e-5 then -- (braco esticado reto nao tem plano para dobrar: so aponta)
        local nab, ncb = vnorm(vsub(A, B)), vnorm(vsub(C, B))
        local a0, b0 = math.acos(cl1(vdot(nca, nba))), math.acos(cl1(vdot(nab, ncb)))
        local a1 = math.acos(cl1((lcb * lcb - lab * lab - lat * lat) / (-2 * lab * lat)))
        local b1 = math.acos(cl1((lat * lat - lab * lab - lcb * lcb) / (-2 * lab * lcb)))
        girar_mundo(pf, eixo_ang(e0, b1 - b0)) -- o cotovelo primeiro: o eixo e0 e do braco como esta agora
        girar_mundo(pu, eixo_ang(e0, a1 - a0))
    end
    -- aponta o braco dobrado para o alvo
    A, C = jpos(pu[2]), jpos(ph[2])
    local n1, n2 = vnorm(vsub(C, A)), vnorm(vsub(T, A))
    local e1, l1 = vnorm(vcross(n1, n2))
    if l1 > 1e-6 then girar_mundo(pu, eixo_ang(e1, math.acos(cl1(vdot(n1, n2))))) end
    virar_mao(ph, pf, W)
end
local perto = false   -- camera colada na arma (mira de ferro ou luneta)
local function camera_perto()
    local ok = pcall(function()
        local mao = corpo_novo.por_nome["R_Hand"]
        local cp = sdk.get_primary_camera():call("get_GameObject"):call("get_Transform"):call("get_Position")
        local hp = mao[1]:call("get_Position")
        local dx, dy, dz = cp.x - hp.x, cp.y - hp.y, cp.z - hp.z
        local lim = perto and 0.52 or 0.45 -- folga para nao ficar trocando no limite
        perto = dx * dx + dy * dy + dz * dz < lim * lim
    end)
    if not ok then perto = false end
    return perto
end
-- v82: quanto a mao esquerda do Leon esta PRESA na arma agora (0 a 1). Mirando, o proprio jogo leva a mao esquerda
-- dele ate a arma (chainsaw.PlayerBodyWeaponArmFitDriver). Como a arma ja estava deslocada para a mao do personagem
-- novo, a mao do Leon vinha junto, e somar o deslocamento de novo deixava a mao de apoio uns 7 cm fora da arma.
local TIPO_CORPO = nil
local function preso_na_arma(corpo)
    local ok, w = pcall(function()
        TIPO_CORPO = TIPO_CORPO or sdk.typeof("chainsaw.PlayerBodyUpdater")
        local dr = corpo:call("getComponent(System.Type)", TIPO_CORPO):call("get_WeaponArmFitDriver")
        local tipo, taxa = dr:get_field("correctionType"), dr:call("get_correctionRate")
        local v = 0
        if tipo == 0 or tipo == 1 then v = taxa       -- indo para a arma (0) ou encostando no cenario (1)
        elseif tipo == 2 then v = 1 - taxa end         -- voltando para a animacao
        return math.max(0, math.min(1, v * dr:call("get_armFit"):call("get_CurrentBlendRate")))
    end)
    return ok and w or 0
end
-- v90: personagem bem mais baixo (Salazar). Mirando de perto (mira de ferro ou luneta) a arma fica na altura do Leon e os
-- bracos dele nao chegam la. So na sua tela, e so enquanto mira de perto: o corpo sobe o minimo para as duas maos
-- alcancarem a arma, e a cabeca e o cabelo somem para nao tampar a camera. O parceiro continua vendo ele no chao.
local function subir_ate_a_arma(corpo)
    local pn, d, lados = corpo_novo.por_nome, { 0, 0, 0 }, {}
    for _, l in pairs(JUNTAS_BRACO) do
        local A, B, C = jpos(pn[l[2]][2]), jpos(pn[l[3]][2]), jpos(pn[l[4]][2])
        lados[#lados + 1] = { A = A, T = jpos(pn[l[4]][1]), r = vlen(vsub(B, A)) + vlen(vsub(C, B)) - 0.006 }
    end
    for _ = 1, 40 do
        local mexeu = false
        for _, x in ipairs(lados) do
            local v = vsub(x.T, vadd(x.A, d))
            local n = vlen(v)
            if n > x.r + 0.0005 then
                local f = 1 - x.r / n
                d = { d[1] + v[1] * f, d[2] + v[2] * f, d[3] + v[3] * f }
                mexeu = true
            end
        end
        if not mexeu then break end
    end
    if vlen(d) < 0.001 or vlen(d) > 0.8 then return end
    local x, y, z = girar_inverso(corpo:call("get_Transform"):call("get_Rotation"), d[1], d[2], d[3])
    local lp = corpo_novo.tr:call("get_LocalPosition") -- a copiar_pose zera de novo no comeco de cada quadro
    lp.x, lp.y, lp.z = x, y, z
    corpo_novo.tr:call("set_LocalPosition", lp)
end
local function esconder_cabeca(sim)
    for _, c in ipairs(criadas) do
        if (c.n == "head" or c.n == "hair") and (c.oculta or false) ~= sim then
            if pcall(function() c.mesh:call("get_GameObject"):call("set_DrawSelf", not sim) end) then c.oculta = sim end
        end
    end
end
local function maos_na_arma(abriu, corpo)
    local pn = corpo_novo.por_nome
    limpar_apoio()
    local baixinho = montado_para and POR_ID[montado_para].baixinho
    if baixinho then esconder_cabeca(perto and not (coop_caido and coop_caido()) and troca_v.ok) end
    if coop_caido and coop_caido() then return end
    for _, l in pairs(JUNTAS_BRACO) do for _, n in ipairs(l) do if not pn[n] then return end end end
    local rh, lh = pn["R_Hand"], pn["L_Hand"]
    if perto then
        if baixinho then subir_ate_a_arma(corpo) end
        levar_mao("R", jpos(rh[1]), giro_da_mao(rh))
    elseif abriu then
        virar_mao(rh, pn["R_Forearm"], giro_da_mao(rh))
    end
    if troca_op.apoio == false then return end
    -- a de apoio, so quando o Leon esta com as duas maos juntas (segurando a arma com as duas)
    local ll, lr = jpos(lh[1]), jpos(rh[1])
    local dist = vlen(vsub(ll, lr))
    local preso = preso_na_arma(corpo)
    local peso = math.max(preso, math.min(1, (0.7 - dist) / 0.2))
    if peso <= 0 then return end
    local T = vadd(ll, vsub(jpos(rh[2]), lr)) -- a arma andou o mesmo que a mao direita
    if not perto and coop_troca_mover_itens ~= false and pn["R_Wep"] and montado_para then
        local ax, ay, az = ajuste_de(montado_para)
        if ax ~= 0 or ay ~= 0 or az ~= 0 then T = vadd(T, rv(jgiro(pn["R_Wep"][1]), { ax, ay, az })) end
    end
    -- v82: o jogo ja levou a mao do Leon junto com a arma deslocada: desconta
    if preso > 0 and pn["R_Wep"] then T = vsub(T, rv(jgiro(pn["R_Wep"][1]), { andou[1] * preso, andou[2] * preso, andou[3] * preso })) end
    local C = jpos(lh[2])
    T = { C[1] + (T[1] - C[1]) * peso, C[2] + (T[2] - C[2]) * peso, C[3] + (T[3] - C[3]) * peso }
    levar_mao("L", T, giro_da_mao(lh))
end

-- todo quadro, depois da animacao: o corpo novo copia so a ROTACAO das juntas do Leon
local function copiar_pose(com_itens)
    if not corpo_novo or not corpo_novo.pares then return end
    pcall(function()
        -- confere que o Leon ainda e o mesmo (nunca mexe em objeto que pode ter sido apagado)
        local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
        local corpo = cm:call("getPlayerContextRef"):call("get_BodyGameObject")
        if not corpo or corpo:get_address() ~= corpo_end then return end
        -- v98: o corpo novo ja foi embora (a area ou a cena trocou): nao mexe nele. So vale depois de ter visto ele vivo
        local vivo = corpo_novo.tr:read_qword(0x10) ~= 0
        if corpo_novo.viu_vivo and not vivo then return end
        corpo_novo.viu_vivo = vivo
        local k = escala or 1
        -- o corpo novo fica sempre alinhado com o corpo do Leon (sem giro nem deslocamento proprio)
        local tn = corpo_novo.tr
        local lr = tn:call("get_LocalRotation")
        if math.abs(lr.w) < 0.99999 then
            lr.x, lr.y, lr.z, lr.w = 0, 0, 0, 1
            tn:call("set_LocalRotation", lr)
        end
        local lp0 = tn:call("get_LocalPosition")
        if math.abs(lp0.x) + math.abs(lp0.y) + math.abs(lp0.z) > 0.0001 then
            lp0.x, lp0.y, lp0.z = 0, 0, 0
            tn:call("set_LocalPosition", lp0)
        end
        for _, p in ipairs(corpo_novo.pares) do
            local q = p[1]:call("get_LocalRotation")
            q.x, q.y, q.z, q.w = rot_novo(p, q)
            p[2]:call("set_LocalRotation", q)
            if p[3] then
                local v = p[1]:call("get_LocalPosition")
                v.x, v.y, v.z = v.x * k, v.y * k, v.z * k
                p[2]:call("set_LocalPosition", v)
            end
        end
        local ab = montado_para and tonumber(troca_op.abrir[montado_para]) or 0
        local abriu = math.abs(ab) > 0.05
        camera_perto()
        if abriu then
            pcall(abrir_bracos, ab, corpo:call("get_Transform"))
        else
            local pn = corpo_novo.por_nome
            if pn["R_UpperArm"] then pn["R_UpperArm"][11] = nil end
            if pn["L_UpperArm"] then pn["L_UpperArm"][11] = nil end
        end
        local okm, em = pcall(maos_na_arma, abriu, corpo)
        if not okm then
            limpar_apoio()
            if not erro_maos then erro_maos = true; L("maos na arma falhou: " .. tostring(em)) end
        end
        -- armas so no fim do quadro, quando as juntas do corpo novo ja estao no lugar (senao ficam atrasadas)
        if com_itens and coop_troca_mover_itens ~= false then ajustar_itens(corpo:call("get_Transform"), perto) end
    end)
end
re.on_pre_application_entry("LateUpdateBehavior", function() copiar_pose(false) end)
re.on_pre_application_entry("PrepareRendering", function() copiar_pose(true) end)

-- para o parceiro: troca as posicoes das juntas do pacote pelas do corpo novo (mesma ordem das juntas do Leon)
local function r3(v) return math.floor(v * 1000 + 0.5) / 1000 end
local function jp_novo()
    local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
    local tr = cm:call("getPlayerContextRef"):call("get_BodyGameObject"):call("get_Transform")
    local jp = {}
    local k = escala or 1
    for i, j in ipairs(tr:call("get_Joints"):get_elements()) do
        local par = corpo_novo and corpo_novo.por_indice and corpo_novo.por_indice[i]
        local x, y, z
        if par and not par[3] then
            x, y, z = par[4][1], par[4][2], par[4][3]
        else
            local v = j:call("get_LocalPosition")
            x, y, z = v.x, v.y, v.z
            if par then x, y, z = x * k, y * k, z * k end
        end
        jp[#jp + 1] = r3(x); jp[#jp + 1] = r3(y); jp[#jp + 1] = r3(z)
    end
    return jp
end

local function jr_novo()
    local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
    local tr = cm:call("getPlayerContextRef"):call("get_BodyGameObject"):call("get_Transform")
    local jr = {}
    for i, j in ipairs(tr:call("get_Joints"):get_elements()) do
        local par = corpo_novo and corpo_novo.por_indice and corpo_novo.por_indice[i]
        local q = j:call("get_LocalRotation")
        local x, y, z, w = q.x, q.y, q.z, q.w
        if par then
            x, y, z, w = rot_novo(par, q)
            local D = par[11]
            if D then x, y, z, w = qmul(x, y, z, w, D[1], D[2], D[3], D[4]) end
            local F = par[12] -- v78/v81: bracos dobrados para as maos irem para a arma
            if F then x, y, z, w = F[1], F[2], F[3], F[4] end
        end
        jr[#jr + 1] = r3(x); jr[#jr + 1] = r3(y); jr[#jr + 1] = r3(z); jr[#jr + 1] = r3(w)
    end
    return jr
end

-- a lista de pecas que vai para o parceiro: cabeca e cabelo novos ficam dentro do corpo novo,
-- entao entram aqui a mais (o posicao.lua so olha os filhos diretos do Leon)
local pv_original, meu_pv = nil, nil
meu_pv = function(tr)
    local l = pv_original(tr)
    if montado_para and not troca_v.ok then
        -- v84: enquanto o personagem novo carrega, o parceiro continua vendo o Leon (e nao uma peca que ainda nao existe)
        for i = #l, 1, -1 do if l[i].m and e_de_troca(l[i].m) then table.remove(l, i) end end
    elseif montado_para then
        -- o parceiro monta as armas nas juntas do boneco (que ja tem o tamanho certo): manda a posicao original
        local base_por_nome = {}
        for _, b in pairs(itens_base) do if b.nome and b.visto then base_por_nome[b.nome] = b end end
        for _, p in ipairs(l) do
            local b = not p.pai and not p.s and base_por_nome[p.n]
            if b and p.lp then p.lp = { b.x, b.y, b.z } end
        end
        for _, c in ipairs(criadas) do
            if c.n ~= "body" then
                l[#l + 1] = { n = c.n, m = c.m .. ".mesh", mt = c.mt, pe = c.pe, s = true, pj = "", lp = { 0, 0, 0 }, lr = { 0, 0, 0, 1 } }
            end
        end
    end
    return l
end

-- 1 s depois de montar, confere se a malha do corpo entrou de verdade; se nao, volta para o Leon.
-- So conta como falha o sinal de arquivo que nao existe (sem juntas e sem nivel de detalhe).
-- teste (so escreve no log): 2 s depois de montar, compara o giro de cada junta do Leon com a do corpo novo
local function ang_q(a, b)
    local d = math.abs(a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4])
    return 2 * math.deg(math.acos(math.min(1, d)))
end
local function qt(q) return { q.x, q.y, q.z, q.w } end
function diagnostico(tr_leon)
    if not corpo_novo or not corpo_novo.pares or not escala or corpo_novo.diag_feito then return end
    corpo_novo.diag_t = (corpo_novo.diag_t or 0) + 1
    if corpo_novo.diag_t < 12 then return end
    corpo_novo.diag_feito = true
    pcall(function()
        -- 1) jeito que o jogo junta os giros: mundo = pai * local (e1) ou local * pai (e2)?
        local e1, e2, n = 0, 0, 0
        local js = tr_leon:call("get_Joints"):get_elements()
        for _, j in ipairs(js) do
            local pj = j:call("get_Parent")
            if pj then
                local w, wp, l = qt(j:call("get_Rotation")), qt(pj:call("get_Rotation")), qt(j:call("get_LocalRotation"))
                e1 = e1 + ang_q(w, qm(wp, l)); e2 = e2 + ang_q(w, qm(l, wp)); n = n + 1
            end
        end
        L(string.format("diag ordem: %d juntas com pai, erro medio pai*local=%.1f local*pai=%.1f", n, n > 0 and e1 / n or -1, n > 0 and e2 / n or -1))
        -- 2) corpo novo segue o Leon? erro = giro mundo novo vs giro mundo Leon * O
        local lista = {}
        for _, p in ipairs(corpo_novo.pares) do
            local lw, nw = qt(p[1]:call("get_Rotation")), qt(p[2]:call("get_Rotation"))
            local o = p[7] or { 0, 0, 0, 1 }
            local lpos, npos = p[1]:call("get_Position"), p[2]:call("get_Position")
            local dist = math.sqrt((lpos.x - npos.x) ^ 2 + (lpos.y - npos.y) ^ 2 + (lpos.z - npos.z) ^ 2)
            lista[#lista + 1] = { p[6], ang_q(nw, qm(lw, o)), ang_q(nw, lw), dist, ang_q(o, { 0, 0, 0, 1 }) }
        end
        table.sort(lista, function(a, b) return a[2] > b[2] end)
        local t = {}
        for i = 1, math.min(10, #lista) do
            local x = lista[i]
            t[#t + 1] = string.format("%s err=%.0f semO=%.0f dist=%.3f O=%.0f", x[1], x[2], x[3], x[4], x[5])
        end
        L("diag juntas (" .. tostring(montado_para) .. "): " .. table.concat(t, " | "))
        -- 3) o que esta pendurado no Leon (para achar oculos e acessorios)
        local it = {}
        local minhas = enderecos_criadas()
        cada_filho(tr_leon, function(go)
            if minhas[go:get_address()] then return end
            local tt = go:call("get_Transform")
            local pm = caminho_malha(go) or "-"
            it[#it + 1] = string.format("%s[%s]{%s}%s%s", tostring(go:call("get_Name")), tostring(tt:call("get_ParentJoint")),
                pm:match("([^/]+)$") or pm, go:call("get_DrawSelf") and "" or "(oculto)", tt:call("get_SameJointsConstraint") and "(sj)" or "")
        end)
        L("diag itens: " .. table.concat(it, " | "))
    end)
end

-- v84: por que o personagem ficava invisivel na troca: na primeira vez o jogo ainda esta lendo o arquivo da malha. A peca
-- montada nessa hora fica presa: o nivel de detalhe aparece (LodCount 4), mas as juntas e a malha nunca (HasJoint e
-- MeshReady falsos). A v75 aceitava so o nivel de detalhe, escondia o Leon e nao sobrava ninguem na tela. Montar de novo
-- com o arquivo ja lido funciona na hora (era o que o Reset scripts fazia). Agora isso e automatico: monta de novo ate
-- TODAS as pecas ficarem prontas, e o Leon so some depois disso.
troca_v = { ok = false, tent = 0, em = 0, falta = 0, quedas = 0, queda_em = -1000, refazer = false }
local function malha_pronta(c)
    local okm, pronta = pcall(function() return c.mesh:call("get_MeshReady") end)
    local okj, tem_junta = pcall(function() return c.mesh:call("get_HasJoint") end)
    return okm and okj and pronta == true and tem_junta == true
end
local function corpo_pronto()
    for _, c in ipairs(criadas) do if c.n == "body" then return malha_pronta(c) end end
    return false
end
local function todas_prontas()
    if not corpo_pronto() then return false end
    for _, c in ipairs(criadas) do if not malha_pronta(c) then return false end end
    return true
end
local function remontar(tr, corpo, pasta)
    soltar_itens(tr)
    criadas, montado_para, corpo_novo, escala = {}, nil, nil, nil
    limpar_extras(tr) -- some com as pecas de antes (como o Reset scripts)
    montar(POR_ID[escolhido], corpo, pasta)
    -- v75: de um personagem para outro, o Leon aparece enquanto o novo carrega (nunca fica invisivel)
    mostrar_leon(tr)
    troca_v.ok, troca_v.em, troca_v.falta, troca_v.refazer = false, os.clock(), 0, false
end
local function desistir_da_troca()
    falhou[montado_para] = true
    msg, msg_cor = POR_ID[montado_para].nome .. (coop_tr and coop_tr(" não carregou neste jogo. Voltei para o Leon.", " didn't load in this game. Switched back to Leon.") or ""), 0xFF5A5AE6
    escolhido = "leon"
    conferido_leon = nil
end
-- v105: escolheu um personagem: desfaz tudo da troca de antes, como o Reset scripts do REFramework fazia, e so entao monta o novo
local troca_do_zero = false
local function zerar_troca(tr)
    troca_do_zero = false
    criadas = {}
    limpar_extras(tr)
    mostrar_leon(tr)
    soltar_itens(tr)
    falhou, montado_para, corpo_novo, ref_go, escala = {}, nil, nil, nil, nil
    corpo_end, pasta_end = nil, nil
end
local function apareceu()
    if not todas_prontas() then return false end
    troca_v.ok = true
    for _, c in ipairs(criadas) do L("conferir " .. c.n .. " " .. tostring(c.m) .. " -> " .. ler_malha(c.mesh)) end
    L(montado_para .. " apareceu, tentativa " .. (troca_v.tent + 1))
    return true
end
-- roda a cada 10 quadros com o personagem montado; volta true quando ele esta aparecendo (o Leon pode sumir)
local function conferir(tr, corpo, pasta)
    if troca_v.ok then
        -- depois da troca continua olhando: se o corpo novo sumir, o Leon volta e monta de novo
        local vivo = false
        cada_filho(tr, function(go) if corpo_novo and go:get_address() == corpo_novo.end_go then vivo = true end end)
        if vivo and pcall(function() if corpo_novo.mesh:call("get_HasJoint") == false then error("sem juntas") end end) then troca_v.falta = 0; return true end
        troca_v.falta = troca_v.falta + 1
        if troca_v.falta < 3 then return true end
        troca_v.quedas = os.clock() - troca_v.queda_em < 60 and troca_v.quedas + 1 or 1
        troca_v.queda_em = os.clock()
        L("o corpo de " .. tostring(montado_para) .. " sumiu (" .. troca_v.quedas .. "): montando de novo")
        if troca_v.quedas > 3 then desistir_da_troca(); return false end
        troca_v.tent = 0
        remontar(tr, corpo, pasta)
        return apareceu()
    end
    if apareceu() then return true end
    if os.clock() - troca_v.em < math.min((troca_v.tent + 1) / 3, 1) then return false end -- v95: pelo relogio (a 144 fps desistia em 4 s)
    if troca_v.tent < 10 then
        troca_v.tent = troca_v.tent + 1
        remontar(tr, corpo, pasta)
        return apareceu()
    end
    -- uns 9 s e 11 tentativas: com o corpo pronto, aceita sem a peca que faltou; sem o corpo, volta para o Leon
    for _, c in ipairs(criadas) do L("nao ficou pronta: " .. c.n .. " " .. tostring(c.m) .. " -> " .. ler_malha(c.mesh)) end
    if corpo_pronto() then troca_v.ok = true; return true end
    desistir_da_troca()
    return false
end

function coop_troca_escolher(id)
    if not POR_ID[id] then return end
    escolhido = id
    msg = nil
    falhou[id] = nil -- v75: clicar de novo tenta de novo (antes ficava marcado com (x) ate dar Reset scripts)
    -- v84: toda escolha zera a troca e monta do zero, mesmo clicando no mesmo personagem
    troca_v.refazer, troca_v.tent, troca_v.quedas = true, 0, 0
    conferido_leon = nil
    pcall(json.dump_file, "coop/troca.json", { id = id })
    troca_do_zero = true
    if coop_reset_pela_troca then coop_reset_pela_troca() end
end
-- v105: o personagem escolhido ja esta na tela (ou desistiu e voltou para o Leon)?
function coop_troca_pronta()
    if not jogador_leon then return true end
    if troca_do_zero then return false end
    if escolhido == "leon" or falhou[escolhido] then return montado_para == nil end
    return montado_para == escolhido and troca_v.ok == true and not troca_v.refazer
end
function coop_troca_atual() return POR_ID[escolhido].nome end

local pc_dele = nil
-- o parceiro recebe o nome do personagem para a placa
coop_extras = coop_extras or {}
coop_extras.pc = function()
    if not jogador_leon and jogador_nome then return jogador_nome end -- v72: na parte da Ashley a placa diz Ashley
    return POR_ID[escolhido].nome
end

re.on_frame(function()
    frame = frame + 1
    if estado_sujo and frame % 30 == 0 then gravar_estado() end
    if frame % 10 ~= 0 then return end
    local ok, e = pcall(function()
        -- placa: personagem do parceiro
        if frame % 30 == 0 then
            local r = coop_ler_remoto and coop_ler_remoto()
            -- v105: o parceiro trocou de personagem: o boneco dele esquece as pecas que nao tinham carregado
            if r and type(r.pc) == "string" and r.pc ~= pc_dele then
                if pc_dele and coop_boneco_trocou then coop_boneco_trocou() end
                pc_dele = r.pc
            end
            if r and type(r.pc) == "string" and #r.pc > 0 then coop_placa_personagem = r.pc:sub(1, 12) else coop_placa_personagem = "Leon" end
        end
        local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
        local ctx = cm and cm:call("getPlayerContextRef")
        local corpo = ctx and ctx:call("get_BodyGameObject")
        if not corpo then return end
        local pasta = corpo:call("get_Folder")
        local tr = corpo:call("get_Transform")
        local ce, pe = corpo:get_address(), pasta and pasta:get_address()
        -- v72: outro personagem do jogo (parte da Ashley): a troca fica parada e nao mexe nas pecas dele
        local kind = nil
        pcall(function() kind = ctx:call("get_KindID") end)
        jogador_leon = (kind == nil or kind == LEON_KIND)
        jogador_nome = NOME_DO_JOGADOR[kind]
        if not jogador_leon then
            if ce ~= corpo_end or pe ~= pasta_end then
                criadas, montado_para, corpo_novo, ref_go, escala = {}, nil, nil, nil, nil
                corpo_end, pasta_end = ce, pe
            end
            coop_extras.jp, coop_extras.jr = nil, nil
            devolver_pecas_do_jogo(tr)
            return
        end
        if pendente then
            limpar_extras(tr)
            restaurar_pendente(tr)
        end
        if troca_do_zero then zerar_troca(tr) end
        if ce ~= corpo_end then escondidas, itens_base = {}, {}; salvar_estado() end
        if ce ~= corpo_end or pe ~= pasta_end then
            -- corpo novo ou area nova: esquece o que foi criado (sem mexer) e monta de novo
            criadas, montado_para, corpo_novo, ref_go, escala = {}, nil, nil, nil, nil
            corpo_end, pasta_end = ce, pe
        end
        -- liga a lista de pecas a mais e as juntas do corpo novo no pacote do parceiro
        if pecas_visiveis and pecas_visiveis ~= meu_pv then pv_original = pecas_visiveis; pecas_visiveis = meu_pv end
        local pronto = montado_para and troca_v.ok and corpo_novo and corpo_novo.pares and escala
        coop_extras.jp = pronto and jp_novo or nil
        coop_extras.jr = pronto and jr_novo or nil
        if escolhido == "leon" or falhou[escolhido] then
            criadas, montado_para, corpo_novo = {}, nil, nil
            limpar_extras(tr)
            mostrar_leon(tr)
            soltar_itens(tr)
            if escolhido == "leon" then garantir_leon_visivel(tr, ce) end
            return
        end
        if montado_para ~= escolhido or troca_v.refazer then
            troca_v.tent = 0
            remontar(tr, corpo, pasta)
        end
        limpar_extras(tr)
        local aparecendo = conferir(tr, corpo, pasta)
        if coop_troca_mover_itens == false then soltar_itens(tr) end
        -- v75: o Leon so some quando o corpo novo ja apareceu (antes sumia na hora e ficava invisivel enquanto carregava)
        if aparecendo then esconder_leon(tr) end
        mapear(tr)
        calcular_escala(pasta, tr)
    end)
    if not ok then L("erro: " .. tostring(e)) end
end)

-- desenhado dentro do F10 > Voce (o coop_menu.lua chama e passa as pecas do menu em U)
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local ajustes_abertos = false
function coop_troca_menu(U)
    U.cartao("troca", TR("Seu personagem", "Your character"), function()
        if not jogador_leon then
            U.info(TR("Você não está com o Leon agora. A troca volta sozinha quando o Leon voltar.",
                "You are not playing as Leon right now. The swap comes back with Leon."), U.AMARELO)
        end
        local l = {}
        for i, p in ipairs(PERS) do l[i] = { p.id, p.nome .. (falhou[p.id] and " (x)" or ""), escolhido == p.id and "marcado" or nil } end
        local c = U.botoes(l, 3, 38)
        if c then coop_troca_escolher(c) end
        U.info(TR("Só a aparência muda. Você se mexe como o Leon.", "Only the look changes. You still move like Leon."))
        if msg then U.info(msg, U.VERMELHO) end
        if not montado_para then return end
        if U.botoes({ { "abrir_aj", ajustes_abertos and TR("Esconder os ajustes da arma", "Hide weapon adjustments") or TR("Ajustar a arma e os braços", "Adjust weapon and arms") } }, 1, 30) then
            ajustes_abertos = not ajustes_abertos
        end
    end)
    if not (montado_para and ajustes_abertos) then return end
    U.cartao("troca_aj", TR("Arma e braços: ", "Weapon and arms: ") .. POR_ID[montado_para].nome, function()
        local m, v = U.chave("apoio", TR("Mão de apoio segura a arma", "Support hand holds the weapon"), TR("Nas armas de duas mãos.", "On two-handed weapons."), troca_op.apoio ~= false)
        if m then troca_op.apoio = v; salvar_troca_op() end
        m, v = U.chave("bracoleon", TR("Braços na pose do Leon", "Arms in Leon's pose"), TR("Deixa a arma encaixar na mão.", "Makes the weapon fit the hand."), troca_op.braco_leon)
        if m then troca_op.braco_leon = v; salvar_troca_op() end
        m, v = U.chave("mover", TR("Mover as armas para o corpo novo", "Move weapons to the new body"), nil, coop_troca_mover_itens ~= false)
        if m then coop_troca_mover_itens = v end
        m, v = U.barra("abrir", TR("Abrir os braços", "Open the arms"), tonumber(troca_op.abrir[montado_para]) or 0, 0, 25, 1, "°")
        if m then troca_op.abrir[montado_para] = v; salvar_troca_op() end
        if coop_troca_mover_itens ~= false then
            U.info(TR("Se a arma ficar fora da mão, mexa aqui até o cabo entrar na palma.", "If the weapon sits outside the hand, move it here until the grip is in the palm."))
            local a = ajuste_mao[montado_para] or { 0, 0, 0 }
            local mudou = false
            for i, eixo in ipairs({ TR("Para os lados (X)", "Sideways (X)"), TR("Altura (Y)", "Height (Y)"), TR("Frente e trás (Z)", "Forward and back (Z)") }) do
                m, v = U.barra("ajmao" .. i, eixo, tonumber(a[i]) or 0, -10, 10, 0.1, " cm")
                if m then a[i] = math.floor(v * 10 + 0.5) / 10; mudou = true end
            end
            if U.botoes({ { "ajmao0", TR("Zerar", "Reset") } }, 3, 30) then a = { 0, 0, 0 }; mudou = true end
            if mudou then
                ajuste_mao[montado_para] = a
                pcall(json.dump_file, "coop/troca_ajuste.json", ajuste_mao)
            end
        end
    end)
end

-- ao reiniciar os scripts: tira o personagem novo e devolve o Leon como era
re.on_script_reset(function()
    pcall(function()
        local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
        local corpo = cm:call("getPlayerContextRef"):call("get_BodyGameObject")
        if not corpo or corpo:get_address() ~= corpo_end then return end
        if not jogador_leon then return end -- v72: corpo da Ashley: nada da troca para desfazer
        local tr = corpo:call("get_Transform")
        criadas = {}
        limpar_extras(tr)
        mostrar_leon(tr)
        soltar_itens(tr)
    end)
    pcall(gravar_estado)
end)
