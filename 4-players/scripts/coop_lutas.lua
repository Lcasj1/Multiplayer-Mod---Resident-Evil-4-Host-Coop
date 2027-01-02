-- v118 / 4P v15: as lutas do Krauser (faca, final e transformado) e do Saddler iguais para todos. O mesmo arquivo nas versoes de 2 e de 4.
-- Nessas lutas o jogo passa de fase ligando marcas da historia (chamar a cena, a onda de insetos, o proximo Krauser), e cada PC so liga as
-- que o tiro ou o chefe DELE fez ligar. Quem ficava para tras continuava na fase velha. Aqui cada jogo conta quais marcas do chefe ja
-- estao ligadas, e quem tem o mesmo chefe e ainda nao ligou, liga.
-- 1) Marcas: vida (30%, 50%...), acao do chefe, fim da onda. So liga, nunca desliga, e cada uma uma vez so.
-- 2) Faca: a luta acaba num golpe ou aparo de faca depois da vida minima. O fim de um vale para todos, pelo caminho do proprio jogo (a cena).
-- 3) Modo do chefe (Krauser com o braco, por exemplo): se o daqui ficou para tras, leva um toque de tiro sem dano e o jogo daqui decide.
-- 4) Saddler: olho da perna estourado em um jogo estoura nos outros e ele cai em todos; plataforma quebrada tambem quebra.
-- Quem manda nele, a posicao e a vida sao do coop_inimigos.lua (s.luta).
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 200 then table.remove(linhas, 41) end
    if coop_log_gravar then coop_log_gravar("coop/lutas_log.json", linhas) end
end
local erros, pausado = 0, false
local function tentar(onde, f, ...)
    if pausado then return end
    local ok, a = pcall(f, ...)
    if ok then return a end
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
local function unico(n) return sdk.get_managed_singleton("chainsaw." .. n) end
local function em_cena() local g = unico("GuiManager"); return g ~= nil and g:call("get_IsPlayingEvent") == true end
local function jogo_parado() local p = sdk.get_managed_singleton("share.PauseManager"); return p ~= nil and p:call("isPaused()") == true end
local function ligada(g) return unico("ScenarioFlagManager"):call("checkFlag(System.Guid)", g) == true end
local function ligar(g) unico("ScenarioFlagManager"):call("requestSetFlag(System.Guid, System.Boolean)", g, true) end

-- Onde ficam as marcas dentro da ficha (Context) de cada chefe, lido no codigo do jogo. So as que ele LIGA; as que comecam a luta ficam de
-- fora. faca = fim da luta de faca (com o nome do pedido no HeadUpdater); fim = so depois que ele ja morreu aqui; lista = varias marcas
local ONDE = {
    Ch1b7z0Context = { [0x2E0] = "m", [0x2F0] = "m", [0x310] = "lista", [0x318] = "lista", [0x330] = "lista",
        [0x340] = "set__onClearParryActionNotifyFlag", [0x350] = "set__onClearParryInputNotifyFlag", [0x360] = "set__onClearKnifeDamageNotifyFlag" },
    Ch1f7z0Context = { [0x2E8] = "m", [0x300] = "lista" },
    Ch1f8z0Context = { [0x2E0] = "m", [0x308] = "m", [0x318] = "m", [0x328] = "lista", [0x350] = "lista", [0x2F8] = "fim", [0x330] = "fim" },
    Ch1fcz0Context = { [0x2E0] = "m", [0x2F8] = "fim" },
    Ch1fdz0Context = { [0x2E0] = "m", [0x2F8] = "fim" },
}
local VAZIA = "00000000"
local ESPERA, ESPERA_FACA, ESPERA_FIM, GUARDA = 0.5, 0.3, 6, 120
local MODO = { [4] = 1, [9] = 2, [10] = 3 } -- modos do Krauser humano que so vao para a frente; 5 vai para 11
local QUEBRA_UM, QUEBRA_TODOS = 0x2A9A4041, 0x89C9590F -- as reacoes do Saddler: um olho estourado; todos estourados

