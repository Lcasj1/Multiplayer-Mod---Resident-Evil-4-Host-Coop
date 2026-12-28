-- v117 / 4P v14: o barco do lago e o Del Lago iguais para todos. O mesmo arquivo nas versoes de 2 e de 4.
-- 1) Gasolina: enquanto falta alguem perto do barco, apertar o botao nao poe a gasolina e aparece "Esperando jogadores 1/2".
--    F6 libera sem esperar; depois de 5 min libera sozinho (1 min se quem falta esta caido no chao).
-- 2) Cenas 10018 (o Del Lago aparece) e 10019 (o fim) esperam todos, mesmo com a espera das cutscenes desligada: quem segura e o
--    coop_cutscene.lua, com os tempos daqui (coop_dellago_espera) e sem contar quem nao vem (coop_dellago_nao_vem).
-- 3) Vida: cada um luta no seu barco, com o Del Lago do seu jogo. O dano de todos conta na mesma vida: cada um manda quanto ja tirou, em
--    partes da vida cheia, e os outros descontam. O dano que chega ja e final (a dificuldade mudou o golpe la) e nunca passa por conta nenhuma.
--    A soma nunca mata: para em 1. Quem mata e o golpe de alguem, e ai ele morre para todos os que estavam lutando.
-- 4) Fim: se a morte nao terminar a luta aqui, liga a marca que o jogo liga quando ele morre (cena final), e em ultimo caso a do fim da cena.
-- 5) Ninguem puxa nem e puxado quando um dos dois esta num barco, na luta ou na cena final (era ir para o vazio do outro).
-- So divide a vida se o coop_inimigos.lua deixou o Del Lago de fora (coop_inimigos_sem_dellago): os dois juntos contariam o dano duas vezes.
local CAP, CAP_DEPOIS = 21300, 22100
local BARCO = "2007C0B2"
local ESPECIE = 200007
local CENA_VEM, CENA_FIM = 10018, 10019
local MARCAS = { gas = "f75da1e6-23ab-4e7f-8070-8820f45df31d", luta = "877fe33d-3c22-4165-847c-6c03f94da18e",
    morte = "821a4e75-fe00-4e18-8a8b-4b4ef61bd94e", morte2 = "924b9688-3725-4410-a347-befe6ab301b0", fim = "dc14594c-de38-4af1-bb5d-0d955ebd314e" }
local PERTO, SAIU = 15, 20                 -- metros do barco
local ESPERA_MAX, ESPERA_CAIDO = 300, 60
local ESPERA_CENA = { [CENA_VEM] = 120, [CENA_FIM] = 40 }
local UM = 100000                          -- a vida cheia, no pacote
local F6 = 0x75
-- em que ponto esta cada um
local LONGE, PERTO_E, QUER, BARCO_E, LUTA, MORTO, FIM, DEPOIS = 0, 1, 2, 3, 4, 5, 6, 7

local GRUPO = (coop_max_jog or 2) > 2
local op = { esperar = true, somar = true }
pcall(function() local c = json.load_file("coop/dellago.json"); if type(c) == "table" then for k in pairs(op) do if c[k] ~= nil then op[k] = c[k] == true end end end end)
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 200 then table.remove(linhas, 41) end
    if coop_log_gravar then coop_log_gravar("coop/dellago_log.json", linhas) end
end
local erros, pausado = 0, false
local function tentar(onde, f, ...)
    if pausado then return end
    local ok, a, b = pcall(f, ...)
    if ok then return a, b end
    erros = erros + 1
    if erros <= 12 then L("erro em " .. onde .. ": " .. tostring(a):sub(1, 220)) end
    if erros >= 60 then pausado = true; L("parei: erros demais nesta sessao") end
end
local function outros(seg)
    if coop_outros then return coop_outros(seg) end
    local r = coop_ler_remoto and coop_ler_remoto()
    if r and (coop_remoto_seq or 0) >= 2 and coop_remoto_chegou and os.clock() - coop_remoto_chegou < seg then return { { k = 2, r = r } } end
    return {}
end
local function nome(k) return GRUPO and coop_nome_de and coop_nome_de(k) or TR("Seu parceiro", "Your partner") end
local function unico(n) return sdk.get_managed_singleton("chainsaw." .. n) end
local function jogador() local cm = unico("CharacterManager"); return cm and cm:call("getPlayerContextRef") or nil end
local function em_cena() local g = unico("GuiManager"); return g ~= nil and g:call("get_IsPlayingEvent") == true end
local function jogo_parado() local p = sdk.get_managed_singleton("share.PauseManager"); return p ~= nil and p:call("isPaused()") == true end
local guids = {}
local function guid(n)
    if not guids[n] then local g = sdk.find_type_definition("System.Guid"):get_method("Parse(System.String)"):call(nil, MARCAS[n]); guids[n] = g end
    return guids[n]
