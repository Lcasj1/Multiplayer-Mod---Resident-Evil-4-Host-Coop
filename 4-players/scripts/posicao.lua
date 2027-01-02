-- RE4 Coop 4P: posicao, pacote e leitura dos outros jogadores (ate 4 no total).
-- Os dados vao e vem do programa pelos canais (ver "v5 da 4P"). Reserva, em reframework\data\coop\: local.json = voce; remote_1..4.json = cada jogador (o host e o 1).
local status = "procurando jogador..."
local parceiro_txt = "jogadores: sem dados"
local frame = 0
-- v70: metodos da junta e do tipo Mesh guardados uma vez so
local J_getRot, J_getPos, juntas_ok = nil, nil, nil
pcall(function()
    local tj = sdk.find_type_definition("via.Joint")
    J_getRot, J_getPos = tj:get_method("get_LocalRotation"), tj:get_method("get_LocalPosition")
end)
if not (J_getRot and J_getPos) then J_getRot, J_getPos = nil, nil end
local TIPO_MESH = sdk.typeof("via.render.Mesh")
local function r3(v) return math.floor(v * 1000 + 0.5) / 1000 end
local function ler_juntas(elems, rapido)
    local jr, jp, n, m = {}, {}, 0, 0
    for _, j in ipairs(elems) do
        local a, b
        if rapido then a, b = J_getRot:call(j), J_getPos:call(j)
        else a, b = j:call("get_LocalRotation"), j:call("get_LocalPosition") end
        jr[n + 1], jr[n + 2], jr[n + 3], jr[n + 4] = r3(a.x), r3(a.y), r3(a.z), r3(a.w); n = n + 4
        jp[m + 1], jp[m + 2], jp[m + 3] = r3(b.x), r3(b.y), r3(b.z); m = m + 3
    end
    return jr, jp
end

-- ===== os outros jogadores =====
-- O exe grava um arquivo por jogador e um contador para cada um (remote_n.json). Este script le o contador todo quadro e so
-- abre o arquivo de quem mandou pacote novo. Os outros scripts nunca leem arquivo: usam as funcoes daqui.
--   coop_outros(seg)       lista de quem mandou pacote nos ultimos seg segundos (3 se nao disser), em ordem de numero
--   coop_jogador(k)        ficha do jogador k: r = ultimo pacote, seq = quantos chegaram, chegou = quando, nome, pers, dist, ping
--   coop_novos(vistos, f)  chama f(k, r, J) uma vez para cada pacote novo de cada jogador (vistos = tabela do script que chama)
--   coop_ao_trocar_jogador funcoes chamadas com k quando o lugar k passa a ser de outra pessoa (ou ela saiu)
-- v85: so conta como jogador quem tem o relogio (campo t) andando: dois pacotes novos em menos de 2 s. Pacote parado que ficou
-- no disco nunca conta. Sem pacote novo por 10 s, ele deixa de existir ate voltar.
coop_eu_slot, coop_max_jog = coop_eu_slot or 1, 4
coop_jog = {}
coop_ao_trocar_jogador = coop_ao_trocar_jogador or {}
coop_ao_mudar_lugar = coop_ao_mudar_lugar or {} -- funcoes chamadas com (meu numero antigo, novo)
coop_apelidos = coop_apelidos or {}
for k = 1, coop_max_jog do coop_jog[k] = { k = k, seq = 0, ping = -1 } end
local st_exe, st_lido = nil, -10
local function esquecer_jogador(k)
    coop_jog[k] = { k = k, seq = coop_jog[k].seq, ping = -1, cid = coop_jog[k].cid }
    for _, f in ipairs(coop_ao_trocar_jogador) do pcall(f, k) end
end

-- ===== v5 da 4P: dados do programa sem abrir arquivo =====
-- Ate a v4 o jogo abria um arquivo novo a cada pacote de cada jogador, mais o contador em todo quadro, e o Windows (e o antivirus)
-- fazia o quadro esperar cada abertura. Agora ha dois arquivos que ficam abertos o tempo todo: canal_exe.bin (o programa escreve)
-- e canal_jogo.bin (o jogo escreve). Cada lado confere que o outro esta lendo; se nao estiver, volta sozinho aos arquivos .json.
-- O desenho dos dois arquivos esta no Canal.cs.
local arq_ler, arq_gravar = json.load_file, json.dump_file
local BANCO, BASE, MAGIA = 131072, 65536, 0x35433452
local canal = { n = { 0, 0, 0, 0 }, tentou = -10 }
local meu_c = (os.time() * 64) % 0x7FFFFFFF
local meu_np, meu_nv, meu_na = meu_c, meu_c, meu_c
local function canal_abrir()
    if canal.de then return true end
    if os.clock() - canal.tentou < 2 then return false end
    canal.tentou = os.clock()
    local ok, a = pcall(io.open, "coop/canal_exe.bin", "rb")
    if not ok or not a then return false end
    local ok2, b = pcall(io.open, "coop/canal_jogo.bin", "r+b")
    if not ok2 or not b then pcall(a.close, a); return false end
    a:setvbuf("no"); b:setvbuf("no") -- sem copia guardada: cada leitura ve o que esta no arquivo agora
    canal.de, canal.meu = a, b
    return true
end
local function canal_soltar(e)
    pcall(function() canal.de:close() end)
    pcall(function() canal.meu:close() end)
    canal.de, canal.meu, canal.b_em, canal.eco_em = nil, nil, nil, nil
    pcall(function() log.info("[coop] canal: " .. tostring(e)) end)
end
-- o programa esta escrevendo no canal agora?
local function canal_vivo() return canal.de ~= nil and canal.b_em ~= nil and os.clock() - canal.b_em < 1.5 end
-- o programa esta lendo o que eu escrevo?
local function canal_me_le() return canal_vivo() and canal.eco_em ~= nil and os.clock() - canal.eco_em < 1.5 end
-- um bloco inteiro: { numero, tamanho, dados, numero de novo }. nil = ainda pela metade; false = grande demais, esta no .json
local function canal_bloco(pos, num)
    local f = canal.de
    f:seek("set", pos)
    local h = f:read(8)
    if not h or #h < 8 then return nil end
    local c, tam = string.unpack("<I4I4", h)
    if c ~= num then return nil end
    if tam == 0xFFFFFFFF then return false end
    if tam > BANCO - 12 then return nil end
    local d = f:read(tam + 4)
    if not d or #d < tam + 4 or string.unpack("<I4", d, tam + 1) ~= num then return nil end
    return d:sub(1, tam)
end
local function canal_cabeca()
    meu_c = (meu_c + 1) % 0x7FFFFFFF
    canal.escrevi = os.clock()
    canal.meu:seek("set", 0)
    canal.meu:write(string.pack("<I4I4I4I4I4I4I4", MAGIA, meu_c, canal.b or 0, meu_np, meu_nv, meu_na, meu_c))