local campos = {} -- classe -> { { nome, uso } }
local function campos_de(c, classe)
    if campos[classe] then return campos[classe] end
    local l, td = {}, c:get_type_definition()
    while td do
        for _, f in ipairs(td:get_fields()) do
            local uso = not f:is_static() and ONDE[classe][f:get_offset_from_base()]
            local t = uso and f:get_type():get_full_name() or ""
            if uso and (uso == "lista") == (t ~= "System.Guid") then l[#l + 1] = { f:get_name(), uso, t:sub(-2) == "[]" } end
        end
        td = td:get_parent_type()
    end
    L(classe .. ": " .. #l .. " lugares com marcas")
    campos[classe] = l
    return l
end
-- as marcas deste chefe: comeco do guid -> { g = Guid, uso = }
local function marcas_de(c, classe, antes)
    local r = antes or {}
    local function por(g, uso)
        local s = g and g:call("ToString()")
        s = type(s) == "string" and s:sub(1, 8):lower()
        if s and s ~= VAZIA and not r[s] then r[s] = { g = g, uso = uso } end
    end
    for _, x in ipairs(campos_de(c, classe)) do
        local v = c:get_field(x[1])
        if v and x[2] ~= "lista" then por(v, x[2])
        elseif v then
            local todos = x[3] and v:get_elements() or {}
            if not x[3] then for i = 0, math.min(v:call("get_Count"), 24) - 1 do todos[#todos + 1] = v:call("get_Item", i) end end
            for _, e in ipairs(todos) do
                for _, f in ipairs(e and e:get_type_definition():get_fields() or {}) do
                    if not f:is_static() and f:get_type():get_full_name() == "System.Guid" then por(e:get_field(f:get_name()), "m") end
                end
            end
        end
    end
    return r
end

local B = {}          -- id -> o chefe no meu jogo { c, a, classe, marcas, desde, modo, olhos }
local saiu = {}       -- id -> { classe, marcas, ate }: foi embora ha pouco; as marcas que ele ligou ainda contam
local feito = {}      -- id .. marca -> true: ja liguei (ou ja estava) desde que o outro ligou
local espera = {}     -- jogador .. id .. marca -> desde quando ela esta ligada la e nao aqui
local carregado_em = -100
local pacote = nil
local pisos, pisos_em, saddler_em = nil, -100, -100 -- as plataformas do Saddler: codigo -> { g, x, y, z }

local function modo_de(b)
    if b.classe == "Ch1b7z0Context" then return b.c:call("get_ThinkType") end
    if b.classe == "Ch1f7z0Context" then return b.c:read_dword(0x2E0) end
end
local function atras(meu, dele, classe)
    if type(meu) ~= "number" or type(dele) ~= "number" or meu == dele then return false end
    if classe == "Ch1f7z0Context" then return dele == 5 end
    return MODO[meu] ~= nil and MODO[dele] ~= nil and MODO[dele] > MODO[meu] or meu == 5 and dele == 11
end
local function cabeca(c) return c:call("get_HeadUpdater") end
-- v121: o corpo dele ja comecou, existe e esta ligado neste jogo? As chamadas daqui mexem no corpo (braco, olhos, queda), e no meio de uma troca de
-- fase ou de area ele pode estar sendo montado ou ja ter ido embora
local function corpo_pronto(b)
    if not coop_corpo_estado then return true end
    local go = b.c:call("get_BodyGameObject")
    return go ~= nil and coop_corpo_estado(go, true) == "pronto"
end
-- o toque nao bastou (este jogador nunca acertou nele, ou o chefe estava numa acao em que o jogo nao confere): as mesmas chamadas que o
-- jogo faz quando o tiro muda o modo (Ch1b7z0HeadUpdater.onHitDamageCheck e onHitDamage; Ch1f7z0HeadUpdater.onHitDamage)
local function mudar_modo(b, dele)
    if not corpo_pronto(b) then return false end
    local h, f7 = cabeca(b.c), b.classe == "Ch1f7z0Context"
    local novo = f7 and 5 or dele == 11 and 11 or b.modo == 4 and 9 or 10
    local ficha = h and h:call("get_Parameter"):call("getThinkTypeInfo", novo)
    if not ficha then return false end
    if f7 then h:write_byte(0x588, 1); b.c:write_dword(0x2E0, 5) else b.c:call("set_ThinkType", novo) end
    h:call("set_ThinkTypeParam", ficha)
    if f7 then h:call("setRightArm") elseif novo ~= 11 then h:call("set__ChangeDamageType4", true); h:call("resetWince") end
    return true
end

-- ===== os olhos das pernas do Saddler =====
local campo_olhos = nil
local function olhos_de(b)
    local bu = b.c:call("get_BodyUpdater")
    if not bu then return nil end
    if campo_olhos == nil then
        campo_olhos = false
        local td = bu:get_type_definition()
        while td and not campo_olhos do
            for _, f in ipairs(td:get_fields()) do
                if not f:is_static() and f:get_type():get_full_name() == "chainsaw.Ch1f8z0Eye[]" then campo_olhos = f:get_name() end
            end
            td = td:get_parent_type()
        end
        if not campo_olhos then L("Saddler: nao achei os olhos das pernas") end
    end
    local l = campo_olhos and bu:get_field(campo_olhos)
    return l and l:get_elements() or nil, bu
end
-- cada um conta quantos olhos ELE viu estourar (o que veio dos outros nao entra na conta)
local function ver_olhos(b)
    local l = olhos_de(b)
    if not l then return end
    b.olhos = b.olhos or {}
    for i, e in ipairs(l) do
        local o = b.olhos[i]
        local q = e:call("isBreak") == true
        if not o then b.olhos[i] = { n = 0, q = q }
        else
            if q and not o.q and not o.veio then o.n = o.n + 1 end
            if q or not o.veio or os.clock() - o.veio > 1 then o.q = q end
            if not q and o.veio and os.clock() - o.veio > 1 then o.veio = nil end
        end
    end
end
local function estourar(b, i, k)
    if not corpo_pronto(b) then return end
    local l, bu = olhos_de(b)
    local e, o = l and l[i], b.olhos and b.olhos[i]
    if not e or not o or e:call("isBreak") == true or bu:call("get_IsDown") == true then return end
    local h = cabeca(b.c)
    o.veio, o.q = os.clock(), true
    e:call("requestBreakState")
    -- a mesma conta do jogo quando o tiro daqui estoura o olho (Ch1f8z0HeadUpdater.onDamageReaction)
    local reacao = bu:call("checkAllBreakFootEye") == true and QUEBRA_TODOS or QUEBRA_UM
    local ocupado = h:read_byte(0x58D) ~= 0
    if h:read_byte(0x58E) ~= 0 and not ocupado then L("olho " .. i .. " (jogador " .. k .. "): estourei; ele nao pode cair agora"); return end
    if ocupado then
        if h:read_byte(0x58C) == 0 then h:write_byte(0x58C, 1); h:write_dword(0x588, reacao) end
    else h:call("get_ActionDriver"):call("entryAdditional", reacao) end
    L("olho " .. i .. " (jogador " .. k .. "): estourei e ele cai aqui tambem")
end

-- ===== as plataformas do Saddler =====
local function achar_pisos(agora)
    if pisos and next(pisos) or agora - pisos_em < 10 then return end
    pisos_em, pisos = agora, {}
    local cena = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
    local comps = cena and cena:call("findComponents(System.Type)", sdk.typeof("chainsaw.GmCh1f8BreakFloor"))
    for _, g in ipairs(comps and comps:get_elements() or {}) do
        pcall(function()
            local id = g:call("get_ID")
            local p = g:call("get_GameObject"):call("get_Transform"):call("get_Position")
            pisos[string.format("%X", math.floor(id:call("get_Code")) & 0xFFFFFFFF)] = { g = g:add_ref(), x = p.x, y = p.y, z = p.z }
        end)
    end
end
local function em_cima_do_piso(p)
    local cm = unico("CharacterManager")
    local ctx = cm and cm:call("getPlayerContextRef")
    local e = ctx and ctx:call("get_Position")
    return not e or (e.x - p.x) ^ 2 + (e.z - p.z) ^ 2 < 36 and math.abs(e.y - p.y) < 4
end
local function quebrar_piso(cod, dele, k)
    local p = pisos and pisos[cod]
    if not p or type(dele) ~= "number" then return end
    if coop_comp_vivo and not coop_comp_vivo(p.g) then pisos[cod] = nil; return end -- v121: a arena foi descarregada: so sobrou a lembranca dela
    local meu = p.g:call("get_CurrentState")
    if type(meu) ~= "number" or meu >= dele or dele > 2 then p.desde = nil; return end
    if em_cima_do_piso(p) then p.desde = nil; return end -- com voce em cima, espera sair: cair por um golpe que so o outro viu nao e justo
    local agora = os.clock()
    p.desde = p.desde or agora
    if agora - p.desde < 0.4 or agora - (p.em or -10) < 1 then return end
    p.em = agora
    p.g:call("requestBreak", meu >= 1)
    L("plataforma " .. cod .. " (jogador " .. k .. "): quebrei aqui tambem")
end

-- ===== o que eu mando =====
local function montar(agora)
    local l, f = {}, nil
    local function linha(id, b, vivo)
        local m = {}
        for s, x in pairs(b.marcas) do if ligada(x.g) then m[#m + 1] = s; b.lig[s] = true else b.lig[s] = nil end end
        table.sort(m)
        local o
        if vivo and b.olhos then o = {}; for i, x in ipairs(b.olhos) do o[i] = x.n end end
        l[#l + 1] = { i = id, k = b.classe:sub(4, 5), m = table.concat(m, " "), t = vivo and b.modo or nil, o = o }
    end
    for id, b in pairs(B) do if #l < 4 then linha(id, b, true) end end
    for id, b in pairs(saiu) do
        if agora > b.ate then saiu[id] = nil elseif not B[id] and #l < 4 then linha(id, b, false) end
    end
    if pisos then
        for cod, p in pairs(pisos) do
            local ok, e = pcall(function() return p.g:call("get_CurrentState") end)
            if not ok then pisos = nil; break end
            if type(e) == "number" and e > 0 then f = f or {}; f[cod] = e end
        end
    end
    if #l == 0 and not f then return nil end
    return { b = l, f = f }
end

-- ===== os chefes que estao no meu jogo =====
local function ver_chefes(agora)
    local S, por_id = coop_estado()
    local saddler = false
    for id, c in pairs(por_id) do
        local s = S[id]
        if s and s.luta then
            local a, b = c:get_address(), B[id]
            if not b or b.a ~= a then
                local classe = c:get_type_definition():get_name()
                if ONDE[classe] then
                    b = { c = c, a = a, classe = classe, marcas = {}, lig = {}, desde = agora, lido = -10, nudge = 0 }
                    B[id] = b
                    L("chefe " .. classe .. " " .. id .. " vida " .. tostring(s.mx))
                end
            end
            if b then
                b.visto, b.s = agora, s
                if agora - b.lido > (agora - b.desde < 10 and 1 or 10) then b.lido = agora; tentar("marcas", marcas_de, c, b.classe, b.marcas) end
                b.modo = tentar("modo", modo_de, b)
                if b.classe == "Ch1f8z0Context" then saddler = true; tentar("olhos", ver_olhos, b) end
            end
        end
    end
    for id, b in pairs(B) do
        if b.visto ~= agora then B[id] = nil; if next(b.marcas) then saiu[id] = { classe = b.classe, marcas = b.marcas, lig = b.lig, ate = agora + GUARDA } end end
    end
    if saddler then saddler_em = agora; tentar("plataformas", achar_pisos, agora) elseif agora - saddler_em > 10 then pisos = nil end
end

-- ===== o que chegou dos outros =====
local function marca_dele(id, b, s, k, agora, ja)
    local x, ch = b.marcas[s], id .. s
    if not x then return end
    ja[ch] = true
    if feito[ch] then return end
    if ligada(x.g) then feito[ch] = true; return end
    local e = k .. ch
    local w = espera[e]
    if not w or agora - w.v > 1.5 then w = { t = agora }; espera[e] = w end -- parou de chegar (ou desligou la): conta de novo
    w.v = agora
    local ha = agora - w.t
    if x.uso == "m" then
        if ha < ESPERA then return end
    elseif x.uso == "fim" then
        if ha < ESPERA_FIM or not b.s.morto_em then return end
    else -- faca
        local h = cabeca(b.c)
        for _, y in pairs(b.marcas) do if y.uso ~= "m" and ligada(y.g) then feito[ch] = true; return end end -- a daqui acabou por outro golpe: uma cena so
        if ha < ESPERA_FACA then return end
        if not x.pedi then
            -- agarrado por ele neste instante: espera soltar
            local p = unico("CharacterManager"):call("getPlayerContextRef")
            if ha < 5 and p and p:call("get_IsJacked") == true then return end
            x.pedi = agora
            if h:call("get__playEndDemo") ~= true then
                h:call(x.uso, true)
                L("faca: jogador " .. k .. " terminou a luta; termino aqui tambem")
                return
            end
        end
        if agora - x.pedi < 3 then return end
    end
    feito[ch], espera[e] = true, nil
    ligar(x.g)
    L("liguei a marca " .. s .. " de " .. b.classe .. " (jogador " .. k .. " ja ligou)")
end
local visto_olhos = {} -- jogador .. id -> { ultima conta de cada olho }
local function receber(agora)
    local parado = em_cena() or jogo_parado()
    local ja, pior = {}, {}
    for _, J in ipairs(outros(3)) do
        local d = J.r.lu
        local rv = J.r.rv
        local volta = type(rv) == "table" and rv[2] == 2 -- game over: o jogo dele vai voltar atras
        if type(d) == "table" and not volta then
            for _, x in ipairs(type(d.b) == "table" and d.b or {}) do
                local id = type(x) == "table" and x.i
                local b = id and B[id]
                if b and x.k == b.classe:sub(4, 5) and type(x.m) == "string" then
                    -- os olhos: a conta dele anda mesmo com o jogo daqui parado, senao estourava atrasado
                    if type(x.o) == "table" and b.olhos then
                        local vk = J.k .. id
                        local v = visto_olhos[vk]
                        if not v or v.a ~= b.a then v = { a = b.a }; visto_olhos[vk] = v end
                        for i, n in ipairs(x.o) do
                            if type(n) == "number" then
                                if v[i] and n > v[i] and not parado and not b.s.morto_em then tentar("olho", estourar, b, i, J.k) end
                                v[i] = n
                            end
                        end
                    end
                    if not parado and agora - b.desde > 1 and (not b.s.dist or b.s.dist < 90) then
                        for s in x.m:gmatch("%x+") do tentar("marca", marca_dele, id, b, s, J.k, agora, ja) end
                        if atras(b.modo, x.t, b.classe) and not b.s.morto_em then
                            b.atras, b.atras_v = b.atras or agora, agora
                            if agora - b.atras > 0.7 and agora - (b.nudge_em or -10) > 0.7 and b.nudge < 6 then
                                b.nudge, b.nudge_em = b.nudge + 1, agora
                                local ok = b.nudge < 3 and coop_inimigos_cutucar and tentar("modo", coop_inimigos_cutucar, id)
                                local jeito = ok and "toque" or "direto"
                                if not ok then ok = tentar("modo", mudar_modo, b, x.t) end
                                L("modo " .. tostring(b.modo) .. " aqui, " .. tostring(x.t) .. " no jogador " .. J.k .. ": " .. jeito .. " " .. tostring(ok))
                            end
                        end
                    end
                end
            end
            if pisos and type(d.f) == "table" and not parado then
                for cod, e in pairs(d.f) do if type(e) == "number" and (not pior[cod] or e > pior[cod][1]) then pior[cod] = { e, J.k } end end
            end
        end
    end
    for cod, e in pairs(pior) do tentar("plataforma", quebrar_piso, cod, e[1], e[2]) end
    for _, b in pairs(B) do if b.atras and agora - b.atras_v > 1 then b.atras, b.nudge = nil, 0 end end -- ja alcancou
    -- a marca desligou la (o jogo desliga algumas para usar de novo): a proxima vez conta outra vez
    if not parado then for ch in pairs(feito) do
        if ja[ch] then feito[ch] = true
        elseif feito[ch] == true then feito[ch] = agora
        elseif agora - feito[ch] > 2 then feito[ch] = nil end
    end end
end

local frame = 0
re.on_frame(function()
    frame = frame + 1
    if pausado or not coop_estado or frame % 8 ~= 3 then return end
    local agora = os.clock()
    tentar("chefes", ver_chefes, agora)
    if not next(B) and not next(saiu) then pacote = nil; return end
    pacote = tentar("pacote", montar, agora)
    if (next(B) or pisos) and agora - carregado_em > 8 then tentar("receber", receber, agora) end
end)
coop_extras = coop_extras or {}
coop_extras.lu = function() return pacote end

local function limpar() B, saiu, feito, espera, visto_olhos, pisos, pacote, carregado_em = {}, {}, {}, {}, {}, nil, nil, os.clock() end
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = limpar
function coop_lutas_teste() return { B = B, saiu = saiu, feito = feito, pisos = pisos, erros = erros, linhas = linhas } end