end
local function marca(n) return unico("ScenarioFlagManager"):call("checkFlag(System.Guid)", guid(n)) == true end
local function por_marca(n) unico("ScenarioFlagManager"):call("requestSetFlag(System.Guid, System.Boolean)", guid(n), true) end
local function tem(l, x) if type(l) == "table" then for _, v in pairs(l) do if v == x then return true end end end return false end

-- ===== como eu estou =====
local eu = { est = nil, cap = nil, no_barco = false }  -- est: um dos de cima, ou nil fora desta parte
local barco, barco_em = nil, -100                      -- { a, x, y, z } do barco do lago no meu jogo
local quer = nil                                       -- { desde, vez }: apertei para por a gasolina e falta alguem
local livre = nil                                      -- porque posso por sem esperar: "f6", "tempo" ou "todos"
local ignorar = {}                                     -- k -> true: fui sem ele; as cenas nao esperam por ele enquanto ele nao ligar o barco
local viu = {}                                         -- cenas desta parte que ja tocaram desde o ultimo carregamento
local cena_agora = nil
local B = nil                                          -- a luta: { c, a, hp, mx, v, n, meu, desde }
local R = {}                                           -- k -> { n, s }: o que ja descontei do dano de cada um
local junto = {}                                       -- k -> ultima vez que eu e ele estavamos na luta
local acabou = nil                                     -- { k, em }: morreu no jogo de k
local M = { fora_em = nil }                            -- o andamento do fim aqui
local aviso, aviso_ate = nil, 0

local function meu_lugar(ctx) local p = ctx:call("get_Position"); return p end
local function achar_barco(agora)
    if agora - barco_em < 3 and agora >= barco_em then return end
    barco_em, barco = agora, nil
    local cena = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
    local comps = cena and cena:call("findComponents(System.Type)", sdk.typeof("chainsaw.GmBoat"))
    for _, g in ipairs(comps and comps:get_elements() or {}) do
        pcall(function()
            local id = g:call("get_HasInitialized") == true and g:call("get_ID")
            if id and string.format("%X", math.floor(id:call("get_Code")) & 0xFFFFFFFF) == BARCO then
                local go = g:call("get_GameObject")
                local p = go:call("get_Transform"):call("get_Position")
                barco = { a = go:get_address(), x = p.x, y = p.y, z = p.z }
            end
        end)
    end
end
local function achar_boss()
    local l = unico("CharacterManager"):call("get_EnemyContextList")
    for i = 0, (l and l:call("get_Count") or 0) - 1 do
        local c = l:call("get_Item", i)
        if c and c:call("get_KindID") == ESPECIE then return c end
    end
end
local function dl(J) return type(J.r.dl) == "table" and J.r.dl or nil end
local function est_de(J) local d = dl(J); return d and d.e or nil end
local function caido(J) local rv = J.r.rv; return type(rv) == "table" and rv[2] == 1 end
local function dono_do_dano() return op.somar and coop_inimigos_sem_dellago == true end

-- quem falta para por a gasolina: os do mesmo capitulo que ainda nao chegaram perto do barco. Quem ja ligou o dele conta como pronto;
-- quem ja terminou, esta em outro capitulo ou sem sinal ha 3 s nao entra na conta
local function faltam()
    local n, total, k, so_caidos = 0, 0, nil, true
    for _, J in ipairs(outros(3)) do
        local e = est_de(J)
        if e and e >= LONGE and e < MORTO then
            total = total + 1
            if e == LONGE or e < BARCO_E and caido(J) then
                n = n + 1; k = k or J.k
                if not caido(J) then so_caidos = false end
            end
        end
    end
    return n, total, k, so_caidos and n > 0
end

-- ===== 1) a gasolina =====
-- requestUseItem e chamado pelo jogo no aperto do botao; sem ele, e como se o botao nao tivesse sido apertado
local function e_o_barco(wk)
    local t = wk and wk:call("get_Trigger")
    local dono = t and t:call("get_Owner")
    if not dono then return false end
    if barco and barco.a == dono:get_address() then return true end
    local g = dono:call("getComponent(System.Type)", sdk.typeof("chainsaw.GmBoat"))
    local id = g and g:call("get_ID")
    return id ~= nil and string.format("%X", math.floor(id:call("get_Code")) & 0xFFFFFFFF) == BARCO
end
local function segurar(wk)
    if not op.esperar or livre == "f6" or livre == "tempo" then return false end
    if eu.cap ~= CAP or not e_o_barco(wk) then return false end
    local n = faltam()
    if n == 0 then return false end
    local agora = os.clock()
    if not quer then quer = { desde = agora }; L("barco: esperando os outros para por a gasolina (faltam " .. n .. ")") end
    quer.vez = agora
    return true
