-- RE4 Coop: reviver o parceiro caido e game over junto. So quem hospeda liga ou desliga, e vale para os dois.
--
-- CAIR: com o parceiro no jogo, a vida nao passa de 1 (HitPoint.NoDeath, a trava do proprio jogo). Quando um golpe
--   mataria, o Leon cai: fica no chao com a animacao da Ashley caida (v87), sem andar nem atirar, e ninguem machuca ele.
-- LEVANTAR: o outro chega perto, olha para ele e segura o botao de interagir do jogo por 4 s.
-- SO HITKILL MATA DE VERDADE (v87). O resto derruba, tambem nestes casos que nao passam pela vida:
--   agarrao que acabou com a vida: no comeco da cena da morte o inimigo solta, do jeito que o jogo faz quando outra coisa tira
--   o jogador da mao dele, e o Leon cai. Jogado de um lugar alto: cai ali. Buraco: cai ao lado do parceiro, onde tem chao.
--   Hitkill = mata com qualquer vida: motosserra, garrador, cena de morte com a vida boa, golpe maior que a vida cheia, laser, pilao.
-- PERDER: se o tempo acabar, se os dois cairem, num hitkill, ou numa morte que nao da para segurar (barco, jet ski, vagoneta,
--   Ashley morta ou levada...), e game over. E o game over de um vale para os dois.
--
-- Quem manda em cada coisa: o jogo de quem caiu conta o tempo; o jogo de quem levanta conta o botao segurado. No pacote
-- vai sempre o ESTADO de agora (e nao um aviso solto), entao pacote perdido ou atrasado nao muda o resultado.
-- Campos: rvo = { reviver, junto, tempo } (so o host manda)
--   rv = { versao, estado (0 de pe, 1 caido, 2 morrendo), numero da queda, tempo que falta em decimos,
--          queda que estou levantando, quanto ja levantei (0 a 100), numero do ultimo game over, segundos desde ele }
-- Parceiro sem sinal ou numa versao sem rv: tudo como no jogo normal. Sumir da conexao nunca vira game over.
local jogador_eu = coop_eu or function() local cm = sdk.get_managed_singleton("chainsaw.CharacterManager"); return cm and cm:call("getPlayerContextRef") or nil end -- v120: coop_0_pecas.lua
local corpo_eu = coop_eu_corpo or function() local c = jogador_eu(); return c and c:call("get_BodyGameObject") or nil end
local VERSAO = 1
local ARQ = "coop/reviver.json"
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local TEMPOS = { 15, 20, 30, 60 } -- v106: 15 entrou; 20 so para quem joga com alguem de versao antiga
local SEGURAR = 4.0     -- segundos segurando o botao
local VIDA = 0.25       -- parte da vida com que volta
local PERTO = 1.8       -- metros
local PROTEGIDO = 3.0   -- segundos sem levar dano depois de levantar
local INTERAGIR, OLHAR = 1890601913, 2972917565 -- chainsaw.PlayerCommandType: Interact e Watch (camera)
-- v87: as animacoes da Ashley quando ela cai e espera ajuda. Elas ficam num arquivo do jogo que o Leon nao carrega: ele entra
-- como um banco a mais no corpo dele (numero 9101, que o jogo nao usa) na hora da queda, e sai depois de levantar.
-- O esqueleto dos dois usa os mesmos nomes, e encaixa. t_cai/t_sobe = segundos; reserva = a queda propria do Leon.
local ASHLEY = { banco = 9101, cai = 161, chao = 160, sobe = 162, t_cai = 4.35, t_sobe = 2.3, braco = 1.5, preso = 1.9 }
local RESERVA = { banco = 5000, cai = 400, chao = 402, sobe = 403, t_cai = 2.0, t_sobe = 1.4, braco = 0.9, preso = 1.0 }
local LISTA_ASHLEY = "_Chainsaw/Animation/ch/cha1/motlist/cha1_Caution.motlist"
local A = RESERVA -- a que esta em uso