end
local function canal_mandar(pos, num, s)
    canal.meu:seek("set", pos)
    canal.meu:write(string.pack("<I4I4", num, #s) .. s .. string.pack("<I4", num))
end
local function canal_passo()
    if not canal_abrir() then return end
    local agora = os.clock()
    canal.de:seek("set", 0)
    local h = canal.de:read(48)
    if h and #h == 48 then
        local m, b, eco, n1, n2, n3, n4, ns, np, _, _, b2 = string.unpack("<I4I4I4I4I4I4I4I4I4I4I4I4", h)
        if m == MAGIA and b == b2 then
            -- so conta como vivo o que MUDA: o que ficou no arquivo de outra vez nunca vale
            if b ~= canal.b then if canal.b then canal.b_em = agora end; canal.b = b end
            if eco ~= canal.eco then if canal.eco then canal.eco_em = agora end; canal.eco = eco end
            local n = canal.n
            n[1], n[2], n[3], n[4] = n1, n2, n3, n4
            if canal_vivo() then
                if ns ~= canal.ns then
                    local s = canal_bloco(4096 + (ns % 2) * 8192, ns)
                    if s then canal.ns, canal.status = ns, json.load_string(s) or canal.status end
                end
                if np ~= canal.np then
                    local s = canal_bloco(24576 + (np % 2) * 1024, np)
                    if s then canal.np, canal.ping = np, json.load_string(s) or canal.ping end
                end
            end
        end
    end
    if agora - (canal.escrevi or -10) >= 0.1 then canal_cabeca() end
end
local function canal_quadro()
    canal.passou = os.clock()
    local ok, e = pcall(canal_passo)
    if not ok then canal_soltar(e) end
end
-- o pacote mais novo do jogador k pelo canal; nil = nada novo
local function canal_jogador(k, num)
    local ok, s = pcall(canal_bloco, BASE + ((k - 1) * 4 + num % 4) * BANCO, num)
    if not ok then canal_soltar(s); return nil end
    if s == nil then return nil end
    if s == false then return arq_ler("coop/remote_" .. k .. ".json") end
    return json.load_string(s)
end
-- true = foi pelo canal; false = precisa do arquivo
local function canal_pacote(pacote)
    if not canal_me_le() then return false end
    local ok, foi = pcall(function()
        local s = json.dump_string(pacote, -1)
        if type(s) ~= "string" or #s < 13 or #s > BANCO - 12 then return false end
        local num = (meu_np + 1) % 0x7FFFFFFF
        canal_mandar(BASE + (num % 4) * BANCO, num, s)
        meu_np = num
        canal_cabeca()
        return true
    end)
    if not ok then canal_soltar(foi); return false end
    return foi
end
-- status.json e ping.json: varios scripts pedem estes dois pelo nome. Com o canal ligado a resposta sai da memoria.
json.load_file = function(p)
    if p == "coop/ping.json" then if canal.ping and canal_vivo() then return canal.ping end
    elseif p == "coop/status.json" then if canal.status and canal_vivo() then return canal.status end end
    return arq_ler(p)
end
-- Registros (os *_log.json): antes saiam todos juntos no mesmo quadro, a cada 2 s. Agora sai um por vez, e quem grava no disco e o
-- programa. Sem o canal, o jogo grava, um por vez e mais espacado.
local reg_pend, reg_ult, reg_vez = {}, {}, -10
function coop_log_gravar(arq, t) reg_pend[arq] = t end
local function gravar_registros()
    if next(reg_pend) == nil then return end
    local agora, pelo = os.clock(), canal_me_le()
    if agora - reg_vez < (pelo and 0.05 or 0.5) then return end
    for arq, t in pairs(reg_pend) do
        if agora - (reg_ult[arq] or -100) >= (pelo and 2 or 6) then
            reg_vez, reg_ult[arq], reg_pend[arq] = agora, agora, nil
            local s = pelo and json.dump_string(t, -1) or ""
            local nome = arq:match("^coop/([%w_]+%.json)$")
            if nome and #s > 0 and #s < BANCO - 200 then
                local num = (meu_na + 1) % 0x7FFFFFFF
                canal_mandar(BASE + (4 + num % 8) * BANCO, num, nome .. "\n" .. s)
                meu_na = num
                canal_cabeca()
            else arq_gravar(arq, t, -1) end
            return
        end
    end
end
-- estes dois registros nao passam pelo coop_log_gravar: entram na mesma fila
local SO_REGISTRO = { ["coop/mortes.json"] = true, ["coop/golpes_log.json"] = true }
json.dump_file = function(p, t, ...)
    if SO_REGISTRO[p] then reg_pend[p] = t; return true end
    return arq_gravar(p, t, ...)
end
-- As buscas de objetos no mapa pesam: no maximo uma por quadro. true = pode agora; false = tenta no proximo
local vez_q = -1
function coop_vez()
    if vez_q == frame then return false end
    vez_q = frame
    return true
end

local function ler_status()
    if os.clock() - st_lido < 0.4 then return end
    st_lido = os.clock()
    local ok, s = pcall(json.load_file, "coop/status.json")
    if not ok or type(s) ~= "table" then return end
    st_exe = s
    local eu = tonumber(s.eu) or 0
    eu = eu >= 1 and eu <= coop_max_jog and math.floor(eu) or 1
    if eu ~= coop_eu_slot then
        local antes = coop_eu_slot
        coop_eu_slot = eu
        esquecer_jogador(eu)
        for _, f in ipairs(coop_ao_mudar_lugar) do pcall(f, antes, eu) end
    end
    for _, j in ipairs(type(s.js) == "table" and s.js or {}) do
        local J = type(j) == "table" and coop_jog[j.k]
        if J and j.k ~= eu then
            J.ligado = j.on == 1
            J.est = type(j.s) == "string" and j.s or ""
            if type(j.c) == "string" and j.c ~= J.cid then
                local tinha = J.cid ~= nil and J.r ~= nil
                J.cid = j.c
                if coop_contato_novo then coop_contato_novo(j.k) end -- v120
                if tinha then esquecer_jogador(j.k) end
            end
        end
    end
end
-- "hospedar", "entrar" ou "parado"
function coop_sessao() ler_status(); return st_exe and st_exe.modo or "parado" end
-- true = eu hospedo, false = sou convidado, nil = fora de uma sessao
function coop_sou_host() local m = coop_sessao(); if m == "hospedar" then return true elseif m == "entrar" then return false end return nil end
-- v120: queda curta da conexao. Um aviso que vale uma vez so (armadilha que fechou, bicho que morreu) ia por 2 s: numa queda maior do que
-- isso ele se perdia, e aquilo ficava diferente nos dois jogos para sempre. coop_repetir(t): o aviso da hora t ainda precisa ir? Sao os 2 s
-- de sempre e, se alguem estava fora do ar nessa hora, tambem ate 2,5 s depois de ele voltar (espera no maximo 10 min)
local contato = {} -- jogador -> { em = ultimo pacote, sumiu = o ultimo antes da queda, voltou = quando voltou }
local function ouvi(k)
    local agora, c = os.clock(), contato[k]
    if not c then contato[k] = { em = agora }; return end
    if agora - c.em > 0.7 then c.sumiu, c.voltou = c.em, agora end
    c.em = agora
end
function coop_repetir(t)
    local agora = os.clock()
    if agora - t < 2 then return true end
    for _, c in pairs(contato) do
        if agora - c.em > 0.7 then if t > c.em - 1 and agora - c.em < 600 then return true end
        elseif c.sumiu and agora - c.voltou < 2.5 and t > c.sumiu - 1 then return true end
    end
    return false
end
local function conferir_pacote(J, r)
    local agora = os.clock()
    if J.vivo and agora - J.chegou > 10 then J.vivo, J.andou_em, J.r = false, nil, nil; esquecer_jogador(J.k); return end
    if not r or type(r.t) ~= "number" or r.t == J.t then return end
    -- v8: recado da tela inicial (so a seed combinada): nao conta como jogador. O primeiro pode ser o que ficou no arquivo
    if r.so == 1 then
        if J.so_t and r.t ~= J.so_t and J.k == 1 and coop_eu_slot ~= 1 and coop_semente_recebi then pcall(coop_semente_recebi, r.sp) end
        if J.so_t and r.t ~= J.so_t and coop_chat_so then if type(r.nm) == "string" and #r.nm > 0 then J.nome = coop_cortar and coop_cortar(r.nm, 16) or r.nm:sub(1, 16) end coop_chat_so(J.k, r) end -- v119
        J.so_t = r.t
        return
    end
    -- v87: pacote que chegou fora de ordem ja passou (o jogo dele reaberto volta o relogio muito mais)
    if J.t and r.t < J.t and J.t - r.t < 3 then return end
    local primeiro = J.t == nil -- o que ja estava no arquivo quando o script abriu
    J.t = r.t
    if not primeiro then ouvi(J.k) end
    if not J.vivo then
        if J.andou_em and agora - J.andou_em < 2 then J.vivo = true
        else if not primeiro then J.andou_em = agora end; return end
    end
    if type(r.x) ~= "number" or type(r.y) ~= "number" or type(r.z) ~= "number" then r.x, r.y, r.z = nil, nil, nil end
    r.ps = J.k
    if J.k == 1 and coop_eu_slot ~= 1 and coop_semente_recebi then pcall(coop_semente_recebi, r.sp) end
    J.r, J.seq, J.chegou = r, J.seq + 1, agora
    if type(r.nm) == "string" and #r.nm > 0 then J.nome = coop_cortar and coop_cortar(r.nm, 16) or r.nm:sub(1, 16) end
    J.pers = type(r.pc) == "string" and #r.pc > 0 and r.pc:sub(1, 12) or "Leon"
end
function coop_contato_novo(k) contato[k] = nil end -- o lugar passou a ser de outra pessoa
local lido_em, contadores, sem_exe_ate = nil, {}, -1
local function ler_todos()
    local agora = os.clock()
    lido_em = agora
    canal_quadro()
    ler_status()
    if canal_vivo() then
        for k = 1, coop_max_jog do
            if k ~= coop_eu_slot then
                local novo, u, r = canal.n[k], contadores[k], nil
                if not u then u = { em = -10 }; contadores[k] = u end
                if novo > 0 and novo ~= u.n then
                    r = canal_jogador(k, novo)
                    if type(r) == "table" then u.n, u.em = novo, agora else r = nil end
                end
                conferir_pacote(coop_jog[k], r)
            end
        end
        return
    end
    if agora < sem_exe_ate then return end -- sem o arquivo do exe: olha 4 vezes por segundo (cada falha enche o log)
    local c = arq_ler("coop/remote_n.json")
    if not c then sem_exe_ate = agora + 0.25 end
    local n = type(c) == "table" and type(c.n) == "table" and c.n or nil
    for k = 1, coop_max_jog do
        if k ~= coop_eu_slot then
            local J, r = coop_jog[k], nil
            local novo = n and n[k]
            local u = contadores[k]
            if not u then u = { em = -10 }; contadores[k] = u end
            -- contador mudou; ou, de garantia, parado ha 0,25 s com o jogador ainda ligado
            if (novo ~= nil and novo ~= u.n) or (J.vivo and agora - u.em > 0.25) then
                local lido = arq_ler("coop/remote_" .. k .. ".json")
                -- arquivo pela metade (o exe estava gravando): fica com o ultimo pacote bom e le de novo no proximo quadro
                if type(lido) == "table" then r = lido; u.n, u.em = novo, agora end
            end
            conferir_pacote(J, r)
        end
    end
end
local function garantir() if not lido_em or os.clock() - lido_em > 0.1 then ler_todos() end end
function coop_jogador(k) return coop_jog[k] end
function coop_outros(seg)
    garantir()
    local l, agora = {}, os.clock()
    for k = 1, coop_max_jog do
        local J = coop_jog[k]
        if k ~= coop_eu_slot and J.r and agora - J.chegou < (seg or 3) then l[#l + 1] = J end
    end
    return l
end
function coop_novos(vistos, f)
    garantir()
    for k = 1, coop_max_jog do
        local J = coop_jog[k]
        if k ~= coop_eu_slot and J.r and J.seq ~= vistos[k] then vistos[k] = J.seq; f(k, J.r, J) end
    end
end
-- o pacote de quem hospeda, para quem entrou (as opcoes que so o host muda)
function coop_do_host(seg)
    garantir()
    local J = coop_jog[1]
    if coop_eu_slot ~= 1 and J.r and os.clock() - J.chegou < (seg or 3) then return J.r end
end
-- o jogador (dos outros) mais perto de um ponto; filtro(J) = false tira ele da conta
function coop_mais_perto(x, y, z, filtro, seg)
    local m, md = nil, nil
    for _, J in ipairs(coop_outros(seg)) do
        local r = J.r
        if r.x and (not filtro or filtro(J)) then
            local d = math.sqrt((r.x - x) ^ 2 + (r.y - y) ^ 2 + (r.z - z) ^ 2)
            if not md or d < md then m, md = J, d end
        end
    end
    return m, md
end
-- eventos numerados { {n, ...}, ... } que cada jogador repete por 2 s no pacote: chama f(ev) uma vez para cada um, na ordem.
-- ultimo = tabela do script que chama (ultimo numero tratado de cada jogador). O numero comeca pela hora do PC de quem manda.
function coop_eventos(ultimo, k, lista, f)
    if type(lista) ~= "table" or #lista == 0 then return end
    local fim = lista[#lista]
    local maior = type(fim) == "table" and tonumber(fim[1]) or 0
    if not ultimo[k] or maior < ultimo[k] then ultimo[k] = 0 end
    for _, ev in ipairs(lista) do
        if type(ev) == "table" and type(ev[1]) == "number" and ev[1] > ultimo[k] then ultimo[k] = ev[1]; f(ev) end
    end
end
local function TR0(pt, en) return coop_tr and coop_tr(pt, en) or pt end
function coop_nome_de(k)
    local J = coop_jog[k]
    local n = J and J.nome
    if n and coop_apelidos[n] and coop_apelidos[n] ~= "" then return coop_apelidos[n] end
    return n or (TR0("Jogador ", "Player ") .. tostring(k))
end
-- o boneco de mentira do F9 (teste sozinho) usa este numero

-- v80: Reset automatico. Quando o jogo aplica um save carregado (CampaignManager.onApplyLoadedGameSaveData), os
-- scripts do co-op esquecem o que era da partida anterior (inimigos, sons, animais, armadilhas, marcas, boneco),
-- como o "Reset scripts" do REFramework fazia, uns 2 s depois que o Leon aparece. Cada script registra o que zerar
-- em coop_ao_carregar. Opcoes, personagem escolhido, itens a receber e a lista de portas (so zera em jogo novo) ficam.
coop_ao_carregar = coop_ao_carregar or {}
local save_carregado_em, aviso_reset_ate, leon_voltou_em = nil, 0, nil
pcall(function()
    local t = sdk.find_type_definition("chainsaw.CampaignManager")
    for _, mm in ipairs(t:get_methods()) do
        if mm:get_name() == "onApplyLoadedGameSaveData" then
            sdk.hook(mm, function(args) end, function(r) save_carregado_em, leon_voltou_em = os.clock(), nil; return r end)
        end
    end
end)
-- jogo novo nao passa pelo onApplyLoadedGameSaveData: sem isto, mortes, itens e o resto da partida anterior continuavam
-- valendo (inimigos morriam sozinhos no jogo do parceiro). A campanha nova tem outro CampaignUniqueGuid.
local campanha_vista = nil
-- v92: numero da versao no pacote (campo vm), para avisar quando os dois jogadores estao em versoes diferentes
coop_versao, coop_versao_txt = 4018, "4P v18 (v121)"
local versao_desde, versao_avisada, versao_aviso_ate = nil, false, 0
coop_extras = coop_extras or {}
coop_extras.vm = function() return coop_versao end
coop_versao_outra = nil -- { k, versao } do primeiro jogador com outra versao do mod
local function conferir_versao()
    coop_versao_outra = nil
    for _, J in ipairs(coop_outros(3)) do
        local v = tonumber(J.r.vm) or 0
        if v ~= coop_versao then coop_versao_outra = { J.k, v }; break end
    end
    if not coop_versao_outra then versao_desde, versao_avisada = nil, false; return end
    versao_desde = versao_desde or os.clock()
    if not versao_avisada and os.clock() - versao_desde > 5 then versao_avisada, versao_aviso_ate = true, os.clock() + 10 end
end
local function conferir_campanha_nova()
    local ok, g = pcall(function() return sdk.get_managed_singleton("chainsaw.CampaignManager"):call("get_CampaignUniqueGuid"):call("ToString()") end)
    if not ok or type(g) ~= "string" or g:find("^0+%-") or g == campanha_vista then return end
    if campanha_vista and not save_carregado_em then save_carregado_em, leon_voltou_em = os.clock(), nil end
    campanha_vista = g
end
-- Corpo novo do Leon (save carregado, game over, area nova): por um instante o jogo ainda esta ligando as partes dele. Perguntar
-- "esta preso num evento?" nessa hora le um pedaco que ainda nao existe (23/12 as 21:13:25, na volta de um game over: o
-- REFramework segurou a falha). Os scripts que fazem essas perguntas esperam o mesmo corpo estar no lugar ha 1 s.
local pronto_ctx, pronto_corpo, pronto_desde = nil, nil, nil
function coop_leon_pronto(ctx)
    local ok, c, b = pcall(function()
        local go = ctx:call("get_BodyGameObject")
        return ctx:get_address(), go and go:get_address() or nil
    end)
    if not ok or not b or coop_ctx_inteiro and not coop_ctx_inteiro(ctx) then pronto_desde = nil; return false end -- v120: ou ja sendo desmontado
    if c ~= pronto_ctx or b ~= pronto_corpo or not pronto_desde then pronto_ctx, pronto_corpo, pronto_desde = c, b, os.clock() end
    return os.clock() - pronto_desde >= 1.0
end

local aviso_manual = false
local troca_pedida = nil
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local function reset_automatico()
    for _, f in ipairs(coop_ao_carregar) do pcall(f) end
    for _, J in ipairs(coop_jog) do J.suave = nil end
    troca_pedida = nil
    aviso_reset_ate = os.clock() + 4
    pcall(function() log.info("[coop] save carregado: estado do co-op reiniciado (" .. #coop_ao_carregar .. " scripts)") end)
end

-- v81: botao "Reiniciar o co-op" do F10 > Jogo
function coop_reset_agora(da_troca)
    aviso_manual, coop_reset_manual = da_troca and "troca" or true, true -- coop_reset_manual: foi o botao, e nao um save (o reviver nao levanta ninguem)
    coop_reset_da_troca = da_troca == true -- v105: o coop_clone3 remonta tambem o boneco do parceiro
    reset_automatico()
    coop_reset_manual, coop_reset_da_troca = false, false
end
-- v105: trocou de personagem no F10: o co-op reinicia sozinho, uma vez, quando o personagem novo ja apareceu. Conexao, personagem
-- escolhido, listas sorteadas, opcoes e o que ja foi combinado com o parceiro ficam. Nada no reset escolhe personagem, entao nao ha volta.
function coop_reset_pela_troca() troca_pedida = os.clock() end
local function conferir_troca(ctx)
    if not troca_pedida then return end
    local ha = os.clock() - troca_pedida
    if ha < 1 or not coop_leon_pronto(ctx) then return end
    if ha < 15 and coop_troca_pronta and not coop_troca_pronta() then return end
    local ok, cena = pcall(function() return sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true end)
    if ok and cena then return end -- no meio de uma cena, espera ela acabar
    troca_pedida = nil
    coop_reset_agora(true)
end

local function tentar(obj, nome)
    local ok, r = pcall(function() return obj:call(nome) end)
    if ok then return r end
    return nil
end

local visual = nil
local function caminho(h)
    if not h then return nil end
    local ok, p = pcall(function() return h:call("get_ResourcePath") end)
    if ok and p then return p end
    return nil
end
-- v57: partes ligadas/desligadas de cada malha (ex.: qual mira esta montada na arma).
-- Volta "1101..." so quando alguma parte esta desligada; nil = tudo ligado.
local function bits(m, contar, ler)
    local ok, s = pcall(function()
        local n = m:call(contar) or 0
        if n <= 0 or n > 64 then n = 64 end
        local t, tem0 = {}, false
        for i = 0, n - 1 do
            local v = m:call(ler, i)
            t[#t + 1] = v and "1" or "0"
            if not v then tem0 = true end
        end
        return tem0 and table.concat(t) or nil
    end)
    return ok and s or nil
end
local bits_cache, chamadas_visual = {}, 0
local vez_da_peca = 0 -- v118 desempenho: cada peca e relida 1 a cada 3 listas, como antes, mas cada uma na sua vez: era um engasgo 2 vezes por segundo
-- v111: grupos com numero acima de 63 (lente e laser das pistolas, arranhoes do corpo): "bits" so olha ate o 63
local GRUPOS_ALTOS = { 98, 99, 200, 201, 202, 203 }
local function altos_fora(m)
    local ok, s = pcall(function()
        local n, l = m:call("getPartsEnableCount") or 0, {}
        for _, i in ipairs(GRUPOS_ALTOS) do if i < n and m:call("getPartsEnable", i) == false then l[#l + 1] = i end end
        return #l > 0 and l or nil
    end)
    return ok and s or nil
end
-- v111: a arma mexe pecas por dentro (ferrolho, carregador, o pente que fica em cima da Red9 ao recarregar). A copia que o parceiro ve
-- nao tem essa animacao: as pecas ficavam onde o arquivo guarda, e o pente da Red9 aparecia em cima dela o tempo todo.
-- Vao so as juntas fora do lugar de fabrica: { nome, px, py, pz, rx, ry, rz, rw, tamanho }
local function r4(v) return math.floor(v * 10000 + 0.5) / 10000 end
-- v117 desempenho: o nome e o lugar de fabrica de cada junta sao do arquivo da arma e nao mudam: ficam guardados por 5 s, por arquivo
local de_fabrica = {}
local function fabrica_da_arma(mp, elems)
    local n = #elems
    local d = de_fabrica[mp]
    if d and d.n == n and os.clock() - d.em < 5 and (n == 0 or elems[1]:call("get_Name") == d.primeira and elems[n]:call("get_Name") == d.ultima) then return d end
    d = { n = n, em = os.clock(), primeira = n > 0 and elems[1]:call("get_Name"), ultima = n > 0 and elems[n]:call("get_Name") }
    for i = 1, math.min(n, 45) do
        local j = elems[i]
        local nome = j:call("get_Name")
        if nome:find("^_%d") and not nome:find("^_10[01]$") then
            local bp, bq, bs = j:call("get_BaseLocalPosition"), j:call("get_BaseLocalRotation"), j:call("get_BaseLocalScale")
            d[#d + 1] = { i, nome, { x = bp.x, y = bp.y, z = bp.z }, { x = bq.x, y = bq.y, z = bq.z, w = bq.w }, { x = bs.x } }
        end
    end
    de_fabrica[mp] = d
    return d
end
local function juntas_arma(f, mp)
    local ok, l = pcall(function()
        local js, l = f:call("get_Joints"), {}
        if not js then return nil end
        local elems = js:get_elements()
        for _, fab in ipairs(fabrica_da_arma(mp, elems)) do
            local j, nome = elems[fab[1]], fab[2]
            do
                local p, q, s = j:call("get_LocalPosition"), j:call("get_LocalRotation"), j:call("get_LocalScale")
                local bp, bq, bs = fab[3], fab[4], fab[5]
                local dq = math.abs(q.x * bq.x + q.y * bq.y + q.z * bq.z + q.w * bq.w)
                if math.abs(p.x - bp.x) + math.abs(p.y - bp.y) + math.abs(p.z - bp.z) > 0.0008 or dq < 0.99996 or math.abs(s.x - bs.x) > 0.01 then
                    l[#l + 1] = { nome, r4(p.x), r4(p.y), r4(p.z), r4(q.x), r4(q.y), r4(q.z), r4(q.w), r3(s.x) }
                    if #l >= 14 then break end
                end
            end
        end
        return #l > 0 and l or nil
    end)
    return ok and l or nil
end
-- v111: a arma as vezes fica pendurada na junta root (o corpo inteiro) e o jogo leva ela junto da mao, quadro a quadro. Com o lugar em
-- relacao ao corpo indo 6 vezes por segundo, a do parceiro ficava para tras e para a frente da mao (a Matilda era a que mais aparecia).
-- Aqui o lugar vira "em relacao a mao", que e como todas as outras vao.
local function qmul(a, b)
    return { a[4] * b[1] + a[1] * b[4] + a[2] * b[3] - a[3] * b[2], a[4] * b[2] - a[1] * b[3] + a[2] * b[4] + a[3] * b[1],
        a[4] * b[3] + a[1] * b[2] - a[2] * b[1] + a[3] * b[4], a[4] * b[4] - a[1] * b[1] - a[2] * b[2] - a[3] * b[3] }
end
local function gira(q, x, y, z) local r = qmul(qmul(q, { x, y, z, 0 }), { -q[1], -q[2], -q[3], q[4] }); return r[1], r[2], r[3] end
function coop_arma_na_mao(tr, p)
    if p.pai or p.s or not p.lp or not p.n:find("^wp") or not (p.pj == "root" or p.pj == "" or p.pj == nil) then return end
    pcall(function()
        local raiz = p.pj == "root" and tr:call("getJointByName", "root") or tr
        local mao = tr:call("getJointByName", "R_Wep")
        if not raiz or not mao then return end
        local rp, rr = raiz:call("get_Position"), raiz:call("get_Rotation")
        local mp, mr = mao:call("get_Position"), mao:call("get_Rotation")
        local r, m = { rr.x, rr.y, rr.z, rr.w }, { -mr.x, -mr.y, -mr.z, mr.w }
        local x, y, z = gira(r, p.lp[1], p.lp[2], p.lp[3])
        x, y, z = gira(m, rp.x + x - mp.x, rp.y + y - mp.y, rp.z + z - mp.z)
        if x * x + y * y + z * z > 0.36 then return end -- longe da mao: esta guardada, no chao ou na outra mao
        p.lp, p.lr, p.pj = { x, y, z }, qmul(m, qmul(r, p.lr)), "R_Wep"
    end)
end
local function ler_peca(f, go, nome, pai)
    local m = go:call("getComponent(System.Type)", TIPO_MESH or sdk.typeof("via.render.Mesh"))
    if not (m and m:call("get_Enabled")) then return nil end
    local mp, mt = caminho(m:call("getMesh")), caminho(m:call("get_Material"))
    if not mp or mp:find("/VFX/") or mp:find("/UI/") then return nil end
    local lp, lr = f:call("get_LocalPosition"), f:call("get_LocalRotation")
    local chave = nome .. "|" .. mp
    local b = bits_cache[chave]
    if not b or (chamadas_visual + b.vez) % 3 == 0 then
        if not b then vez_da_peca = vez_da_peca + 1 end
        local vez = b and b.vez or vez_da_peca
        b = { vez = vez, pe = bits(m, "getPartsEnableCount", "getPartsEnable"), me = bits(m, "getMaterialsEnableCount", "getMaterialsEnable") }
        if nome:find("^wp") or nome == "body" then b.px = altos_fora(m) end
        bits_cache[chave] = b
    end
    return {
        n = nome, m = mp, mt = mt, pai = pai, pe = b.pe, me = b.me, px = b.px,
        jo = not pai and nome:find("^wp") and juntas_arma(f, mp) or nil,
        s = f:call("get_SameJointsConstraint") and true or false,
        pj = f:call("get_ParentJoint"),
        lp = { lp.x, lp.y, lp.z }, lr = { lr.x, lr.y, lr.z, lr.w },
    }
end
-- v121: peca pendurada num objeto sem malha (o feixe do laser fica dentro de "LaserSight", que o jogo move e gira em todo quadro). O boneco nao
-- tem esse objeto: o feixe ia com o lugar dele la dentro (zero) e saia do cabo da arma, para onde o cano aponta. Vai o lugar em relacao a arma.
local function em_relacao(p, f, arma)
    local ap, ar, cp, cr = arma:call("get_Position"), arma:call("get_Rotation"), f:call("get_Position"), f:call("get_Rotation")
    local inv = { -ar.x, -ar.y, -ar.z, ar.w }
    local x, y, z = gira(inv, cp.x - ap.x, cp.y - ap.y, cp.z - ap.z)
    local q = qmul(inv, { cr.x, cr.y, cr.z, cr.w })
    p.lp, p.lr, p.pj, p.s = { r4(x), r4(y), r4(z) }, { r4(q[1]), r4(q[2]), r4(q[3]), r4(q[4]) }, "", false
end
-- v57: pecas penduradas dentro da arma (ex.: mira laser), ate 2 niveis
local function filhos_arma(tr, pai, lista, nivel, arma, solta) -- arma = a peca com malha mais perto, para cima; solta = ha um objeto sem malha no meio
    local f = tr:call("get_Child")
    while f do
        local go = f:call("get_GameObject")
        if go and go:call("get_DrawSelf") then
            local nome = pai .. "/" .. (go:call("get_Name") or "")
            local p = ler_peca(f, go, nome, pai)
            if p and solta then pcall(em_relacao, p, f, arma) end
            if p then lista[#lista + 1] = p end
            if nivel < 2 then filhos_arma(f, p and nome or pai, lista, nivel + 1, p and f or arma or tr, not p) end
        end
        f = f:call("get_Next")
    end
end
-- v115: com o cabelo em High, o jogo mostra os fios numa peca que o boneco nao consegue copiar, e a malha que sobra (final 21) e so o couro
-- cabeludo: os outros viam o Leon careca. No boneco vai a do cabelo normal (final 20). So a lista que sai muda: na sua tela fica como esta.
local COM_CABELO = { cha000 = true, cha100 = true, cha103 = true, cha200 = true, cha300 = true, cha800 = true }
local function cabelo_dos_outros(lista)
    local tem = {}
    for _, p in ipairs(lista) do local b = p.m:match("(cha%d%d%d)_20%.mesh$"); if b then tem[b] = true end end
    for i = #lista, 1, -1 do
        local p = lista[i]
        local raiz, b = p.m:match("^(.*/)21/(cha%d%d%d)_21%.mesh$")
        if b and COM_CABELO[b] then
            if tem[b] then table.remove(lista, i) -- os dois ligados: fica o de verdade
            else
                tem[b] = true
                p.m, p.mt = raiz .. "20/" .. b .. "_20.mesh", raiz .. "20/" .. b .. "_20.mdf2"
                p.pe, p.me, p.px, p.s, p.pj = nil, nil, nil, true, ""
                p.lp, p.lr = { 0.0, 0.0, 0.0 }, { 0.0, 0.0, 0.0, 1.0 }
            end
        end
    end
    return lista
end
coop_cabelo_dos_outros = cabelo_dos_outros -- para teste
-- v121: o personagem do proprio jogo (a Ada, o Wesker, o Krauser... do Mercenarios e do Separate Ways, ou com um mod que joga com eles na
-- campanha) tem as mesmas pecas, mas com outros nomes: "cha200_00" no lugar de "body", "cha200_20" no lugar de "hair". O boneco nao achava o
-- corpo e era montado em cima da primeira peca, o cabelo: ficava de bracos abertos, com a cabeca e a arma no chao. Aqui as pecas saem com os
-- nomes de sempre. Lista que ja tem "body" (o Leon, a Ashley e a troca do F10) nao muda em nada.
local function nomes_do_corpo(lista)
    local corpo = nil
    for _, p in ipairs(lista) do
        if p.n == "body" then return end
        if not corpo and p.s and p.m:find("/ch%w+_00[%w_]*%.mesh$") then corpo = p end
    end
    if not corpo then return end
    for _, p in ipairs(lista) do
        local nn = p.s and p.m:match("/ch%w+_(%d)%d[%w_]*%.mesh$")
        if p == corpo then p.n = "body" elseif nn then p.n = nn == "0" and "jacket" or nn == "1" and "head" or nn == "2" and "hair" or nn == "3" and "hair2" or p.n end
    end
end
function pecas_visiveis(tr)
    chamadas_visual = chamadas_visual + 1
    local lista = {}
    local f = tr:call("get_Child")
    while f do
        local go = f:call("get_GameObject")
        local nome = go and go:call("get_Name") or ""
        if go and go:call("get_DrawSelf") and not nome:find("^coop") and nome ~= "NewObject" then
            local p = ler_peca(f, go, nome, nil)
            if p then
                lista[#lista + 1] = p
                if nome:find("^wp") then pcall(filhos_arma, f, nome, lista, 1) end
            end
        end
        f = f:call("get_Next")
    end
    pcall(cabelo_dos_outros, lista)
    pcall(nomes_do_corpo, lista)
    return lista
end

-- v94: 30 pacotes por segundo em qualquer FPS. Antes era 1 a cada 2 quadros: 72 por segundo a 144 FPS e so 15 a 30 FPS.
local INTERVALO, proximo_em, n_pacote = 1 / 30, 0, 0
local function hora_do_pacote()
    local agora = os.clock()
    if agora < proximo_em - 0.004 then return false end
    proximo_em = proximo_em + INTERVALO
    if proximo_em < agora then proximo_em = agora + INTERVALO end
    n_pacote = n_pacote + 1
    return true
end
-- v94: a pose vai pela ORDEM das juntas do corpo. Se o corpo do parceiro e outro (parte da Ashley, roupa com juntas a mais), a
-- ordem muda e a pose saia torta. O pacote leva uma chave das juntas (jk) e, enquanto as chaves dos dois sao diferentes, os
-- nomes delas (jn) uma vez por segundo; quem recebe casa pelo nome.
local jk_corpo, jk_n, meu_jk, meus_nomes = nil, 0, nil, nil
local jn_ate, jk_deles = 0, nil -- v121: ate qual pacote os nomes vao em todos; as chaves dos outros na ultima vez
local function chave_juntas(corpo, elems)
    local a = corpo:get_address()
    if a == jk_corpo and #elems == jk_n then return meu_jk end
    local nomes, h = {}, 5381
    for i, j in ipairs(elems) do
        local nome = tostring(j:call("get_Name"))
        nomes[i] = nome
        for c = 1, #nome do h = (h * 33 + nome:byte(c)) % 4294967296 end
        h = (h * 33 + 124) % 4294967296
    end
    jn_ate = n_pacote + 6 -- v121: corpo novo: os nomes das juntas vao ja, em 6 pacotes seguidos (um so podia se perder: 1 s de bracos abertos)
    jk_corpo, jk_n, meus_nomes = a, #elems, table.concat(nomes, "|")
    meu_jk = string.format("%d:%08X", #elems, h)
    coop_meu_jk = meu_jk
    return meu_jk
end

-- v103: sinal de vida para o RE4Coop.exe, tambem na tela inicial (o local.json so existe com o Leon no jogo). Com ele o programa
-- sabe se o mod esta rodando, de qual versao, e se parou num erro.
local vivo_n, vivo_em = 0, -10
local function sinal_de_vida()
    if os.clock() - vivo_em < 2 then return end
    vivo_em, vivo_n = os.clock(), vivo_n + 1
    local e = status:match("^erro: (.*)") or ""
    local vivo = { n = vivo_n, v = coop_versao, e = e:gsub('[%c"\\\x80-\xff]', " "):sub(1, 160) }
    if canal_me_le() then
        local num = (meu_nv + 1) % 0x7FFFFFFF
        canal_mandar(1024 + (num % 2) * 1024, num, json.dump_string(vivo, -1))
        meu_nv = num
        canal_cabeca()
    else arq_gravar("coop/vivo.json", vivo, -1) end
end

-- v110: seed dos aleatorios embaixo do ping. Cada save tem a sua, e quem hospeda manda para os outros (campos al, ia e wr do pacote):
-- o numero mostrado e o que esta valendo neste save. Inimigos, itens e armas sao sorteados em separado, entao cada um tem o seu.
local SEEDS = {
    { "al", function(x) return (tonumber(x[3]) or 0) > 0 and x[3] or nil end, "inimigos", "enemies" },
    { "ia", function(x) return x[2] == 1 and (tonumber(x[3]) or 0) > 0 and x[3] or nil end, "itens", "items" },
    { "wr", function(x) return x[2] == 1 and (tonumber(x[3]) or 0) > 0 and x[3] or nil end, "armas", "weapons" },
}
local so_em = -10
local seed_txt, seed_cor, seed_em, seed_difere_desde = nil, 0xC0FFB060, -10, nil
local function linha_da_seed()
    local agora = os.clock()
    if agora - seed_em < 1 then return end
    seed_em = agora
    local l, difere, um = {}, false, nil
    for _, s in ipairs(SEEDS) do
        local f = coop_extras and coop_extras[s[1]]
        local ok, x = pcall(function() return f and f() end)
        local minha = ok and type(x) == "table" and s[2](x) or nil
        if minha then
            um = string.format("%d", math.floor(minha))
            l[#l + 1] = TR(s[3], s[4]) .. " " .. um
            for _, r in ipairs(coop_outros(3)) do
                local d = type(r.r[s[1]]) == "table" and s[2](r.r[s[1]])
                if d and math.floor(d) ~= math.floor(minha) then difere = true end
            end
        end
    end
    if #l == 0 then seed_txt, seed_difere_desde = nil, nil; return end
    seed_txt = #l == 1 and "Seed: " .. l[1] or "Seed: " .. table.concat(l, "   |   ")
    seed_difere_desde = difere and (seed_difere_desde or agora) or nil
    seed_cor = 0xC0FFB060
    if seed_difere_desde and agora - seed_difere_desde > 5 then
        seed_txt, seed_cor = seed_txt .. "   (" .. TR("diferente da de outro jogador", "different from another player's") .. ")", 0xFF66CCEE
    end
end
re.on_frame(function()
    frame = frame + 1
    local ok_eu, eu_agora = pcall(coop_eu or function() local cm = sdk.get_managed_singleton("chainsaw.CharacterManager"); return cm and cm:call("getPlayerContextRef") end)
    if not ok_eu then eu_agora = nil end
    pcall(coop_eu_fim) -- v120: este e o ultimo script do quadro: a leitura guardada do jogador acaba aqui
    -- v120: o canal ja e lido mais abaixo em todo quadro, junto com os pacotes; aqui so se ficou sem leitura (erro, jogo muito lento)
    if os.clock() - (canal.passou or -1) > 0.05 then canal_quadro() end
    pcall(sinal_de_vida)
    pcall(gravar_registros)
    pcall(ler_status) -- tambem na tela inicial: o F10 mostra ali o que falta em cada jogador
    if frame % 30 == 0 then conferir_campanha_nova() end
    local ok, err = pcall(function()
        local ctx = eu_agora
        local pos = ctx and tentar(ctx, "get_Position")
        if not pos then
            status = "jogador nao carregado"; leon_voltou_em = nil
            ler_todos()
            if os.clock() - so_em >= 0.5 and coop_extras.sp then -- v111: na tela inicial vai so a seed combinada para o proximo jogo novo
                so_em = os.clock()
                canal_pacote({ t = os.clock(), so = 1, vm = coop_versao, sp = coop_extras.sp(), ct = coop_chat_pacote and coop_chat_pacote(true), nm = coop_meu_nome }) -- v119: o chat tambem vale na tela inicial e carregando
            end
            return
        end
        status = string.format("Leon: X %.2f  Y %.2f  Z %.2f", pos.x, pos.y, pos.z)
        -- v80: Leon de volta depois do save carregado: espera 2 s com ele na tela e zera o estado do co-op
        if save_carregado_em then
            leon_voltou_em = leon_voltou_em or os.clock()
            if os.clock() - leon_voltou_em > 2 and os.clock() - save_carregado_em > 2 then
                save_carregado_em, leon_voltou_em = nil, nil
                aviso_manual = false
                reset_automatico()
            end
        end
        conferir_troca(ctx)

        if hora_do_pacote() then
            -- passo 5: manda tambem a rotacao do corpo e a pose (juntas do esqueleto)
            local pacote = { x = pos.x, y = pos.y, z = pos.z, t = os.clock() }
            local corpo = tentar(ctx, "get_BodyGameObject")
            local tr = corpo and tentar(corpo, "get_Transform")
            if tr then
                local q = tr:call("get_Rotation")
                pacote.r = { r3(q.x), r3(q.y), r3(q.z), r3(q.w) }
                local js = tr:call("get_Joints")
                if js then
                    local elems = js:get_elements()
                    -- v70: metodos da junta guardados (mais rapido que chamar pelo nome); se falhar uma vez, jeito antigo
                    local okj, jr, jp = false, nil, nil
                    if J_getRot and juntas_ok ~= false then
                        okj, jr, jp = pcall(ler_juntas, elems, true)
                        if not okj then juntas_ok = false end
                    end
                    if not okj then jr, jp = ler_juntas(elems, false) end
                    pacote.jr, pacote.jp = jr, jp
                    coop_minhas_juntas = { jr = jr, jp = jp } -- v112: a troca de aparencia usa estas em vez de ler tudo de novo
                    local okk, jk = pcall(chave_juntas, corpo, elems)
                    if okk and jk then
                        pacote.jk = jk
                        local deles, outro = "", false
                        for _, J in ipairs(coop_outros(3)) do
                            deles = deles .. tostring(J.k) .. tostring(J.r.jk) .. " "
                            if J.r.jk and J.r.jk ~= jk then outro = true end
                        end
                        if deles ~= jk_deles then jk_deles, jn_ate = deles, math.max(jn_ate, n_pacote + 6) end -- v121: alguem entrou agora ou trocou de corpo
                        if outro and (n_pacote % 30 == 1 or n_pacote <= jn_ate) then pacote.jn = meus_nomes end
                    end
                end
                -- pecas visiveis (roupa, cabelo, cabeca, arma na mao), recalculadas a cada 5 pacotes
                -- v79: a lista vai no pacote so quando e recalculada (1 a cada 5 pacotes); o boneco do parceiro
                -- guarda a ultima que recebeu. O pacote fica ~25% menor para gravar, mandar e ler.
                local visual_novo = not visual or n_pacote % 5 == 0
                if visual_novo then
                    visual = pecas_visiveis(tr)
                    for _, p in ipairs(visual) do coop_arma_na_mao(tr, p) end
                    pacote.v = visual
                end
                coop_meu_visual = visual -- v53: os coop_clone_jN usam esta lista em vez de percorrer o corpo de novo
            end
            if coop_lista_inimigos then pacote.e = coop_lista_inimigos() end
            if coop_lista_flags then pacote.f = coop_lista_flags() end
            if coop_lista_itens then pacote.it = coop_lista_itens() end
        if coop_lista_portas then pacote.pt = coop_lista_portas() end
            -- v53: campos extras de outros scripts (sn = sons do coop_som, gr = granadas do coop_granadas)
            if coop_extras then for k, f in pairs(coop_extras) do local okx, vx = pcall(f); if okx then pacote[k] = vx end end end
            if coop_meu_nome and #coop_meu_nome > 0 then pacote.nm = coop_meu_nome end
            if not canal_pacote(pacote) then arq_gravar("coop/local.json", pacote, -1) end -- v79: sem recuo (13 KB -> 6 KB; o exe tirava os espacos depois)
        end
        -- os pacotes dos outros, em todo quadro
        ler_todos()
        conferir_versao()
        local lista = coop_outros(3)
        local mais_perto, vistos = nil, 0
        for _, J in ipairs(lista) do
            local alvo = J.pos or J.r
            if alvo.x then
                vistos = vistos + 1
                -- suavizacao: anda 20% do caminho ate o alvo a cada quadro
                local suave = J.suave
                if not suave then suave = { x = alvo.x, y = alvo.y, z = alvo.z }; J.suave = suave end
                suave.x = suave.x + (alvo.x - suave.x) * 0.2
                suave.y = suave.y + (alvo.y - suave.y) * 0.2
                suave.z = suave.z + (alvo.z - suave.z) * 0.2
                local dx, dy, dz = suave.x - pos.x, suave.y - pos.y, suave.z - pos.z
                local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
                J.dist = dist
                if not mais_perto or dist < mais_perto then mais_perto = dist end
                local fresco = J.pos or os.clock() - J.chegou < 1
                -- colisao (opcao do menu F10): se o Leon entrar em alguem, empurra o Leon de leve para fora
                if coop_colisao and fresco then
                    local hx, hz = pos.x - suave.x, pos.z - suave.z
                    local h = math.sqrt(hx * hx + hz * hz)
                    if h < 0.6 and h > 0.001 and math.abs(dy) < 1.5 then
                        -- v58: no maximo 5 cm por quadro (antes ate 60 cm de uma vez podia jogar o Leon dentro da mesa ou da parede)
                        local passo = math.min(0.6 - h, 0.05)
                        local corpo = tentar(ctx, "get_BodyGameObject")
                        local tr = corpo and tentar(corpo, "get_Transform")
                        if tr then
                            local p = tr:call("get_Position")
                            local nx, nz = p.x + hx / h * passo, p.z + hz / h * passo
                            -- v81: nao empurra para onde nao tem chao (beirada, limbo) nem no meio de um teleporte
                            local tem = not coop_chao or coop_chao(nx, p.y, nz, 1.5) ~= nil
                            if tem and not (coop_teleportando and coop_teleportando()) then
                                tr:call("set_Position", Vector3f.new(nx, p.y, nz))
                            end
                        end
                    end
                end
                -- nome em cima da cabeca (some de longe)
                local po = coop_placa_op or {}
                if po.mostrar ~= false and not (coop_esconder_parceiros and coop_esconder_parceiros()) and dist > 1.0 and dist < (po.dist or 60) then
                    local cabeca = draw.world_to_screen(Vector3f.new(suave.x, suave.y + 2.05, suave.z))
                    if cabeca then
                        local nome = J.pos and J.nome or coop_nome_de(J.k)
                        if coop_desenhar_placa then
                            local okp, errp = pcall(coop_desenhar_placa, cabeca.x, cabeca.y, dist, nome, J.pers or "Leon", J.k)
                            if not okp then coop_desenhar_placa = nil; json.dump_file("coop/placa_erro.json", { erro = tostring(errp) }) end
                        else
                            draw.text(string.upper(nome), cabeca.x - #nome * 3.5, cabeca.y, 0xB0FFB060)
                        end
                    end
                end
            end
        end
        parceiro_dist, coop_vistos = mais_perto, vistos
        parceiro_txt = string.format("voce e o jogador %d; vendo %d", coop_eu_slot, vistos)
    end)
    if not ok then status = "erro: " .. tostring(err) end
    if os.clock() < versao_aviso_ate and coop_versao_outra then
        draw.text(coop_nome_de(coop_versao_outra[1]) .. TR(" está com outra versão do mod. Todos precisam da mesma. Veja F10.", " has a different version of the mod. Everyone needs the same one. See F10."), 20, 478, 0xFF66CCEE)
    end
    if coop_refw_velho then -- v121: 15 s, so na primeira vez que entra na partida; depois so no F10
        coop_refw_ate = coop_refw_ate or coop_eu() and os.clock() + 15
        if coop_refw_ate and os.clock() < coop_refw_ate then
            draw.text(TR("O REFramework deste PC é antigo e pode fechar o jogo. Use o que vem com o mod.", "The REFramework on this PC is old and can close the game. Use the one that comes with the mod."), 20, 500, 0xFF66CCEE)
        end
    end
    if os.clock() < aviso_reset_ate then
        draw.text(aviso_manual == "troca" and TR("Personagem trocado: co-op reiniciado", "Character changed: co-op restarted")
            or aviso_manual and TR("Co-op reiniciado", "Co-op restarted") or TR("Save carregado: co-op reiniciado", "Save loaded: co-op state reset"), 20, 60, 0xC0FFB060)
    end
    if coop_hud_limpo and coop_hud_linha == false then
        -- v81: linha desligada no F10 > Tela
    elseif coop_hud_limpo then
        -- tela limpa: uma linha so, com quantos estao, a distancia do mais perto e o ping
        local linha = TR("Jogadores", "Players") .. ": " .. ((coop_vistos or 0) + 1) .. "/" .. coop_max_jog
        if parceiro_dist and (coop_vistos or 0) > 0 then linha = linha .. "   |   " .. TR("mais perto", "closest") .. string.format(": %.1f m", parceiro_dist) end
        if coop_ping_txt then linha = linha .. "   |   " .. (coop_ping_txt:match("ping: %d+ ms") or coop_ping_txt) end
        draw.text(linha, 20, 20, 0xC0FFB060)
        pcall(linha_da_seed)
        if seed_txt then draw.text(seed_txt, 20, 40, seed_cor) end
    else
        draw.text(status, 20, 20, 0xFFFFFFFF)
        draw.text(parceiro_txt, 20, 40, 0xFF00FFFF)
    end
end)

-- v5: com o medidor ligado, ele para de contar aqui (o que abre depois e de outros mods)
if coop_medidor_fim then coop_medidor_fim() end
if coop_conta_fim then coop_conta_fim() end