end
do
    local ok, e = pcall(function()
        sdk.hook(sdk.find_type_definition("chainsaw.InteractManager"):get_method("requestUseItem"), function(args)
            if pausado then return end
            local segura = tentar("gasolina", segurar, sdk.to_managed_object(args[3]))
            if segura then return sdk.PreHookResult.SKIP_ORIGINAL end
        end, function(r) return r end)
    end)
    if not ok then L("sem o gancho da gasolina: " .. tostring(e)) end
end
local function gasolina(agora, d)
    if eu.est ~= PERTO_E and eu.est ~= QUER then
        if quer then L("barco: " .. (eu.est and eu.est >= BARCO_E and "gasolina posta" or "saiu de perto, cancelado")) end
        quer = nil
        if (eu.est or 0) < BARCO_E then livre = nil end
        return
    end
    if not quer then return end
    if d and d > SAIU then quer, livre = nil, nil; L("barco: saiu de perto, cancelado"); return end
    local n, _, _, caidos = faltam()
    if livre then if livre == "todos" and n > 0 then livre = nil end; return end
    quer.max = caidos and ESPERA_CAIDO or ESPERA_MAX
    if n == 0 then livre = "todos"; quer.pronto = agora; L("barco: todos chegaram")
    elseif agora - quer.desde > quer.max then livre = "tempo"; quer.pronto = agora; L("barco: passou do tempo de espera") end
end
local function ir_sem_esperar()
    livre, quer.pronto = "f6", os.clock()
    L("barco: F6, sem esperar")
end

-- ===== 2) as cenas (perguntas do coop_cutscene.lua) =====
function coop_dellago_espera(ids) -- quantos segundos esta cena espera pelos outros; nil: nao e daqui
    if pausado or not op.esperar or eu.cap ~= CAP then return nil end
    for id, s in pairs(ESPERA_CENA) do if tem(ids, id) then return s end end
end
function coop_dellago_nao_vem(J, ids) -- true: nao adianta esperar por ele nesta cena
    local e = est_de(J)
    if not e or e < PERTO_E or e == DEPOIS then return true end
    if tem(ids, CENA_FIM) then return e < LUTA end          -- quem ainda nem comecou a luta
    return e >= LUTA or e < BARCO_E and ignorar[J.k] == true  -- ja passou desta, ou fui sem ele
end

-- Reset scripts com uma destas cenas parada esperando: solta (o jogo so aceita se ela estiver mesmo parada)
re.on_script_reset(function()
    pcall(function() local m = unico("TimelineEventMediator"); for id in pairs(ESPERA_CENA) do m:call("requestResume", id) end end)
end)

-- ===== 3) a vida =====
local function comecar(c, agora)
    local hp = c:call("get_HitPoint")
    local mx = hp and hp:call("get_DefaultHitPoint") or 0
    local v = hp and hp:call("get_CurrentHitPoint") or 0
    if mx <= 0 or v <= 0 then return nil end -- ainda nascendo
    if v > mx then mx = v end
    pcall(function() c:add_ref(); hp:add_ref() end)
    L(string.format("Del Lago no meu jogo: vida %d de %d", v, mx))
    return { c = c, a = c:get_address(), hp = hp, mx = mx, v = v, n = (os.time() % 100000) * 10 + math.random(0, 9), meu = 0, desde = agora }
end
-- lido no codigo do jogo (Ch1f1z0HeadUpdater): em partes da luta ele nao pode morrer (NoDeath) e a vida dele nao passa de 10 para baixo
-- (DamageRedist); quando a morte dele comeca, liga NowPreFinishPhase, e a animacao da morte termina sozinha
local function fase(n) local ok, v = pcall(function() return B.c:call("get_HeadUpdater"):call(n) == true end); return ok and v end
local function nao_morre() return B.hp:call("get_NoDeath") == true or fase("get_DamageRedist") end
local function partes(v) return math.max(v > 0 and 1 or 0, math.floor(v / B.mx * UM + 0.5)) end
local function por_vida(v)
    B.hp:call("set_CurrentHitPoint", v)
    B.v = B.hp:call("get_CurrentHitPoint") or v
end
local function sem_dano(agora) -- o jogo nao deixa ele levar dano agora; depois de 15 s seguidos, desconta assim mesmo
    if B.hp:call("get_NoDamage") ~= true and B.hp:call("get_Invincible") ~= true then B.sem_em = nil; return false end
    B.sem_em = B.sem_em or agora
    return agora - B.sem_em < 15