local cfg = { reviver = true, junto = true, tempo = 30 }
pcall(function()
    local c = json.load_file(ARQ)
    if c then
        if c.reviver ~= nil then cfg.reviver = c.reviver == true end
        if c.junto ~= nil then cfg.junto = c.junto == true end
        for _, t in ipairs(TEMPOS) do if c.tempo == t and t ~= 20 then cfg.tempo = t end end -- (20 saiu do menu: vira 30)
    end
end)
local function salvar() pcall(json.dump_file, ARQ, cfg) end
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 100 then table.remove(linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/reviver_log.json", linhas) end
end

-- ===== sessao e pacote do parceiro =====
local modo, modo_em = "parado", -10
local function sessao()
    if os.clock() - modo_em > 2 then
        modo_em = os.clock()
        pcall(function() modo = (json.load_file("coop/status.json") or {}).modo or "parado" end)
    end
    return modo
end
local function pacote()
    local r = coop_ler_remoto and coop_ler_remoto()
    if r and coop_remoto_chegou and os.clock() - coop_remoto_chegou < 3 then return r end
end
local function num(v) return type(v) == "number" and v or 0 end
local function dele() -- o rv do parceiro, so se for recente e desta versao
    local r = pacote()
    if r and type(r.rv) == "table" and r.rv[1] == VERSAO then return r.rv, r end
end
-- reviver, junto, tempo que valem agora
local function valendo()
    local m = sessao()
    local d, r = dele()
    if not d then return false, false, cfg.tempo end
    if m == "hospedar" then return cfg.reviver, cfg.junto, cfg.tempo end
    if m == "entrar" and type(r.rvo) == "table" then
        local t = 30
        for _, x in ipairs(TEMPOS) do if r.rvo[3] == x then t = x end end
        return r.rvo[1] == 1, r.rvo[2] == 1, t
    end
    return false, false, cfg.tempo
end
local contador = 0
local function numero_novo() -- nunca igual ao do parceiro: par = host, impar = convidado
    contador = contador + 1
    return ((os.time() % 1000000) * 1000 + contador % 1000) * 2 + (sessao() == "hospedar" and 0 or 1)
end

-- ===== o jogo =====
local function unico(n) return sdk.get_managed_singleton(n) end
local J = {} -- o meu Leon neste quadro: ctx, hp, hp_end, head, corpo
local function ler_leon()
    J.ctx, J.hp, J.hp_end, J.head, J.corpo = nil, nil, nil, nil, nil
    pcall(function()
        local ctx = jogador_eu()
        local corpo = ctx and corpo_eu()
        if not corpo then return end
        local hp, head = ctx:call("get_HitPoint"), ctx:call("get_HeadUpdater")
        if not (hp and head) then return end
        J.hp, J.head, J.corpo, J.hp_end, J.ctx = hp, head, corpo, hp:get_address(), ctx
    end)
    return J.ctx ~= nil
end
local function algum(lista)
    if coop_leon_pronto and not coop_leon_pronto(J.ctx) then return true end -- corpo novo: conta como ocupado
    for _, m in ipairs(lista) do
        local ok, v = pcall(function() return J.ctx:call(m) end)
        if ok and v == true then return true end
    end
    return false
end
local function em_cena() local ok, v = pcall(function() return unico("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true end); return ok and v end
local function pausado() local ok, v = pcall(function() return unico("share.PauseManager"):call("isPaused()") == true end); return ok and v end
local function area_ok() local ok, v = pcall(function() return unico("chainsaw.EnvSceneManager"):call("isIngameable") ~= false end); return not ok or v end
local function game_over_do_jogo()
    -- 3 = GameOverFlow, ja aceito pelo jogo (o 2 e so um pedido, que ele ainda pode recusar)
    local ok, v = pcall(function() return unico("chainsaw.GameOverManager"):call("get_Mediator"):call("get_CurrPhase") == 3 end)
    return ok and v
end
-- veiculos e cutscenes: aqui cair no chao nao faz sentido, a morte fica a do jogo
local NAO_CAI = { "get_IsEventLocked", "get_IsBoat", "get_IsMoveGimmickRide", "get_IsHookShot" }
-- momentos em que o corpo ainda esta preso em outra coisa: ja caiu, mas espera para deitar
local ESPERA_DEITAR = { "get_IsJacked", "get_IsLadder", "get_IsTerrainAction", "get_IsDoorPass", "get_IsLiftActing", "get_IsEventLocked", "get_IsBoat", "get_IsMoveGimmickRide", "get_IsHookShot" }
local NAO_LEVANTA_OUTRO = { "get_IsEventLocked", "get_IsJacked", "get_IsLadder", "get_IsBoat", "get_IsMoveGimmickRide", "get_IsDoorPass", "get_IsTerrainAction", "get_IsHookShot", "get_IsDamaging", "get_IsHolding" }

-- ===== estado =====
local estado = 0            -- 0 de pe, 1 caido, 2 morrendo ou em game over
local queda, resto, resto_ini = 0, 0, 30   -- numero da minha queda e segundos que faltam
local letal = false         -- um golpe que mataria foi segurado
local minha_trava, trava_end = false, nil -- fui eu que liguei o NoDeath (e em qual HitPoint)
local protegido_ate = 0
local os_dois_desde = nil
local lev_prog_dele, lev_em = 0, -10
local go_id, go_em = nil, -1000           -- ultimo game over (meu ou o que veio do parceiro)
local go_dele, primeiro = nil, true       -- ultimo game over do parceiro que ja tratei
local fim = nil                           -- { motivo, desde, pedido, forcado }
local sem_corpo_desde, carregou_em, viu_work = nil, -100, false
-- v87: para saber depois como foi uma morte que nao virou queda (chainsaw.PlayerDefine.DeadType)
local TIPO_MORTE = { [0] = "nenhuma", "normal", "peito", "decapitado", "explosao", "queda de costas", "queda", "queimado", "esmagado", "popup", "corpo cortado", "congelado", "escada", "Ashley morta", "Ashley caida", "Ashley levada" }
local sem_vida_desde = nil
local tipo_visto, ultimo_golpe, sem_trava = 0, "nenhum", nil
local tem_quadro, ultima_causa = false, 0
local em_pe_desde = nil
-- v87: a morte que esta virando queda agora
local agarrao = nil                       -- { ctx = inimigo, hp, causa, tela, em, tentou, vezes }
local bloqueio = nil                      -- { causa, ate }: o inimigo pode acabar a cena sozinho e pedir o game over no fim dela
local cair_ja = nil                       -- motivo: cai no proximo quadro, mesmo sem golpe na vida
local resgate = nil                       -- { desde, foi }: ir para o lado do parceiro, porque aqui nao tem chao
local no_ar = nil
local resgates = {}                       -- quando foram os ultimos (3 em 30 s = deixa morrer)
local pedido_meu = false                  -- este game over fui eu que pedi
local MATA_SEMPRE = { [23] = true, [45] = true, [46] = true } -- garrador e motosserra (chainsaw.gui.GameOverDefinition.GameOverCauseType)
local TIPO_HITKILL = { [2] = true, [3] = true, [8] = true, [10] = true } -- cenario: peito, decapitado, esmagado, cortado
local POUCA_VIDA = 0.15 -- com menos que isto, a cena da morte de um agarrao conta como vida que acabou
local dano_grande_em = -100 -- ultimo golpe que tiraria a vida cheia de uma vez
local function morte_por_vida(c) -- a cena de morte deste inimigo e porque a vida acabou?
    if c < 18 or c > 65 or c == 36 or MATA_SEMPRE[c] or os.clock() - dano_grande_em < 12 then return false end
    return letal or estado == 1 or J.hp:call("get_CurrentHitPoint") <= J.hp:call("get_DefaultHitPoint") * POUCA_VIDA
end
-- a morte de agora pode virar queda? (mesmas regras da trava, vistas no ultimo quadro)
local function segura()
    if not J.hp or agarrao and agarrao.desisti then return false end
    return estado == 1 or (estado == 0 and sem_trava == nil and tem_quadro)
end

local function trava_do_jogo() local ok, v = pcall(function() return J.head:call("get_RequestedNoDeath") == true end); return ok and v end
local function trava(liga)
    if not J.hp then return end
    if liga then
        if J.hp:call("get_NoDeath") ~= true then J.hp:call("set_NoDeath", true) end
        minha_trava, trava_end = true, J.hp_end
    elseif minha_trava then
        if trava_end == J.hp_end then J.hp:call("set_NoDeath", trava_do_jogo()) end
        minha_trava, trava_end = false, nil
    end
end

-- ===== a pose de caido (camada 0 do corpo) =====
local P = { fase = nil, t0 = 0, orig = nil, pesos = nil }
local ASSINATURA = "changeMotion(System.UInt32, System.UInt32, System.Single, System.Single, via.motion.InterpolationMode, via.motion.InterpolationCurve)"
local function motor() return J.corpo:call("getComponent(System.Type)", sdk.typeof("via.motion.Motion")) end
local info_mov, tem_mov, tem_mov_corpo, tem_mov_em = nil, false, nil, -10
local TEM = "getMotionInfo(System.UInt32, System.UInt32, via.motion.MotionInfo)"
local function tem_todas(m, a)
    info_mov = info_mov or sdk.create_instance("via.motion.MotionInfo", true):add_ref()
    for _, id in ipairs({ a.cai, a.chao, a.sobe }) do if m:call(TEM, a.banco, id, info_mov) ~= true then return false end end
    return true
end
local lista = nil -- { lista da Ashley ja pedida ao jogo, banco pronto para por no corpo } ou false
local function pedir_lista()
    if lista ~= nil then return end
    lista = false
    local ok, e = pcall(function()
        local h = sdk.create_resource("via.motion.MotionListResource", LISTA_ASHLEY):add_ref():create_holder("via.motion.MotionListResourceHolder"):add_ref()
        local b = sdk.create_instance("via.motion.DynamicMotionBank"):add_ref()
        b:call(".ctor"); b:call("set_MotionList", h); b:call("set_OverwriteBankID", true); b:call("set_BankID", ASHLEY.banco)
        lista = { h, b }
    end)
    if not ok then L("sem a animacao da Ashley: " .. tostring(e):sub(1, 120)) end
end
local so_ashley = false
-- o banco da Ashley no corpo: entra num lugar novo no fim da lista (nao mexe nos do jogo) e so sai se ainda for o ultimo
local posto = nil -- { motor, lugar }
local function por_banco()
    if not lista then return end
    pcall(function()
        local m = motor()
        local n = m:call("getDynamicMotionBankCount")
        for i = 0, n - 1 do -- ja esta la?
            local b = m:call("getDynamicMotionBank", i)
            if b and b:get_address() == lista[2]:get_address() then return end
        end
        m:call("setDynamicMotionBankCount", n + 1)
        m:call("setDynamicMotionBank", n, lista[2])
        posto = { m = m, n = n }
    end)
end
local function tirar_banco()
    local p = posto; posto = nil
    if not p then return end
    pcall(function()
        if p.m:call("getDynamicMotionBankCount") ~= p.n + 1 then return end
        local b = p.m:call("getDynamicMotionBank", p.n)
        if b and b:get_address() == lista[2]:get_address() then p.m:call("setDynamicMotionBankCount", p.n) end
    end)
end
local function tem_animacao() -- o corpo de agora tem os tres movimentos? (a Ashley jogavel, por exemplo, pode nao ter)
    local e = J.corpo:get_address()
    -- o "nao tem" vale so por 1 s: logo depois de carregar, os movimentos do Leon ainda estao sendo lidos (antes o reviver
    -- ficava desligado ate o corpo trocar de novo)
    if e == tem_mov_corpo and (tem_mov or os.clock() - tem_mov_em < 1) then return tem_mov end
    tem_mov_corpo, tem_mov, tem_mov_em = e, false, os.clock()
    pcall(function() tem_mov = tem_todas(motor(), RESERVA) end)
    so_ashley = false
    pedir_lista() -- ja deixa lida, para nao travar na hora da queda
    -- v115: na parte em que se joga com a Ashley o corpo nao tem a queda do Leon: vale a dela mesma. O banco entra para conferir; a resposta
    -- sai na volta seguinte (1 s depois), quando o jogo ja leu a lista
    if not tem_mov and lista and J.ctx:call("get_KindID") == 110000 then
        por_banco()
        pcall(function() tem_mov = tem_todas(motor(), ASHLEY) end)
        so_ashley = tem_mov
        if tem_mov and not P.fase then tirar_banco() end
    end
    return tem_mov
end
local function pesos(m, quanto) -- camadas dos bracos e da mao: 0 enquanto ele esta no chao, 1 = como o jogo tinha deixado
    if quanto < 1 and not P.pesos then
        P.pesos = {}
        for i = 1, 6 do pcall(function() P.pesos[i] = m:call("getLayer", i):call("get_BlendRate") end) end
    end
    if P.pesos then
        for i = 1, 6 do pcall(function() m:call("getLayer", i):call("set_BlendRate", quanto * (P.pesos[i] or 1.0)) end) end
        if quanto >= 1 then P.pesos = nil end
    end
end
local function tocar(l, id, quadro, mistura) l:call(ASSINATURA, A.banco, id, quadro + 0.0, mistura + 0.0, 2, 0) end
local function meu_mov(b, id) return b == A.banco and (id == A.cai or id == A.chao or id == A.sobe) end
local tirar_em = nil -- hora de tirar o banco (depois que a mistura para o movimento do jogo acabou)
local function soltar_pose()
    if not P.fase then return end
    tirar_em = os.clock() + 1.5
    pcall(function()
        local m = motor()
        pesos(m, 1.0)
        local l = m:call("getLayer", 0)
        -- devolve o movimento que o jogo tinha posto: sem isso o Leon ficaria parado no ultimo quadro ate andar
        if P.orig and meu_mov(l:call("get_MotionBankID"), l:call("get_MotionID")) then
            l:call(ASSINATURA, P.orig[1], P.orig[2], 0.0, 20.0, 2, 0)
        end
    end)
    P.fase, P.orig, P.pesos = nil, nil, nil
end
local deitado = false
local fim_no_chao = false -- morreu sem ninguem levantar: continua no chao ate a tela de game over
local chao_corpo = nil    -- em qual corpo: o que volta do game over e outro, e nao pode deitar
local function pose()
    if not J.ctx then P.fase, P.pesos, P.orig = nil, nil, nil; deitado = false; return end
    local quer = ((estado == 1 or fim_no_chao) and "chao") or (P.fase and estado == 0 and P.fase ~= "levanta" and "levantar") or nil
    if estado == 2 and not fim_no_chao then
        if P.fase then pcall(function() pesos(motor(), 1.0) end); P.fase, P.orig, P.pesos = nil, nil, nil end -- quem anima agora e a morte do jogo
        deitado = false
        return
    end
    if quer == "chao" and (algum(ESPERA_DEITAR) or (not P.fase and J.ctx:call("get_IsGround") ~= true and os.clock() - P.t0 < 3)) then
        if P.fase then P.fase = "espera"; pcall(function() pesos(motor(), 1.0) end); P.pesos = nil end
        deitado = false
        return
    end
    local m = motor()
    local l = m:call("getLayer", 0)
    local b, id = l:call("get_MotionBankID"), l:call("get_MotionID")
    local meu = meu_mov(b, id)
    if not meu then P.orig = { b, id } end
    if quer == "chao" then
        if not P.fase or P.fase == "espera" then
            local de_novo = P.fase == "espera"
            if not de_novo then
                -- a lista da Ashley fica pronta no quadro seguinte; se nao vier em 0,4 s, vai a queda do Leon mesmo
                por_banco(); tirar_em = nil
                P.pedi = P.pedi or os.clock()
                local ok, tem = pcall(tem_todas, m, ASHLEY)
                if not (ok and tem) and lista and os.clock() - P.pedi < (so_ashley and 1.5 or 0.4) then return end
                A = (ok and tem or so_ashley) and ASHLEY or RESERVA
                P.pedi = nil
            end
            P.fase, P.t = de_novo and "chao" or "cai", os.clock()
            tocar(l, de_novo and A.chao or A.cai, 0, 12)
            L(de_novo and "de volta ao chao" or A == ASHLEY and "caindo (Ashley)" or "caindo (Leon)")
        elseif P.fase == "cai" and os.clock() - P.t > A.t_cai then
            P.fase = "chao"; tocar(l, A.chao, 0, 12)
        elseif not meu then -- o jogo trocou o movimento (reacao, respiracao...): volta para o chao
            if P.fase == "cai" then tocar(l, A.cai, math.min(A.t_cai * 60 - 5, (os.clock() - P.t) * 60), 6) else tocar(l, A.chao, 0, 6) end
        elseif P.fase == "chao" and l:call("get_Frame") > l:call("get_EndFrame") - 3 then tocar(l, A.chao, 0, 12) end
        pesos(m, 0.0)
        deitado = true
        return
    end
    if quer == "levantar" then P.fase, P.t = "levanta", os.clock(); tocar(l, A.sobe, 0, 10); L("levantando") end
    if P.fase == "levanta" then
        pesos(m, math.max(0, math.min(1, (os.clock() - P.t - A.braco) / 0.5)))
        if not meu and quer ~= "levantar" and os.clock() - P.t > 0.2 then pesos(m, 1.0); P.fase, P.orig = nil, nil; tirar_em = os.clock() + 1.5 -- o jogo ja seguiu a vida
        elseif os.clock() - P.t > A.t_sobe or algum(ESPERA_DEITAR) then soltar_pose() end
        deitado = P.fase ~= nil and os.clock() - P.t < A.preso
    end
end

-- ===== mudancas de estado =====
local function cair()
    letal = false
    local _, _, tempo = valendo()
    estado, queda, resto, resto_ini = 1, numero_novo(), tempo, tempo
    P.pedi, cair_ja = nil, nil
    pcall(function() if J.hp:call("get_CurrentHitPoint") > 1 then J.hp:call("set_CurrentHitPoint", 1) end end)
    os_dois_desde, lev_prog_dele, lev_em, P.t0 = nil, 0, -10, os.clock()
    L("cai (queda " .. queda .. "), " .. tempo .. " s")
end
local function levantar(motivo)
    estado, letal, os_dois_desde, resgate = 0, false, nil, nil
    protegido_ate = os.clock() + PROTEGIDO + (P.fase and A.preso or 0) -- os segundos valem depois de ele ficar de pe
    pcall(function()
        local max, cur = J.hp:call("get_DefaultHitPoint"), J.hp:call("get_CurrentHitPoint")
        local quer = math.max(1, math.floor(max * VIDA))
        if cur < quer then J.hp:call("recovery", quer - cur) end
    end)
    L("de pe: " .. motivo)
end
local function morrer(motivo, id)
    if estado == 2 then return end
    fim_no_chao = estado == 1
    chao_corpo = J.corpo and J.corpo:get_address()
    estado, letal, os_dois_desde = 2, false, nil
    go_id, go_em = id or numero_novo(), os.clock()
    fim = { motivo = motivo, desde = os.clock() }
    L("game over: " .. motivo .. " (" .. go_id .. ")")
end
-- leva o pedido de game over ate o fim, esperando a hora em que o jogo aceita. Duas formas, uma de reserva da outra:
-- a morte normal com a animacao do jogo (requestDead) e o pedido direto (requestGameOver, a funcao que todo game over usa).
-- Quem ja esta no chao comeca pelo pedido direto, para nao levantar so para cair de novo.
local function pedir(direto)
    local ok, e = pcall(function()
        pedido_meu = true
        if direto then unico("chainsaw.CharacterManager"):call("requestGameOver", 1, 1) -- tela "voce morreu", causa normal
        else J.hp:call("set_CurrentHitPoint", 0); J.head:call("requestDead", 1, nil) end -- 1 = morte normal
    end)
    pedido_meu = false
    L((direto and "game over pedido direto: " or "morte pedida: ") .. (ok and "ok" or tostring(e):sub(1, 120)))
end
local function seguir_fim()
    if game_over_do_jogo() then fim = nil; return end
    local agora = os.clock()
    if not fim.pedido then
        -- cutscene, pausa, area carregando, porta...: espera acabar (o aviso fica na tela)
        if em_cena() or pausado() or not area_ok() or (coop_teleportando and coop_teleportando()) or algum({ "get_IsEventLocked", "get_IsDoorPass" }) then fim.desde = agora; return end
        if algum({ "get_IsJacked" }) and agora - fim.desde < 6 then return end
        trava(false)
        fim.pedido, fim.direto = agora, fim_no_chao
        pedir(fim.direto)
    elseif pausado() then return
    elseif not fim.reserva and agora - fim.pedido > 7 then
        fim.reserva = agora
        fim_no_chao = false
        pedir(not fim.direto)
    elseif fim.reserva and agora - fim.reserva > 7 then
        -- o jogo recusou as duas formas: ninguem fica preso no chao
        L("o jogo nao aceitou o game over, devolvi a vida")
        pcall(function() J.head:call("cancelDead") end)
        fim = nil
        levantar("game over recusado")
    end
end

local function zerar(motivo)
    if J.hp then trava(false) else minha_trava, trava_end = false, nil end
    if estado ~= 0 then L("zerado: " .. motivo) end
    estado, letal, fim, os_dois_desde, sem_corpo_desde, em_pe_desde = 0, false, nil, nil, nil, nil
    if J.ctx then soltar_pose() end
    agarrao, bloqueio, cair_ja, resgate, no_ar = nil, nil, nil, nil, nil
    if not J.ctx then posto = nil end -- o corpo sumiu com o banco
    P.fase, P.orig, P.pesos, deitado, fim_no_chao = nil, nil, nil, false, false
end

-- ===== mortes que nao passam pela vida (v87) =====
-- O inimigo solta o Leon. E o caminho do proprio jogo: tira a reserva dele sobre o jogador e avisa "onRejectGrapple", que
-- encerra a acao do inimigo e solta o corpo do Leon. Se nao soltar, tenta de novo; em 9 s desiste e vale o game over de antes.
local function soltar_agarrao()
    local a, agora = agarrao, os.clock()
    if not a then return end
    local preso = algum({ "get_IsJacked" })
    if a.vezes > 0 and not preso then a.livre = a.livre or agora else a.livre = nil end
    if a.livre and estado ~= 2 then
        -- solto. O inimigo tambem tem de sair da acao de matar: se ficou nela, pede o fim da acao (sem isso ele ficaria parado)
        if agora - a.livre < 1 or agora - a.tentou < 1 then return end
        local ainda = false
        pcall(function() ainda = a.acao ~= nil and a.fins < 6 and a.ctx:call("get_HeadUpdater"):call("get_CurrentAction") == a.acao end)
        if not ainda then agarrao = nil; return end
        a.fins, a.tentou = a.fins + 1, agora
        pcall(function() a.ctx:call("get_HeadUpdater"):call("get_ActionState"):call("requestActionEnd") end)
        L("o inimigo ainda estava na cena, pedi o fim dela (" .. a.fins .. ")")
        return
    end
    if estado == 2 then if agora - a.em > 12 then agarrao = nil end; return end
    if preso and agora - a.em > 9 then
        a.desisti = true
        L("o inimigo nao soltou o Leon em 9 s: vale a morte do jogo")
        morrer("agarrao que nao soltou")
        return
    end
    if a.vezes > 0 and (not preso or agora - a.tentou < 0.7) then return end
    a.vezes, a.tentou = a.vezes + 1, agora
    local ok, e = pcall(function()
        local h = a.ctx:call("get_HeadUpdater")
        local info = h:call("get_ActionDriver"):call("getOccupiedActionInfo", 1) -- 1 = agarrao
        local acao = info:call("get_Action")
        if a.vezes == 1 then a.acao = h:call("get_CurrentAction") end
        info:call("requestUnlock")
        h:call("onRejectGrapple", acao)
        a.hp:call("set_Invincible", false) -- a cena da morte deixa o inimigo invencivel
    end)
    L("mandei soltar (" .. a.vezes .. "): " .. (ok and "ok" or tostring(e):sub(1, 120)))
end
-- lugar com chao ao lado do parceiro, ou nil
local function lugar_do_parceiro()
    local d, r = dele()
    if not (d and d[2] == 0 and r and r.x and coop_teleportar and coop_chao and J.ctx) then return nil end
    local p = J.ctx:call("get_Position")
    if (r.x - p.x) ^ 2 + (r.z - p.z) ^ 2 > 60 * 60 then return nil end
    for _, o in ipairs({ { 0.8, 0 }, { -0.8, 0 }, { 0, 0.8 }, { 0, -0.8 }, { 0, 0 } }) do
        local y = coop_chao(r.x + o[1], r.y, r.z + o[2], 1)
        if y and math.abs(y - r.y) < 0.5 then return { r.x + o[1], y + 0.02, r.z + o[2] } end
    end
end
local function pode_resgatar()
    local agora, n = os.clock(), 0
    for _, t in ipairs(resgates) do if agora - t < 30 then n = n + 1 end end
    return n < 3 and not algum({ "get_IsJacked" }) and lugar_do_parceiro() ~= nil
end
local function resgatar()
    if not resgate then return end
    local indo = coop_teleportando and coop_teleportando()
    if resgate.foi then -- (outro teleporte entrou por cima do meu: o aviso de fim nao vem mais)
        if not indo and os.clock() - resgate.desde > 1 then resgate = nil end
        return
    end
    -- outro script (limbo, F5) ja esta levando o Leon: espera, e se ele chegou no chao nao precisa mais de mim
    if indo then resgate.desde, resgate.outro = os.clock(), true; return end
    if resgate.outro and J.ctx:call("get_IsGround") == true then resgate = nil; return end
    local l = lugar_do_parceiro()
    if l and not (coop_teleportando and coop_teleportando()) and coop_teleportar(l[1], l[2], l[3], "cai num buraco", function(deu)
        resgate = nil
        if not deu and estado == 1 then morrer("sem chao") end
    end, 10, true) then
        resgate.foi = true
        resgates[#resgates + 1] = os.clock(); if #resgates > 3 then table.remove(resgates, 1) end
    elseif os.clock() - resgate.desde > 3 then resgate = nil; morrer("sem chao") end
end

-- ===== quem levanta =====
local lev = { id = nil, desde = nil, prog = 0, solto = false, feito_em = nil }
local perto_dele = false
local function dist_dele(r)
    local ok, h, dy, olha = pcall(function()
        local p, z = J.ctx:call("get_Position"), J.corpo:call("get_Transform"):call("get_AxisZ")
        local dx, dz = r.x - p.x, r.z - p.z
        local h = math.sqrt(dx * dx + dz * dz)
        return h, r.y - p.y, h < 0.7 or (dx * z.x + dz * z.z) / h > 0.3
    end)
    if ok then return h, dy, olha end
end
local function apertando()
    if coop_menu_aberto or os.clock() < (coop_chat_ate or 0) then return false end
    local ok, v = pcall(function() return J.head:call("get_Command"):call("isDown(System.UInt32)", INTERAGIR) == true end)
    return ok and v
end
local function largar() lev.desde, lev.prog = nil, 0 end
local function levantar_outro()
    local d, r = dele()
    local liga = valendo()
    perto_dele = false
    if lev.feito_em then
        -- fica avisando "100" ate o jogo dele responder (ou 8 s)
        if not d or (d[3] == lev.id and d[2] == 1 and os.clock() - lev.feito_em < 8) then return end
        lev.feito_em, lev.id = nil, nil; largar()
    end
    if not (liga and d and d[2] == 1 and estado == 0 and J.ctx) then lev.id, lev.solto = nil, false; largar(); return end
    if lev.id ~= d[3] then lev.id, lev.solto = d[3], false; largar() end
    local h, dy, olha = dist_dele(r)
    if not h or h > PERTO + 0.7 or math.abs(dy) > 1.2 then lev.solto = false; largar(); return end
    local aperta = apertando()
    if not aperta then lev.solto = true end
    if h > PERTO or not olha or pausado() or em_cena() or algum(NAO_LEVANTA_OUTRO) then
        if aperta then lev.solto = false end -- apertou para outra coisa
        largar(); return
    end
    perto_dele = true
    if not aperta then largar(); return end
    if not lev.solto then return end -- ja vinha segurando de longe (porta, item): precisa apertar aqui
    lev.desde = lev.desde or os.clock()
    lev.prog = math.min(100, math.floor((os.clock() - lev.desde) / SEGURAR * 100))
    if lev.prog >= 100 then lev.feito_em = os.clock(); L("levantei o parceiro (queda " .. lev.id .. ")") end
end

-- ===== pacote =====
coop_extras = coop_extras or {}
coop_extras.rvo = function() if sessao() == "hospedar" then return { cfg.reviver and 1 or 0, cfg.junto and 1 or 0, cfg.tempo } end end
coop_extras.rv = function()
    local idade = go_id and math.floor((os.clock() - go_em) * 10) / 10 or 0
    return { VERSAO, estado, queda, math.max(0, math.floor(resto * 10)), lev.prog > 0 and lev.id or 0, lev.prog, idade < 60 and go_id or 0, idade }
end

-- ===== todo quadro =====
local ultimo = os.clock()
local function quadro()
    local agora = os.clock()
    local dt = math.max(0, math.min(0.25, agora - ultimo))
    ultimo = agora
    local tem = ler_leon()
    tem_quadro = tem
    local reviver, junto, _ = valendo()
    local d = dele()
    if trava_end and J.hp_end and trava_end ~= J.hp_end then minha_trava, trava_end = false, nil end -- corpo novo
    if tem and coop_leon_pronto then coop_leon_pronto(J.ctx) end -- comeca a contar assim que o corpo aparece
    if fim_no_chao and (not tem or J.corpo:get_address() ~= chao_corpo) then
        fim_no_chao, deitado, posto, tirar_em = false, false, nil, nil
        P.fase, P.orig, P.pesos, P.pedi = nil, nil, nil, nil
    end

    -- game over do meu jogo (qualquer motivo)
    local work = game_over_do_jogo()
    if work and not viu_work and estado ~= 2 then
        estado, letal = 2, false
        go_id, go_em = numero_novo(), agora
        L("game over do jogo (" .. go_id .. "): morte " .. (TIPO_MORTE[tipo_visto] or tipo_visto) .. ", ultimo golpe " .. ultimo_golpe .. ", trava " .. (sem_trava and "desligada: " .. sem_trava or "ligada") .. ", causa " .. ultima_causa)
    end
    viu_work = work

    -- game over do parceiro
    if d then
        local id, idade = num(d[7]), num(d[8])
        if primeiro then primeiro = false; go_dele = id ~= 0 and id or nil -- aconteceu antes de eu chegar
        elseif id ~= 0 and id ~= go_dele then
            go_dele = id
            if id == go_id then -- e o meu, voltando
            elseif estado == 2 or work or not tem or agora - idade < carregou_em + 0.5 then L("game over do parceiro: eu ja estava em um, ou ja recarreguei depois dele")
            elseif junto and idade < 60 then morrer("parceiro", id) end
        end
    end

    if not tem then
        -- sem corpo (carregando): so vale para de pe e caido; o game over continua valendo ate o save carregar
        letal = false
        sem_corpo_desde = sem_corpo_desde or agora
        if estado == 1 and agora - sem_corpo_desde > 1 then zerar("sem corpo") end
        return
    end
    sem_corpo_desde = nil

    soltar_agarrao()
    if estado == 2 then
        trava(false)
        if fim then seguir_fim(); return end
        -- o jogo voltou (continuar, carregar...) e o Leon esta vivo: de pe de novo
        local vivo = not work and J.hp:call("get_CurrentHitPoint") > 0 and J.head:call("get_IsGameOver") ~= true and J.ctx:call("get_DeadType") == 0
        if not vivo then em_pe_desde = nil else
            em_pe_desde = em_pe_desde or agora
            if agora - em_pe_desde > 3 then zerar("de volta ao jogo") end
        end
        return
    end

    if estado == 1 then
        trava(true)
        letal, cair_ja = false, nil
        -- caiu do chao depois de cair (beirada, ponte): 2 s no ar e nada embaixo
        if not resgate and J.ctx:call("get_IsGround") ~= true and not (coop_teleportando and coop_teleportando()) and not algum({ "get_IsJacked", "get_IsLadder" }) then
            no_ar = no_ar or agora
            if agora - no_ar > 2 then
                no_ar = nil
                local p = J.ctx:call("get_Position")
                if coop_chao and coop_chao(p.x, p.y, p.z, 6) == nil and pode_resgatar() then resgate = { desde = agora } end
            end
        else no_ar = nil end
        resgatar()
        if estado ~= 1 then return end
        pcall(function() J.head:call("requestRestrictionOpenInventory") end) -- nao se cura sozinho no chao
        if em_cena() then levantar("cutscene"); return end
        if d and not reviver then levantar("o host desligou"); return end
        local levantando = false
        if d and d[5] == queda then
            if d[6] >= 100 then levantar("o parceiro me levantou"); return end
            if d[6] > lev_prog_dele then lev_em = agora end
            lev_prog_dele = d[6]
            levantando = agora - lev_em < 1 and d[6] > 0
        else lev_prog_dele = 0 end
        if not levantando then resto = resto - dt end -- com ele levantando, o tempo espera
        if d and d[2] == 1 then os_dois_desde = os_dois_desde or agora else os_dois_desde = nil end
        if os_dois_desde and agora - os_dois_desde > 1.5 then morrer("os dois cairam")
        elseif resto <= 0 then resto = 0; morrer("tempo") end
        return
    end

    -- v111: a vida acabou numa cena de morte e a tela de morte nao veio (a cena travou no meio): pede a tela direto. Nunca fica parado
    if J.hp:call("get_CurrentHitPoint") > 0 or em_cena() or pausado() or game_over_do_jogo() then sem_vida_desde = nil
    else
        sem_vida_desde = sem_vida_desde or agora
        if agora - sem_vida_desde > 12 then sem_vida_desde = agora; L("12 s sem vida e sem tela de morte"); trava(false); pedir(true) end
    end

    -- de pe
    if cair_ja and J.hp:call("get_CurrentHitPoint") > 0 and not work then L("virou queda: " .. cair_ja); trava(true); cair(); return end
    cair_ja = nil
    if letal and minha_trava then cair(); return end
    letal = false
    local tipo = J.ctx:call("get_DeadType") or 0
    if tipo ~= tipo_visto then
        tipo_visto = tipo
        if tipo ~= 0 then
            L(string.format("morte do jogo: %s, vida %s, trava %s, agarrado %s, ultimo golpe %s", TIPO_MORTE[tipo] or tipo, tostring(J.hp:call("get_CurrentHitPoint")), sem_trava or "ligada", tostring(algum({ "get_IsJacked" })), ultimo_golpe))
        end
    end
    local nao = not d and "sem parceiro" or not reviver and "reviver desligado" or d[2] ~= 0 and "parceiro no chao ou em game over" or work and "game over" or J.hp:call("get_CurrentHitPoint") <= 0 and "sem vida"
        or em_cena() and "cutscene" or algum(NAO_CAI) and "veiculo ou evento" or not tem_animacao() and "corpo sem animacao" or nil
    if nao ~= sem_trava then sem_trava = nao; L("trava " .. (nao and "desligada: " .. nao or "ligada")) end
    trava(not nao or agora < protegido_ate)
    if tirar_em and agora > tirar_em and not P.fase then tirar_em = nil; tirar_banco() end
end

-- ===== ganchos (todos olham so para o meu Leon e nao fazem nada fora de hora) =====
local ganchos = {}
local function gancho(tipo, metodo, np, antes, depois)
    local ok, e = pcall(function()
        for _, m in ipairs(sdk.find_type_definition(tipo):get_methods()) do
            if m:get_name() == metodo and m:get_num_params() == np then sdk.hook(m, antes, depois or function(r) return r end); return end
        end
        error("nao achei")
    end)
    ganchos[#ganchos + 1] = metodo .. " " .. (ok and "ok" or tostring(e))
end
local PULAR = sdk.PreHookResult and sdk.PreHookResult.SKIP_ORIGINAL
local function inteiro(v) return sdk.to_int64(v) & 0xFFFFFFFF end
-- v87: comeco da cena em que um inimigo mata o Leon. O jogo ia zerar a vida e reservar o game over
-- aqui: com o tipo da tela trocado so durante esta funcao ele nao zera a vida, e a reserva e pulada. O resto roda inteiro.
local na_cena = nil
gancho("chainsaw.BehaviorTreeAction_MFSM_GoGameOver", "start", 1, function(args)
    if na_cena then return end
    if not PULAR or not segura() then bloqueio = nil; return end
    pcall(function()
        local a = sdk.to_managed_object(args[2])
        local tela, causa = a:get_field("GameOverType"), a:get_field("GameOverCause")
        if (tela ~= 1 and tela ~= 4) or not morte_por_vida(causa) then bloqueio = nil; return end
        a:set_field("GameOverType", 4)
        na_cena = { a = a, tela = tela, causa = causa }
    end)
end, function(ret)
    local n = na_cena
    na_cena = nil
    if n then
        pcall(function() n.a:set_field("GameOverType", n.tela) end)
        pcall(function()
            local c = n.a:call("get_Context")
            agarrao = { ctx = c:add_ref(), hp = c:call("get_HitPoint"):add_ref(), causa = n.causa, em = os.clock(), vezes = 0, tentou = 0, fins = 0 }
            bloqueio = { n.causa, os.clock() + 30 }
        end)
        if estado == 0 then cair_ja = "agarrao que acabou com a vida, causa " .. n.causa end
    end
    return ret
end)
gancho("chainsaw.CharacterManager", "reserveGameOver", 1, function() if na_cena then return PULAR end end)
-- o game over em si: se esta morte virou queda, nao vale
gancho("chainsaw.CharacterManager", "requestGameOver", 2, function(args)
    local causa = inteiro(args[4])
    if pedido_meu then return end
    ultima_causa = causa
    if PULAR and bloqueio and estado ~= 2 and not (agarrao and agarrao.desisti) and causa == bloqueio[1] and os.clock() < bloqueio[2] then return PULAR end
end)
-- o corpo do Leon cortado ao meio ou sem cabeca, no meio da cena
gancho("chainsaw.PlayerBodyUpdater", "requestBodyCut", 2, function() if PULAR and (estado == 1 or cair_ja) then return PULAR end end)
-- morte pedida direto pelo cenario ou pela queda (buraco, ponte, beirada...)
gancho("chainsaw.PlayerHeadUpdater", "requestDead", 2, function(args)
    if not PULAR or pedido_meu or not segura() or sdk.to_int64(args[2]) ~= J.head:get_address() then return end
    local ok, pula = pcall(function()
        local tipo = inteiro(args[3])
        if tipo < 1 or tipo > 12 or TIPO_HITKILL[tipo] or J.hp:call("get_CurrentHitPoint") <= 0 then return false end
        if resgate then return true end -- ja estou saindo daqui
        if tipo == 6 and not (coop_teleportando and coop_teleportando()) then
            if not pode_resgatar() then return false end
            resgate = { desde = os.clock() }
        end
        if estado == 0 then cair_ja = "morte do cenario, " .. (TIPO_MORTE[tipo] or tipo) end
        return true
    end)
    if ok and pula then return PULAR end
end)
-- golpe que tiraria toda a vida
gancho("chainsaw.HitPoint", "addDamage", 1, function(args)
    if estado ~= 0 or not J.hp or sdk.to_int64(args[2]) ~= J.hp_end then return end
    pcall(function()
        local dano = sdk.to_int64(args[3]) & 0xFFFFFFFF
        if dano >= 0x80000000 then dano = 0x100000000 - dano end
        local cur = J.hp:call("get_CurrentHitPoint")
        ultimo_golpe = os.date("%H:%M:%S") .. " -" .. dano .. " de " .. cur
        if dano >= J.hp:call("get_DefaultHitPoint") then dano_grande_em = os.clock() end
        if not minha_trava or trava_end ~= J.hp_end then return end
        if cur > 0 and dano >= cur and J.hp:call("get_NoDamage") ~= true and not trava_do_jogo() and os.clock() >= protegido_ate then letal = true end
    end)
end)
-- o jogo tem uma segunda chance propria (com pouca folga, um golpe deixa em 1 de vida sem matar). Ela so acontece se a conta
-- der morte, entao a trava sai durante essa conta e volta logo depois
local tirei = false
gancho("chainsaw.PlayerBodyHitDriver", "onCalculateDamage", 2, function(args)
    tirei = false
    if not minha_trava or estado ~= 0 then return end
    pcall(function() if J.hp and trava_end == J.hp_end and not trava_do_jogo() then J.hp:call("set_NoDeath", false); tirei = true end end)
end, function(r)
    if tirei then tirei = false; pcall(function() J.hp:call("set_NoDeath", true) end) end
    return r
end)
-- caido (e nos 3 s depois de levantar) os golpes e agarroes passam direto
local ignora, meu_hit, meu_hit_corpo = false, nil, nil
gancho("chainsaw.HitController", "get_Invincible", 0, function(args)
    ignora = false
    if not (estado == 1 or fim_no_chao or os.clock() < protegido_ate) or not J.corpo then return end
    pcall(function()
        local c = J.corpo:get_address()
        if c ~= meu_hit_corpo then
            local h = J.corpo:call("getComponent(System.Type)", sdk.typeof("chainsaw.HitController"))
            meu_hit_corpo, meu_hit = c, h and h:get_address() or nil
        end
        ignora = meu_hit ~= nil and sdk.to_int64(args[2]) == meu_hit
    end)
end, function(r)
    if ignora then ignora = false; return sdk.to_ptr(1) end
    return r
end)
-- no chao so a camera obedece (o agarrao fica livre: ele precisa dos botoes para se soltar)
local corta = nil
gancho("share.hid.KeyAssign", "update", 2, function(args)
    corta = nil
    if not deitado or not J.head then return end
    pcall(function()
        local k = J.head:call("get_KeyAssign")
        if k and sdk.to_int64(args[2]) == k:get_address() then corta = sdk.to_managed_object(args[4]) end
    end)
end, function(r)
    if corta then
        local c = corta; corta = nil
        local ok, v = pcall(function() return c:call("getVec2(System.UInt32)", OLHAR) end)
        pcall(function() c:call("reset") end)
        if ok and v then pcall(function() c:call("setValue(System.UInt32, via.vec2)", OLHAR, v) end) end
    end
    return r
end)
L("ganchos: " .. table.concat(ganchos, ", "))

local erro_em = -100
local function seguro(nome, f)
    local ok, e = pcall(f)
    if not ok and os.clock() - erro_em > 5 then erro_em = os.clock(); L("erro " .. nome .. ": " .. tostring(e):sub(1, 200)) end
end
re.on_pre_application_entry("UpdateMotion", function()
    if estado ~= 1 and not fim_no_chao and not P.fase then deitado = false; return end
    seguro("pose", pose)
end)
re.on_script_reset(function() pcall(function() if ler_leon() then trava(false); soltar_pose() end end) end)
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    if coop_reset_manual and estado ~= 0 then return end -- o botao "Reiniciar o co-op" levantava quem estava caido
    ler_leon(); zerar("save carregado")
    carregou_em = os.clock()
    -- um save automatico pode ter sido feito com alguem no chao, com 1 de vida
    pcall(function()
        if J.hp and J.hp:call("get_CurrentHitPoint") == 1 then J.hp:call("recovery", math.floor(J.hp:call("get_DefaultHitPoint") * VIDA) - 1) end
    end)
    lev = { id = nil, desde = nil, prog = 0, solto = false, feito_em = nil }
end
-- para os outros scripts
function coop_caido() return estado == 1 end
function coop_resgatando() return resgate ~= nil and estado ~= 2 end -- o coop_limbo espera
function coop_parceiro_caido() local d = dele(); return d ~= nil and d[2] == 1 end

-- ===== tela =====
local function nome_dele(r)
    if coop_nome_dele and #coop_nome_dele > 0 then return coop_nome_dele end
    if r and type(r.nm) == "string" and #r.nm > 0 then return coop_cortar and coop_cortar(r.nm, 16) or r.nm:sub(1, 16) end
    return TR("Seu parceiro", "Your partner")
end
-- v106: aviso novo, no estilo da placa do nome: faixa escura que some nas pontas, numero grande, linha fina que encolhe para o
-- meio. As cores sao as que o reviver ja usava (vermelho e verde claros). Tudo entra, muda e sai aos poucos.
local VERMELHO, VERDE = { 230, 90, 90 }, { 102, 221, 102 }
local longe_ate, longe_visto = 0, 0
local mostrar, marcador, pintar, esconder
do
    local F = {}
    local function fonte(nome, arq, tam) pcall(function() F[nome] = { imgui.load_font(arq, tam), tam } end) end
    fonte("num", "coop_placa_b.ttf", 54); fonte("tit", "coop_placa_b.ttf", 24); fonte("txt", "coop_placa_sb.ttf", 18); fonte("mar", "coop_placa_b.ttf", 26)
    local function com(f, tam, faz, txt)
        local e = F[f]
        if e and e[1] then
            imgui.push_font(coop_fonte and coop_fonte(e[1], txt) or e[1], tam or e[2]) -- v119: chines
            local ok, a, b = pcall(faz)
            imgui.pop_font()
            if ok then return a, b end
        else return faz() end
    end
    local function medir(f, txt, tam) return com(f, tam, function() local t = imgui.calc_text_size(txt); return t.x, t.y end, txt) end
    local function abgr(a, c)
        a = math.max(0, math.min(255, math.floor(a)))
        return (a << 24) | (math.floor(c[3]) << 16) | (math.floor(c[2]) << 8) | math.floor(c[1])
    end
    local PRETO, BRANCO, CINZA, FUNDO = { 0, 0, 0 }, { 255, 255, 255 }, { 208, 204, 204 }, { 12, 10, 10 }
    local function escrever(f, txt, cx, y, a, c, tam)
        local w, h = medir(f, txt, tam)
        local x = math.floor((cx - (w or 0) / 2) + 0.5)
        y = math.floor(y + 0.5)
        com(f, tam, function()
            draw.text(txt, x + 1, y + 2, abgr(a * 0.55, PRETO))
            draw.text(txt, x + 1, y + 1, abgr(a * 0.8, PRETO))
            draw.text(txt, x, y, abgr(a, c))
        end, txt)
        return w or 0, h or 0
    end
    -- cheia no meio e some nas duas pontas
    local function faixa(cx, y, w, h, c, a_max, passos, cheio)
        local x = cx - w / 2
        for i = 0, passos - 1 do
            local x0, x1 = math.floor(x + w * i / passos), math.floor(x + w * (i + 1) / passos)
            local k = math.min(1, (1 - math.abs((i + 0.5) / passos * 2 - 1)) * cheio)
            local a = a_max * k * k * (3 - 2 * k)
            if a >= 1 and x1 > x0 then draw.filled_rect(x0, y, x1 - x0, h, abgr(a, c)) end
        end
    end
    -- faixa escura com as bordas de cima e de baixo tambem macias
    local function fundo(cx, y, w, h, a)
        local n = 9
        y, h = math.floor(y), math.floor(h)
        for i = 1, n do
            local k = i / (n + 1)
            k = a * k * k * (3 - 2 * k)
            faixa(cx, y - n * 3 + (i - 1) * 3, w, 3, FUNDO, k, 32, 1.15)
            faixa(cx, y + h + (n - i) * 3, w, 3, FUNDO, k, 32, 1.15)
        end
        faixa(cx, y, w, h, FUNDO, a, 64, 1.15)
    end
    local function perto(v, alvo, dt, vel) return v + (alvo - v) * (1 - math.exp(-dt * vel)) end

    local lugar = { baixo = { a = 0 }, cima = { a = 0 }, corpo = { a = 0 } }
    local ultimo_t = os.clock()
    -- p = { titulo, texto, parte (0 a 1), cor, seg (numero grande ou nil) }
    function mostrar(onde, p) lugar[onde].quer = p end
    function marcador(x, y, seg, cor, parte) lugar.corpo.quer = { x = x, y = y, seg = seg, cor = cor, parte = parte } end
    function esconder() for _, l in pairs(lugar) do l.a, l.p, l.quer, l.W = 0, nil, nil, nil end; ultimo_t = os.clock() end
    local function andar(l, dt)
        local q = l.quer
        l.quer = nil
        if q then
            if not l.p or l.a < 0.02 then l.parte, l.cor, l.a = q.parte, { q.cor[1], q.cor[2], q.cor[3] }, 0 end
            l.p = q
            l.a = math.min(1, l.a + dt / 0.28)
            l.parte = perto(l.parte, q.parte, dt, 10)
            for i = 1, 3 do l.cor[i] = perto(l.cor[i], q.cor[i], dt, 8) end
        elseif l.p then
            l.a = l.a - dt / 0.35
            if l.a <= 0 then l.a, l.p, l.W = 0, nil, nil end
        end
        return l.p ~= nil and l.a > 0
    end
    -- nos ultimos 5 segundos o numero cresce de leve a cada virada e volta
    local function pulso(seg)
        if seg > 5 or seg <= 0 then return 0 end
        local f = math.ceil(seg) - seg
        return math.max(0, 1 - f / 0.45) ^ 2
    end
    local function aviso(l, tela, alto, dt)
        local p, k = l.p, l.a * l.a * (3 - 2 * l.a)
        local S = math.max(0.8, math.min(2, tela.y / 1080))
        local a = 255 * k
        local cx, y = tela.x / 2, tela.y * alto + (1 - k) * 12 * S
        local tn, tt, tx = 54 * S, 24 * S, 18 * S
        local w1, h1 = medir("tit", p.titulo, tt)
        local w2, h2 = medir("txt", p.texto, tx)
        l.W = perto(l.W or 0, math.max(w1 or 0, w2 or 0, 260 * S), l.W and dt or 9, 9) -- a largura tambem muda aos poucos
        local W = l.W
        local hn = p.seg and select(2, medir("num", "0", tn)) or 0
        local H = hn + h1 + h2 + 16 * S
        fundo(cx, y + 4 * S, W + 300 * S, H - 8 * S, a * 0.55)
        if p.seg then
            local g = pulso(p.seg)
            local t2 = tn * (1 + 0.14 * g)
            local claro = {}
            for i = 1, 3 do claro[i] = l.cor[i] + (255 - l.cor[i]) * (0.25 + 0.35 * g) end
            escrever("num", tostring(math.ceil(p.seg)), cx, y - (t2 - tn) / 2, a, claro, t2)
        end
        escrever("tit", p.titulo, cx, y + hn, a, BRANCO, tt)
        -- linha fina: o que falta (ou o quanto ja levantou), sempre do meio para as pontas
        local ly, lw = math.floor(y + hn + h1 + 6 * S), W + 60 * S
        faixa(cx, ly, lw, 2, BRANCO, a * 0.16, 36, 2.0)
        local parte = math.max(0, math.min(1, l.parte))
        if parte > 0.004 then
            faixa(cx, ly, lw * parte, 2, l.cor, a, 44, 2.6)
            faixa(cx, ly, lw * parte * 0.9, 1, { 255, 226, 226 }, a * 0.55, 30, 1.8)
            faixa(cx, ly + 2, lw * parte * 0.95, 2, l.cor, a * 0.30, 30, 1.8)
            faixa(cx, ly - 2, lw * parte * 0.95, 2, l.cor, a * 0.18, 30, 1.8)
        end
        escrever("txt", p.texto, cx, ly + 7 * S, a, CINZA, tx)
    end
    local function no_corpo(l, tela)
        local p, k = l.p, l.a * l.a * (3 - 2 * l.a)
        local S = math.max(0.8, math.min(2, tela.y / 1080))
        local a, t = 255 * k, 26 * S
        local _, h = medir("mar", "0", t)
        h = h or t
        local y = p.y - h / 2
        fundo(p.x, y + 4 * S, 130 * S, h - 6 * S, a * 0.5)
        local claro = {}
        for i = 1, 3 do claro[i] = l.cor[i] + (255 - l.cor[i]) * 0.35 end
        escrever("mar", tostring(math.ceil(p.seg)), p.x, y, a, claro, t)
        local ly = math.floor(y + h + 1)
        faixa(p.x, ly, 74 * S, 2, BRANCO, a * 0.16, 20, 2.0)
        if l.parte > 0.01 then faixa(p.x, ly, 74 * S * math.min(1, l.parte), 2, l.cor, a, 24, 2.4) end
    end
    function pintar()
        local agora = os.clock()
        local dt = math.max(0, math.min(0.1, agora - ultimo_t))
        ultimo_t = agora
        local tela = imgui.get_display_size()
        if andar(lugar.corpo, dt) then no_corpo(lugar.corpo, tela) end
        if andar(lugar.baixo, dt) then aviso(lugar.baixo, tela, 0.66, dt) end
        if andar(lugar.cima, dt) then aviso(lugar.cima, tela, 0.07, dt) end
    end
end
-- v106: o tempo que falta para o parceiro. O pacote dele chega umas 30 vezes por segundo e ja vem com o atraso da internet: aqui
-- conta sozinho entre um pacote e outro e desconta a viagem, para os dois lerem o mesmo numero.
local FD = { id = nil, v = 0, t = 0, ini = 30, visto = nil, ping = 0, ping_em = -10 }
local function falta_dele(d, tempo, parado)
    local agora = os.clock()
    if agora - FD.ping_em > 3 then
        FD.ping_em = agora
        pcall(function() local p = json.load_file("coop/ping.json"); FD.ping = p and type(p.ping) == "number" and math.max(0, math.min(300, p.ping)) or 0 end)
    end
    local bruto = num(d[4]) / 10
    local dt = math.max(0, math.min(0.25, agora - FD.t))
    FD.t = agora
    if FD.id ~= d[3] then FD.id, FD.v, FD.ini, FD.visto = d[3], bruto, math.max(tempo, bruto), nil end
    if not parado then FD.v = FD.v - dt end
    if coop_remoto_chegou ~= FD.visto then -- chegou pacote novo
        FD.visto = coop_remoto_chegou
        local certo = bruto - (parado and 0 or FD.ping / 2000)
        local e = certo - FD.v
        FD.v = math.abs(e) > 0.6 and certo or FD.v + e * 0.2
    end
    FD.v = math.max(0, FD.v)
    return FD.v, FD.ini
end
local function tela()
    if em_cena() and estado ~= 2 then esconder(); return end
    local d, r = dele()
    -- cada jogo volta para o proprio ultimo save: se ficaram longe um do outro, lembra que da para puxar
    if d and J.ctx and estado == 0 and d[2] == 0 and longe_visto ~= carregou_em and carregou_em - go_em < 180 and os.clock() - carregou_em > 4 and os.clock() - carregou_em < 60 then
        longe_visto = carregou_em
        local h = dist_dele(r)
        if h and h > 80 then longe_ate = os.clock() + 9 end
    end
    if os.clock() < longe_ate then draw.text(TR("Vocês voltaram em lugares diferentes. F5 puxa seu parceiro para perto.", "You came back in different places. F5 pulls your partner over."), 20, 458, 0xFF66CCEE) end
    local liga, _, tempo = valendo()
    if estado == 1 then
        if d and d[5] == queda and d[6] > 0 then
            mostrar("baixo", { titulo = nome_dele(r) .. TR(" está levantando você", " is picking you up"), texto = TR("Aguente aí", "Hang on"), parte = d[6] / 100, cor = VERDE, seg = resto })
        else
            mostrar("baixo", { titulo = TR("Você caiu", "You're down"), texto = d and TR("Espere seu parceiro levantar você", "Wait for your partner to pick you up") or TR("Sem sinal do parceiro", "No signal from your partner"), parte = resto / resto_ini, cor = VERMELHO, seg = resto })
        end
    elseif estado == 2 and fim and fim.motivo == "parceiro" and not fim.pedido then
        mostrar("baixo", { titulo = nome_dele(r) .. TR(" morreu", " died"), texto = TR("Game over para os dois", "Game over for both"), parte = 1, cor = VERMELHO })
    elseif estado == 0 and d and d[2] == 1 and J.ctx and liga and not lev.feito_em then
        local falta, ini = falta_dele(d, tempo, lev.prog > 0)
        if lev.prog > 0 then
            mostrar("baixo", { titulo = TR("Levantando ", "Picking up ") .. nome_dele(r), texto = TR("Continue segurando", "Keep holding"), parte = lev.prog / 100, cor = VERDE, seg = falta })
        elseif perto_dele then
            mostrar("baixo", { titulo = nome_dele(r) .. TR(" caiu", " is down"), texto = TR("Segure o botão de interagir para levantar", "Hold the interact button to pick them up"), parte = falta / ini, cor = VERMELHO, seg = falta })
        else
            local h = dist_dele(r)
            mostrar("cima", { titulo = nome_dele(r) .. TR(" caiu", " is down"), texto = TR("Chegue perto para levantar", "Get close to pick them up") .. (h and string.format("   %.0f m", h) or ""), parte = falta / ini, cor = VERMELHO, seg = falta })
        end
        local c = draw.world_to_screen(Vector3f.new(r.x, r.y + 0.9, r.z))
        if c and not perto_dele then marcador(c.x, c.y, falta, VERMELHO, falta / ini) end
    end
    pintar()
end
re.on_frame(function()
    seguro("quadro", quadro)
    seguro("levantar", levantar_outro)
    seguro("tela", tela)
end)

-- ===== menu (F10 > Jogo) =====
local OPCOES = { { 15, "15 s" }, { 30, "30 s" }, { 60, "60 s" } }
-- v106: o mesmo tempo, no F10 > Inimigos, junto do modo aleatorio. O de quem hospeda vale para os dois
function coop_reviver_menu_tempo(U)
    U.cartao("ini_reviver", TR("Tempo para reviver", "Revive time"), function()
        if sessao() == "entrar" then
            local a, _, t = valendo()
            if not dele() then U.info(TR("Sem sinal de quem hospeda.", "No signal from the host.")); return end
            U.info(a and (TR("Quem hospeda escolheu ", "The host chose ") .. t .. " s.") or TR("Quem hospeda desligou o reviver.", "The host turned revive off."))
            return
        end
        if not cfg.reviver then U.info(TR("O reviver está desligado na aba Jogo.", "Revive is off in the Game tab.")); return end
        local m, v = U.escolha("rev_tempo_ini", TR("Tempo para levantar", "Time to pick up"), OPCOES, cfg.tempo)
        if m then cfg.tempo = v; salvar(); L("tempo " .. v .. " s") end
        U.info(TR("Vale a partir da próxima queda, para os dois.", "Applies from the next fall, for both of you."))
        if pacote() and cfg.tempo == 15 and coop_versao_dele and coop_versao_dele < 106 then U.info(TR("Seu parceiro está numa versão antiga: quando ele cair, serão 30 s.", "Your partner has an older version: when they fall it will be 30 s."), U.VERMELHO) end
    end)
end
function coop_reviver_menu(U)
    U.cartao("jog_reviver", TR("Reviver e game over", "Revive and game over"), function()
        local d, r = dele()
        if sessao() == "entrar" then
            if not pacote() then U.info(TR("Sem sinal de quem hospeda.", "No signal from the host.")); return end
            if not d then U.info(TR("Quem hospeda está numa versão do mod sem o reviver.", "The host's version of the mod has no revive.")); return end
            local a, b, t = valendo()
            U.info(TR("Reviver o parceiro: ", "Revive your partner: ") .. (a and (TR("ligado", "on") .. ", " .. t .. " s") or TR("desligado", "off")))
            U.info(TR("Game over para os dois: ", "Game over for both: ") .. (b and TR("ligado", "on") or TR("desligado", "off")))
            U.info(TR("Só quem hospeda muda esta opção.", "Only the host can change this."))
            return
        end
        local m, v = U.chave("rev_on", TR("Reviver o parceiro", "Revive your partner"), TR("Quem zera a vida cai no chão, e o outro segura o botão de interagir perto dele para levantar.", "Whoever runs out of health goes down, and the other one holds the interact button next to them to pick them up."), cfg.reviver)
        if m then cfg.reviver = v; salvar(); L("reviver " .. (v and "ligado" or "desligado")) end
        if cfg.reviver then
            m, v = U.escolha("rev_tempo", TR("Tempo para levantar", "Time to pick up"), OPCOES, cfg.tempo)
            if m then cfg.tempo = v; salvar(); L("tempo " .. v .. " s") end
        end
        m, v = U.chave("rev_junto", TR("Game over para os dois", "Game over for both"), TR("Se um morre de vez, o outro também volta para o último ponto salvo.", "If one dies for good, the other also goes back to the last save point."), cfg.junto)
        if m then cfg.junto = v; salvar(); L("junto " .. (v and "ligado" or "desligado")) end
        if pacote() and not d then U.info(TR("Seu parceiro está numa versão antiga do mod: isto não funciona com ele.", "Your partner has an older version of the mod: this won't work with them."), U.VERMELHO) end
    end)
end

local IDI = {
    ["Revive time"] = { "Tiempo para reanimar", "Temps pour relever", "Zeit zum Aufhelfen", "Tempo per rianimare", "Время на помощь" },
    ["The host chose "] = { "El anfitrión eligió ", "L'hôte a choisi ", "Der Host hat gewählt: ", "L'host ha scelto ", "Хост выбрал " },
    ["The host turned revive off."] = { "El anfitrión desactivó la reanimación.", "L'hôte a désactivé la possibilité de relever.", "Der Host hat das Aufhelfen ausgeschaltet.", "L'host ha disattivato la rianimazione.", "Хост отключил помощь." },
    ["Revive is off in the Game tab."] = { "La reanimación está desactivada en la pestaña Juego.", "Relever est désactivé dans l'onglet Jeu.", "Aufhelfen ist im Reiter Spiel ausgeschaltet.", "La rianimazione è disattivata nella scheda Gioco.", "Помощь отключена на вкладке «Игра»." },
    ["Applies from the next fall, for both of you."] = { "Vale desde la próxima caída, para los dos.", "Vaut dès la prochaine chute, pour vous deux.", "Gilt ab dem nächsten Sturz, für euch beide.", "Vale dalla prossima caduta, per entrambi.", "Действует со следующего падения, для обоих." },
    ["Your partner has an older version: when they fall it will be 30 s."] = { "Tu compañero tiene una versión antigua: cuando caiga serán 30 s.", "Ton partenaire a une ancienne version : pour sa chute, ce sera 30 s.", "Dein Partner hat eine ältere Version: Bei seinem Sturz sind es 30 s.", "Il tuo compagno ha una versione vecchia: per la sua caduta saranno 30 s.", "У напарника старая версия: для него будет 30 с." },
    ["You're down"] = { "Has caído", "Tu es à terre", "Du bist am Boden", "Sei a terra", "Вы упали" },
    ["Wait for your partner to pick you up"] = { "Espera a que tu compañero te levante", "Attends que ton partenaire te relève", "Warte, bis dein Partner dir aufhilft", "Aspetta che il tuo compagno ti rialzi", "Ждите, пока напарник вас поднимет" },
    ["No signal from your partner"] = { "Sin señal de tu compañero", "Pas de signal de ton partenaire", "Kein Signal von deinem Partner", "Nessun segnale dal tuo compagno", "Нет сигнала от напарника" },
    [" is picking you up"] = { " te está levantando", " te relève", " hilft dir auf", " ti sta rialzando", " поднимает вас" },
    ["Hang on"] = { "Aguanta", "Tiens bon", "Halte durch", "Resisti", "Держитесь" },
    [" died"] = { " ha muerto", " est mort", " ist gestorben", " è morto", ": смерть" },
    ["Game over for both"] = { "Fin de la partida para los dos", "Game over pour vous deux", "Game over für beide", "Game over per entrambi", "Конец игры для обоих" },
    ["Picking up "] = { "Levantando a ", "Tu relèves ", "Du hilfst auf: ", "Stai rialzando ", "Вы поднимаете: " },
    ["Keep holding"] = { "Sigue pulsando", "Continue d'appuyer", "Weiter gedrückt halten", "Continua a tenere premuto", "Продолжайте держать" },
    [" is down"] = { " ha caído", " est à terre", " ist am Boden", " è a terra", ": нужна помощь" },
    ["Hold the interact button to pick them up"] = { "Mantén pulsado el botón de interactuar para levantarlo", "Maintiens le bouton d'interaction pour le relever", "Halte die Interaktionstaste gedrückt, um aufzuhelfen", "Tieni premuto il tasto di interazione per rialzarlo", "Удерживайте кнопку взаимодействия, чтобы поднять" },
    ["Get close to pick them up"] = { "Acércate para levantarlo", "Approche-toi pour le relever", "Geh hin, um aufzuhelfen", "Avvicinati per rialzarlo", "Подойдите ближе, чтобы поднять" },
    ["Revive and game over"] = { "Reanimar y fin de la partida", "Relever et game over", "Aufhelfen und Game over", "Rianimare e game over", "Помощь и конец игры" },
    ["The host's version of the mod has no revive."] = { "La versión del mod del anfitrión no permite reanimar.", "La version du mod de l'hôte ne permet pas de relever.", "Die Mod-Version des Hosts hat kein Aufhelfen.", "La versione della mod dell'host non permette di rianimare.", "В версии мода у хоста нельзя поднимать напарника." },
    ["Revive your partner: "] = { "Reanimar al compañero: ", "Relever le partenaire : ", "Partner aufhelfen: ", "Rianimare il compagno: ", "Поднимать напарника: " },
    ["Game over for both: "] = { "Fin de la partida para los dos: ", "Game over pour vous deux : ", "Game over für beide: ", "Game over per entrambi: ", "Конец игры для обоих: " },
    ["on"] = { "activado", "activé", "an", "attivo", "включено" },
    ["off"] = { "desactivado", "désactivé", "aus", "disattivato", "выключено" },
    ["Revive your partner"] = { "Reanimar al compañero", "Relever le partenaire", "Partner aufhelfen", "Rianimare il compagno", "Поднимать напарника" },
    ["Whoever runs out of health goes down, and the other one holds the interact button next to them to pick them up."] = { "Quien se queda sin vida cae al suelo, y el otro mantiene pulsado el botón de interactuar a su lado para levantarlo.", "Celui qui n'a plus de vie tombe, et l'autre maintient le bouton d'interaction à côté de lui pour le relever.", "Wer keine Gesundheit mehr hat, geht zu Boden, und der andere hält neben ihm die Interaktionstaste gedrückt.", "Chi finisce la salute cade a terra, e l'altro tiene premuto il tasto di interazione vicino a lui per rialzarlo.", "Тот, у кого кончилось здоровье, падает, а второй удерживает рядом кнопку взаимодействия, чтобы его поднять." },
    ["Time to pick up"] = { "Tiempo para levantar", "Temps pour relever", "Zeit zum Aufhelfen", "Tempo per rialzare", "Время на помощь" },
    ["If one dies for good, the other also goes back to the last save point."] = { "Si uno muere del todo, el otro también vuelve al último punto guardado.", "Si l'un meurt pour de bon, l'autre revient aussi au dernier point de sauvegarde.", "Stirbt einer endgültig, kehrt auch der andere zum letzten Speicherpunkt zurück.", "Se uno muore davvero, anche l'altro torna all'ultimo salvataggio.", "Если один погиб окончательно, второй тоже возвращается к последнему сохранению." },
    ["You came back in different places. F5 pulls your partner over."] = { "Volvieron en lugares distintos. F5 trae a tu compañero.", "Vous êtes revenus à des endroits différents. F5 ramène ton partenaire.", "Ihr seid an verschiedenen Orten gelandet. F5 holt deinen Partner zu dir.", "Siete tornati in posti diversi. F5 porta qui il tuo compagno.", "Вы вернулись в разные места. F5 перенесёт напарника к вам." },
    ["Your partner has an older version of the mod: this won't work with them."] = { "Tu compañero tiene una versión antigua del mod: esto no funciona con él.", "Ton partenaire a une ancienne version du mod : ça ne marche pas avec lui.", "Dein Partner hat eine ältere Mod-Version: Das funktioniert mit ihm nicht.", "Il tuo compagno ha una versione vecchia della mod: con lui non funziona.", "У напарника старая версия мода: с ним это не работает." },
}
local idi_feito = false
re.on_frame(function()
    if idi_feito or type(coop_idiomas_txt) ~= "table" then return end
    idi_feito = true
    for k, v in pairs(IDI) do if not coop_idiomas_txt[k] then coop_idiomas_txt[k] = v end end
end)