end
local function vida(agora)
    local v = B.hp:call("get_CurrentHitPoint") or 0
    if v < B.v and not (acabou and B.golpe_em) then -- fui eu
        if v > 0 then B.meu = B.meu + math.floor((B.v - v) / B.mx * UM + 0.5) end -- (o golpe que mata vai como morte, e nao como dano)
    elseif v > B.v and v >= B.mx and B.v < B.mx * 0.95 then -- voltou a vida cheia: outra luta com o mesmo corpo
        L("Del Lago voltou com a vida cheia")
        B.n, B.meu, B.desde, R = B.n + 1, 0, agora, {}
    elseif v > B.v then -- entre uma parte da luta e outra o jogo devolve um pouco de vida: a do outro volta quando ele chegar la
        for _, r in pairs(R) do r.folga, r.f_em = UM, nil end
    end
    B.v = v
    if eu.est ~= LUTA or v <= 0 or acabou then return end
    local parado = em_cena() or jogo_parado() or sem_dano(agora)
    for _, J in ipairs(outros(3)) do
        local d = dl(J)
        if d and d.e == LUTA and type(d.n) == "number" and type(d.s) == "number" and type(d.v) == "number" and d.o ~= 1 then
            junto[J.k] = agora
            if not parado and dono_do_dano() then
                local r = R[J.k]
                local minha = partes(B.v)
                local nova = nil
                if not r or r.n ~= d.n then -- ele acabou de aparecer nesta luta: vale a menor vida entre as duas
                    R[J.k] = { n = d.n, s = d.s }
                    if d.v < minha then nova = d.v end
                    L(string.format("P%s na luta: vida dele %.1f%%, a minha %.1f%%", tostring(J.k), d.v / 1000, minha / 1000))
                else
                    if d.s > r.s then nova = minha - (d.s - r.s); r.s = d.s end
                    -- sobrou diferenca (um golpe perdido, vida arredondada): depois de 3 s seguidos, vale a menor
                    if r.folga then
                        local dif = math.max(0, (nova or minha) - d.v) -- so encolhe depois de 3 s: os pacotes de cada um chegam em horas diferentes
                        if dif < r.folga then
                            if not r.f_em then r.f_em, r.f_max = agora, 0 end
                            r.f_max = math.max(r.f_max, dif)
                            if agora - r.f_em > 3 then r.folga, r.f_em = r.f_max >= 1 and r.f_max or nil, nil end
                        else r.f_em = nil end
                    end
                    if (nova or minha) - d.v > 2500 + (r.folga or 0) then
                        r.dif = r.dif or agora
                        if agora - r.dif > 3 then nova, r.dif = d.v, nil; L("acertei a vida pela do P" .. tostring(J.k)) end
                    else r.dif = nil end
                end
                if nova then
                    local alvo = math.max(nao_morre() and math.min(10, B.v) or 1, math.min(B.v, math.floor(nova * B.mx / UM + 0.5)))
                    if alvo < B.v then por_vida(alvo) end
                end
            end
        end
    end
end

-- ===== 4) terminar junto =====
-- vida em zero so vale como morte com o Leon vivo e o corpo ainda na lista do jogo: recarregando, o corpo que sai da memoria tambem le zero
local function morreu(agora, vivo)
    if not B then return false end
    if not B.morreu and vivo and fase("get_NowPreFinishPhase") then B.morreu = true; L("Del Lago morreu (animacao da morte)") end
    if B.morreu then return true end
    if (B.hp:call("get_CurrentHitPoint") or 0) > 0 then B.zero_em = nil; return false end
    if B.hp:call("get_NoDeath") == true then B.zero_em = nil; return false end
    if not vivo then B.zero_em = nil; return false end
    B.zero_em = B.zero_em or agora
    if agora - B.zero_em < 0.3 then return false end
    local c = achar_boss()
    if c and c:get_address() == B.a then B.morreu = true; L("Del Lago morreu") end
    return B.morreu == true
end
local function preso(ctx) local ok, v = pcall(function() return ctx:call("get_IsJacked") == true end); return ok and v end
local function golpe_final()
    -- o mesmo golpe que o coop_inimigos.lua da nos chefes que morreram no outro jogo; sem ele, a vida em zero e a conferencia de morte
    local deu = false
    if coop_inimigos_golpe_final then local ok, r = pcall(coop_inimigos_golpe_final, B.c, B.hp, B.mx); deu = ok and r == true and (B.hp:call("get_CurrentHitPoint") or 0) <= 0 end
    if not deu then
        B.hp:call("set_CurrentHitPoint", 0)
        pcall(function()
            local hit = B.c:call("get_BodyGameObject"):call("getComponent(System.Type)", sdk.typeof("chainsaw.HitController"))
            if hit then hit:call("checkKill", 0) end
        end)
    end
    B.v = B.hp:call("get_CurrentHitPoint") or 0
    return deu
end
local function terminar(agora, ctx)
    -- quem lutava comigo ja matou?
    if not acabou and eu.est == LUTA and dono_do_dano() then
        for _, J in ipairs(outros(3)) do
            local d = dl(J)
            if d and d.o ~= 1 and (d.e == MORTO or d.e == FIM or d.e == DEPOIS) and junto[J.k] and agora - junto[J.k] < 60 then
                acabou = { k = J.k, em = agora }
                L("o P" .. tostring(J.k) .. " terminou a luta: terminando aqui tambem")
                break
            end
        end
    end
    if eu.est == MORTO or eu.est == FIM then M.morto_em = M.morto_em or agora else M.morto_em = nil end
    if em_cena() or jogo_parado() then M.livre_em = agora; return end
    if acabou and B and eu.est == LUTA then
        if (preso(ctx) or B.hp:call("get_NoDamage") == true or B.hp:call("get_Invincible") == true) and agora - acabou.em < 8 then return end
        if nao_morre() or fase("get_NowFinishPhase") then
            if agora - acabou.em < 20 then return end
            pcall(function() B.hp:call("set_NoDeath", false); B.c:call("get_HeadUpdater"):call("set_DamageRedist", false) end) -- o que o jogo faz no fim da morte dele
        end
        if not B.golpe_em or agora - B.golpe_em > 3 and (B.golpes or 0) < 4 then
            B.golpe_em, B.golpes = agora, (B.golpes or 0) + 1
            L("golpe final " .. B.golpes .. (golpe_final() and " (copiado)" or " (vida em zero)") .. ", vida agora " .. tostring(B.v))
        end
    end
    -- morreu, mas a cena final nao veio: liga a marca que o jogo liga na morte dele
    if eu.est ~= MORTO and not (acabou and eu.est == LUTA) then return end
    local base = eu.est == MORTO and M.morto_em or acabou and B and B.golpe_em
    if not base then return end
    local fim_la, depois_la = false, false
    for _, J in ipairs(outros(3)) do local e = est_de(J); if junto[J.k] then fim_la = fim_la or e == FIM or e == DEPOIS; depois_la = depois_la or e == DEPOIS end end
    if not marca("morte") and not marca("morte2") then
        if agora - base > (fim_la and (B and fase("get_NowPreFinishPhase") and 25 or 12) or 30) and not M.pus_morte then
            M.pus_morte = agora
            por_marca("morte")
            L("a cena final nao veio: liguei a marca da morte dele")
        end
    elseif depois_la and not viu[CENA_FIM] and agora - base > 60 and not M.pus_fim and not marca("fim") then
        M.pus_fim = agora
        por_marca("fim")
        L("os outros ja estao no proximo capitulo e a cena final nao veio: liguei a marca do fim dela")
    end
end

-- ===== 5) puxar =====
-- texto do motivo, ou nil. k: o outro; nil: so eu
function coop_dellago_sem_puxar(k)
    if pausado then return nil end
    if eu.no_barco then return TR("Você está num barco: não dá para puxar agora", "You're on a boat: can't pull right now") end
    if eu.est and eu.est >= LUTA and eu.est <= FIM then return TR("Espere a luta do lago terminar", "Wait for the lake fight to end") end
    if not k then return nil end
    for _, J in ipairs(outros(3)) do
        local d = dl(J)
        if J.k == k and d then
            if d.b == 1 or d.e >= BARCO_E and d.e <= FIM then return nome(k) .. TR(" está num barco: espere sair", " is on a boat: wait until they get off") end
            if d.e >= LONGE and d.e <= FIM and eu.est == DEPOIS then return nome(k) .. TR(" ainda está no capítulo anterior", " is still in the previous chapter") end
            if d.e == DEPOIS and eu.est and eu.est < DEPOIS then return nome(k) .. TR(" já está no próximo capítulo", " is already in the next chapter") end
        end
    end
end

-- ===== em todo quadro =====
local frame = 0
local function passo(agora)
    local ctx = jogador()
    if not ctx then eu.est, eu.no_barco, B = nil, false, nil; return end
    eu.no_barco = ctx:call("get_IsBoat") == true
    local cm = unico("CampaignManager")
    eu.cap = math.floor(tonumber(cm and cm:call("get_CurrentChapter")) or 0)
    if eu.cap ~= CAP then
        eu.est = eu.cap == CAP_DEPOIS and DEPOIS or nil
        B, quer, livre, cena_agora = nil, nil, nil, nil
        return
    end
    -- a cena daqui que esta tocando
    local cs = coop_extras and coop_extras.cs and coop_extras.cs()
    cena_agora = cs and (tem(cs.i, CENA_FIM) and CENA_FIM or tem(cs.i, CENA_VEM) and CENA_VEM) or nil
    if cena_agora then viu[cena_agora] = true end
    local gas = marca("gas")
    if gas and (not B or frame % 60 == 0) then
        local c = achar_boss()
        if c and (not B or B.a ~= c:get_address()) then R = {}; B = comecar(c, agora); if B and cena_agora ~= CENA_VEM then viu[CENA_VEM] = nil end
        elseif not c and B and (B.v > 0 or agora - (B.sumiu or agora) > 5) then B = nil
        elseif not c and B then B.sumiu = B.sumiu or agora end
    elseif not gas then B = nil end
    local vivo = (ctx:call("get_HitPoint"):call("get_CurrentHitPoint") or 0) > 0
    local antes = eu.est
    if marca("fim") or cena_agora == CENA_FIM or viu[CENA_FIM] then eu.est = FIM
    elseif marca("morte") or marca("morte2") or morreu(agora, vivo) then eu.est = MORTO
    elseif B and vivo and cena_agora ~= CENA_VEM and (marca("luta") or viu[CENA_VEM] or B.v < B.mx * 0.98) then eu.est = LUTA
    elseif gas then eu.est = BARCO_E
    else
        achar_barco(agora)
        local d = nil
        if barco then local p = meu_lugar(ctx); d = math.sqrt((p.x - barco.x) ^ 2 + (p.y - barco.y) ^ 2 + (p.z - barco.z) ^ 2) end
        local e = d and d <= PERTO and PERTO_E or d and d <= SAIU and (antes == PERTO_E or antes == QUER) and PERTO_E or LONGE
        eu.est = e == PERTO_E and quer and QUER or e
        if quer and livre then eu.est = e == PERTO_E and PERTO_E or e end
        gasolina(agora, d)
    end
    if eu.est >= BARCO_E and antes and antes < BARCO_E then -- liguei o barco: quem ficou para tras nao segura as cenas
        ignorar = {}
        if livre == "f6" or livre == "tempo" then for _, J in ipairs(outros(3)) do if (est_de(J) or 0) < BARCO_E then ignorar[J.k] = true end end end
        gasolina(agora, nil)
        livre = nil
        L("barco ligado")
    end
    for k in pairs(ignorar) do for _, J in ipairs(outros(3)) do if J.k == k and (est_de(J) or 0) >= BARCO_E then ignorar[k] = nil end end end
    if eu.est ~= antes then L("estou em " .. tostring(eu.est) .. " (antes " .. tostring(antes) .. ")") end
    if eu.est == LUTA and antes ~= LUTA and B then B.desde = agora end
    if eu.est < LUTA then acabou = nil; M = {} end
    if B then vida(agora) end
    terminar(agora, ctx)
end
re.on_pre_application_entry("UpdateBehavior", function()
    frame = frame + 1
    if frame == 60 and coop_versao and (coop_versao < 117 or coop_versao > 4000 and coop_versao < 4014) then L("scripts de uma versao antiga (" .. tostring(coop_versao) .. ")") end
    -- fora do lago, so olha de vez em quando
    if pausado or frame % (eu.est and eu.est < DEPOIS and 3 or 30) ~= 0 then return end
    tentar("passo", passo, os.clock())
end)

-- ===== na tela =====
local function faixa(a, b) if coop_mundo_lib and coop_mundo_lib.faixa then coop_mundo_lib.faixa(a, b) end end
local tecla_antes = false
local function tela()
    local agora = os.clock()
    if quer then
        if livre then
            if agora - (quer.pronto or agora) < 20 then faixa(livre == "todos" and TR("Todos chegaram no barco", "Everyone is at the boat") or TR("Pode ir sem esperar", "You can go without waiting"),
                TR("Coloque a gasolina para começar", "Add the fuel to start")) end
            return
        end
        local n, total, k = faltam()
        if n == 0 then return end
        faixa(GRUPO and TR("Barco: esperando jogadores ", "Boat: waiting for players ") .. (1 + total - n) .. "/" .. (1 + total)
            or TR("Barco: esperando o parceiro 1/2", "Boat: waiting for player 1/2"),
            TR("Libera sozinho em ", "Unlocks by itself in ") .. math.max(0, math.ceil((quer.max or ESPERA_MAX) - (agora - quer.desde))) .. TR(" s, ou aperte F6 para ir agora", " s, or press F6 to go now"))
        return
    end
    if em_cena() or not eu.est or eu.est >= DEPOIS then return end
    if acabou and eu.est == LUTA then
        faixa(nome(acabou.k) .. TR(" derrotou o Del Lago", " defeated Del Lago"), TR("A luta termina para todos", "The fight ends for everyone"))
        return
    end
    if eu.est >= BARCO_E then return end
    for _, J in ipairs(outros(2)) do
        local e = est_de(J)
        if e == QUER then
            faixa(nome(J.k) .. TR(" está esperando você no barco do lago", " is waiting for you at the lake boat"), nil)
            return
        elseif eu.est == PERTO_E and (e == BARCO_E or e == LUTA) then
            faixa(nome(J.k) .. TR(" já ligou o barco", " already started their boat"), TR("Coloque a gasolina no seu para lutar junto", "Add fuel to yours to fight together"))
            return
        end
    end
end
re.on_frame(function()
    local tecla = reframework:is_key_down(F6)
    if tecla and not tecla_antes and quer and not livre and not coop_menu_aberto and not pausado then tentar("F6", ir_sem_esperar) end
    tecla_antes = tecla
    if eu.est and not pausado then tentar("tela", tela) end
end)

-- ===== pacote =====
coop_extras = coop_extras or {}
coop_extras.dl = function() -- e: onde estou; b: num barco; na luta, n: qual luta, s: quanto ja tirei, v: a vida que resta aqui; o: nao divido o dano
    if pausado or not eu.est and not eu.no_barco then return nil end
    local d = { e = eu.est or -1, b = eu.no_barco and 1 or nil }
    if B and (eu.est == LUTA or eu.est == MORTO) then d.n, d.s, d.v, d.o = B.n, B.meu, partes(math.max(0, B.v)), not dono_do_dano() and 1 or nil end
    return d
end
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    if coop_reset_manual then erros, pausado = 0, false; return end -- a partida e a mesma
    B, R, junto, acabou, M, quer, livre, viu, ignorar, cena_agora = nil, {}, {}, nil, {}, nil, nil, {}, {}, nil
    barco, barco_em = nil, -100
    eu.est = nil
end
function coop_dellago_menu(U)
    U.cartao("jog_dellago", TR("Barco e Del Lago", "Boat and Del Lago"), function()
        local m, v = U.chave("dl_esperar", TR("Esperar todos no barco do lago", "Wait for everyone at the lake boat"),
            TR("A gasolina e as cenas da luta esperam os outros. F6 vai sem esperar.", "The fuel and the fight's scenes wait for the others. F6 goes without waiting."), op.esperar)
        if m then op.esperar = v; if not v then quer, livre = nil, nil end; pcall(json.dump_file, "coop/dellago.json", op) end
        m, v = U.chave("dl_somar", TR("Somar o dano de todos no Del Lago", "Add up everyone's damage on Del Lago"),
            TR("Cada um no seu barco, com a mesma vida e o mesmo fim. Precisa estar ligado em todos.", "Each in their own boat, with the same health and the same ending. Must be on for everyone."), op.somar)
        if m then op.somar = v; pcall(json.dump_file, "coop/dellago.json", op) end
    end)
end
function coop_dellago_estado() return { eu = eu, B = B, R = R, quer = quer, livre = livre, acabou = acabou, junto = junto, linhas = linhas, op = op, erros = erros, ignorar = ignorar } end

-- textos nos outros idiomas (o coop_idiomas.lua carrega depois deste): es, fr, de, it, ru
local IDI = {
    ["Your partner"] = { "Tu compañero", "Ton partenaire", "Dein Partner", "Il tuo compagno", "Твой напарник" },
    ["Everyone is at the boat"] = { "Todos llegaron al barco", "Tout le monde est au bateau", "Alle sind am Boot", "Tutti sono alla barca", "Все у лодки" },
    ["You can go without waiting"] = { "Puedes ir sin esperar", "Tu peux partir sans attendre", "Du kannst ohne Warten los", "Puoi andare senza aspettare", "Можно плыть, не дожидаясь" },
    ["Add the fuel to start"] = { "Pon la gasolina para empezar", "Mets l'essence pour commencer", "Fülle den Treibstoff ein, um zu starten", "Metti la benzina per iniziare", "Залей топливо, чтобы начать" },
    ["Boat: waiting for players "] = { "Barco: esperando jugadores ", "Bateau : en attente des joueurs ", "Boot: warte auf Spieler ", "Barca: in attesa dei giocatori ", "Лодка: ждём игроков " },
    ["Boat: waiting for player 1/2"] = { "Barco: esperando al compañero 1/2", "Bateau : en attente du partenaire 1/2", "Boot: warte auf den Partner 1/2", "Barca: in attesa del compagno 1/2", "Лодка: ждём напарника 1/2" },
    ["Unlocks by itself in "] = { "Se libera solo en ", "Se débloque tout seul dans ", "Wird von selbst frei in ", "Si sblocca da solo tra ", "Разблокируется само через " },
    [" s, or press F6 to go now"] = { " s, o pulsa F6 para ir ahora", " s, ou appuie sur F6 pour partir", " s, oder drücke F6, um jetzt zu gehen", " s, o premi F6 per andare ora", " с, или нажми F6, чтобы идти сейчас" },
    [" defeated Del Lago"] = { " derrotó a Del Lago", " a vaincu Del Lago", " hat Del Lago besiegt", " ha sconfitto Del Lago", ": Дель Лаго побеждён" },
    ["The fight ends for everyone"] = { "La pelea termina para todos", "Le combat se termine pour tous", "Der Kampf endet für alle", "Lo scontro finisce per tutti", "Бой заканчивается для всех" },
    [" is waiting for you at the lake boat"] = { " te espera en el barco del lago", " t'attend au bateau du lac", " wartet am Boot am See auf dich", " ti aspetta alla barca del lago", " ждёт тебя у лодки на озере" },
    [" already started their boat"] = { " ya encendió su barco", " a déjà démarré son bateau", " hat sein Boot schon gestartet", " ha già avviato la sua barca", ": лодка уже заведена" },
    ["Add fuel to yours to fight together"] = { "Pon gasolina en el tuyo para luchar juntos", "Mets de l'essence dans le tien pour combattre ensemble", "Betanke deins, um gemeinsam zu kämpfen", "Metti benzina nella tua per combattere insieme", "Заправь свою, чтобы сражаться вместе" },
    ["You're on a boat: can't pull right now"] = { "Estás en un barco: ahora no puedes traer a nadie", "Tu es sur un bateau : impossible de ramener quelqu'un", "Du bist auf einem Boot: Herholen geht gerade nicht", "Sei su una barca: ora non puoi richiamare nessuno", "Ты в лодке: сейчас нельзя притянуть" },
    ["Wait for the lake fight to end"] = { "Espera a que termine la pelea del lago", "Attends la fin du combat du lac", "Warte, bis der Kampf am See vorbei ist", "Aspetta la fine dello scontro sul lago", "Дождись конца боя на озере" },
    [" is on a boat: wait until they get off"] = { " está en un barco: espera a que baje", " est sur un bateau : attends la descente", " ist auf einem Boot: warte bis zum Aussteigen", " è su una barca: aspetta che scenda", ": сейчас в лодке, подожди высадки" },
    [" is still in the previous chapter"] = { " sigue en el capítulo anterior", " est encore au chapitre précédent", " ist noch im vorigen Kapitel", " è ancora nel capitolo precedente", ": ещё в прошлой главе" },
    [" is already in the next chapter"] = { " ya está en el capítulo siguiente", " est déjà au chapitre suivant", " ist schon im nächsten Kapitel", " è già nel capitolo successivo", ": уже в следующей главе" },
    ["Boat and Del Lago"] = { "Barco y Del Lago", "Bateau et Del Lago", "Boot und Del Lago", "Barca e Del Lago", "Лодка и Дель Лаго" },
    ["Wait for everyone at the lake boat"] = { "Esperar a todos en el barco del lago", "Attendre tout le monde au bateau du lac", "Am Boot am See auf alle warten", "Aspetta tutti alla barca del lago", "Ждать всех у лодки на озере" },
    ["The fuel and the fight's scenes wait for the others. F6 goes without waiting."] = { "La gasolina y las escenas de la pelea esperan a los demás. F6 va sin esperar.", "L'essence et les scènes du combat attendent les autres. F6 part sans attendre.", "Treibstoff und Kampfszenen warten auf die anderen. F6 geht ohne Warten.", "La benzina e le scene dello scontro aspettano gli altri. F6 va senza aspettare.", "Топливо и сцены боя ждут остальных. F6 — идти, не дожидаясь." },
    ["Add up everyone's damage on Del Lago"] = { "Sumar el daño de todos a Del Lago", "Additionner les dégâts de tous sur Del Lago", "Schaden aller an Del Lago zusammenzählen", "Somma i danni di tutti a Del Lago", "Складывать урон всех по Дель Лаго" },
    ["Each in their own boat, with the same health and the same ending. Must be on for everyone."] = { "Cada uno en su barco, con la misma vida y el mismo final. Todos deben tenerlo activado.", "Chacun dans son bateau, avec la même vie et la même fin. À activer chez tout le monde.", "Jeder im eigenen Boot, mit gleicher Lebensenergie und gleichem Ende. Muss bei allen an sein.", "Ognuno nella sua barca, con la stessa vita e lo stesso finale. Deve essere attivo per tutti.", "Каждый в своей лодке, но здоровье и финал общие. Должно быть включено у всех." },
}
local idi_feito, menu_feito = false, false
re.on_frame(function()
    if not idi_feito and type(coop_idiomas_txt) == "table" then
        idi_feito = true
        for k, v in pairs(IDI) do if not coop_idiomas_txt[k] then coop_idiomas_txt[k] = v end end
    end
    if not menu_feito and coop_mundo_menu then -- o cartao entra em F10 > Jogo, junto dos elevadores
        menu_feito = true
        local antes = coop_mundo_menu
        function coop_mundo_menu(U) antes(U); coop_dellago_menu(U) end
    end
end)
L("script carregado")
