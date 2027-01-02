-- RE4 Coop v112: manivelas, elevadores e o chuveiro de nitrogenio iguais em todos os jogos. O mesmo arquivo nas versoes de 2 e de 4.
-- (Janelas, alavancas e o fim da manivela vao pelo coop_partilha.lua, junto das caixas e dos baus.)
-- 1) Manivela que gira uma porta ou grade: enquanto um gira, a dos outros gira junto, do mesmo tanto (campo mv = { codigo, 0 a 1000 }).
-- 2) Elevador: quem aperta o botao de dentro espera os outros entrarem (F6 vai sem esperar). Quando sobe ou desce, vai nos dois jogos.
--    Chamar de fora tambem vale para os dois. Campos: el = codigo do elevador em que estou; ele = estou esperando neste.
-- 3) Chuveiro que congela o Verdugo: o botao de um liga o dos outros.
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local GRUPO = (coop_max_jog or 2) > 2
local op = { esperar = true }
pcall(function() local c = json.load_file("coop/elevador.json"); if type(c) == "table" and c.esperar ~= nil then op.esperar = c.esperar == true end end)
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 200 then table.remove(linhas, 41) end
    if coop_log_gravar then coop_log_gravar("coop/mundo_log.json", linhas) end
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
local function codigo(g)
    local id = g and g:call("get_ID")
    return id and string.format("%X", math.floor(id:call("get_Code")) & 0xFFFFFFFF) or nil
end
local function jogador()
    local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
    return cm and cm:call("getPlayerContextRef") or nil
end
local function todos(tipo) -- os carregados agora: codigo -> objeto
    local r = {}
    local cena = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
    local comps = cena and cena:call("findComponents(System.Type)", sdk.typeof(tipo))
    for _, g in ipairs(comps and comps:get_elements() or {}) do
        local ok, cod = pcall(function() return g:call("get_HasInitialized") == true and codigo(g) end)
        if ok and cod then r[cod] = g end
    end
    return r
end
local function mandar(...) if coop_evento_mandar then coop_evento_mandar(...) end end
coop_evento_ao = coop_evento_ao or {}
local function gancho(tipo, metodo, antes, depois)
    local ok, e = pcall(function() sdk.hook(sdk.find_type_definition("chainsaw." .. tipo):get_method(metodo), antes, depois or function(r) return r end) end)
    if not ok then L("gancho " .. tipo .. "." .. metodo .. ": " .. tostring(e)) end
end
local function inteiro(a) local v = sdk.to_int64(a) & 0xFFFFFFFF; return v >= 0x80000000 and v - 0x100000000 or v end

-- v121: na parte jogada com a Ashley cada um usa as manivelas e os elevadores do proprio jogo, sem esperar e sem levar os outros
local ELEV_ASHLEY = "200B0AF2" -- o da biblioteca: so ela usa, e uma vez so
local function sozinho(cod) return cod == ELEV_ASHLEY or coop_sou_ashley ~= nil and coop_sou_ashley() == true end
-- ===== 1) manivelas =====
local giro = nil                      -- a que eu estou girando: { cod, g, t }
local achadas, procurei = {}, -10     -- manivelas daqui, por codigo
gancho("GmHoldHandle", "updateGrap", function(args)
    if pausado then return end
    pcall(function()
        local g = sdk.to_managed_object(args[2])
        local quem, eu = g:call("findUserContext"), jogador()
        if not quem or not eu or quem:get_address() ~= eu:get_address() then return end
        if not giro or giro.a ~= g:get_address() then
            local cod = codigo(g)
            giro = { cod = cod, a = g:get_address(), g = g:add_ref() }
            L("girando a manivela " .. tostring(cod))
        end
        giro.t = os.clock()
    end)
end)
local function girar()
    local agora = os.clock()
    if giro and agora - giro.t > 0.5 then giro = nil end
    for _, J in ipairs(outros(0.5)) do
        local m = J.r.mv
        if type(m) == "table" and type(m[1]) == "string" and type(m[2]) == "number" and not (giro and giro.cod == m[1])
            and not (coop_historia_propria and coop_historia_propria(tonumber(m[1], 16) or 0)) then
            local g = achadas[m[1]]
            if g and g:call("get_HasInitialized") ~= true then g, achadas[m[1]] = nil, nil end
            if not g and agora - procurei > 1 then
                procurei = agora
                achadas = todos("chainsaw.GmHoldHandle")
                g = achadas[m[1]]
            end
            if g and g:call("getGmFlag") ~= true then
                local v = math.min(m[2] / 1000, 0.995) -- o fim (a porta aberta) vem pelo aviso, que nao se perde
                if math.abs((g:call("get_Process") or 0) - v) > 0.002 then
                    g:call("set_Process", v)
                    if g:read_float(0x150) == 0 then g:write_dword(0x150, g:read_dword(0xBC)) end -- o quanto uma volta gira
                    g:call("applyHandleRotation")
                end
            end
        end
    end
end

-- ===== 2) elevadores =====
local ELEV = "chainsaw.GmElevator"
local lista, lista_em, dentro = {}, -10, nil   -- elevadores daqui; o codigo daquele em que estou
local permitido = false                        -- fui eu (este script) que pedi
local veio = {}                                -- codigo -> { piso, t }: pedido que veio de outro (nao mando de volta)
local pedir = {}                               -- codigo -> { piso, fora, ate, vez }: pedido de outro ainda nao feito aqui
local espera = nil                             -- { cod, g, piso, t, saiu }
local ESPERA_MAX = 300                         -- a contagem aparece na tela; no fim ele sobe sozinho (F6 vai antes)
local F6, tecla_antes = 0x75, false
local function pedir_piso(g, piso, fora)
    permitido = true
    local ok, e = pcall(function() g:call("requestFloor", piso, fora) end)
    permitido = false
    if not ok then error(e) end
end
-- quem ainda nao esta dentro deste elevador
local function faltam(cod)
    local n, total, k = 0, 0, nil
    for _, J in ipairs(outros(3)) do
        total = total + 1
        if J.r.el ~= cod then n = n + 1; k = k or J.k end
    end
    return n, total, k
end
gancho("GmElevator", "requestFloor", function(args)
    if pausado or permitido or not op.esperar then return end
    local ok, segura = pcall(function()
        if sdk.to_int64(args[4]) & 1 == 1 then return false end -- chamado de fora: vem sem ninguem
        local g = sdk.to_managed_object(args[2])
        local piso = inteiro(args[3])
        if piso < 0 or g:call("get_CurFloor") == piso or (g:call("get_ReqFloor") or -1) >= 0 then return false end
        if g:call("get_IsPlInElevator") ~= true then return false end -- eu mesmo nao estou dentro: e a historia mexendo nele
        local cod = codigo(g)
        if not cod or sozinho(cod) then return false end
        lista[cod], dentro = g, cod
        if faltam(cod) == 0 then return false end
        if not espera or espera.cod ~= cod then L("elevador " .. cod .. ": esperando os outros entrarem") end
        espera = { cod = cod, g = g, piso = piso, t = os.clock() }
        return true
    end)
    if not ok then L("erro no botao do elevador: " .. tostring(segura):sub(1, 200)); return end
    if segura then return sdk.PreHookResult.SKIP_ORIGINAL end
end)
gancho("GmElevator", "onReserveFloor", function(args)
    if pausado then return end
    tentar("elevador saiu", function()
        local cod, piso, fora = codigo(sdk.to_managed_object(args[2])), inteiro(args[3]), sdk.to_int64(args[4]) & 1 == 1
        if not cod or piso < 0 or sozinho(cod) then return end
        local v = veio[cod]
        if v and v.piso == piso and os.clock() - v.t < 10 then return end
        L("elevador " .. cod .. " vai para o andar " .. piso .. (fora and " (chamado)" or ""))
        mandar("e", cod, piso, fora and 1 or 0)
    end)
end)
coop_evento_ao.e = function(cod, piso, fora)
    if type(cod) ~= "string" or type(piso) ~= "number" or piso < 0 or piso > 50 or sozinho(cod) then return end
    pedir[cod] = { piso = math.floor(piso), fora = fora == 1, ate = os.clock() + 20, vez = -10 }
    lista_em = -10
end
local function soltar(porque) if espera then L("elevador " .. espera.cod .. ": " .. porque) end espera = nil end
local function elevadores(agora)
    if agora - lista_em > 2 then lista_em = agora; lista = todos(ELEV) end
    if next(lista) == nil then dentro, espera = nil, nil; return end
    dentro = nil
    for cod, g in pairs(lista) do
        local ok, sim = pcall(function() return g:call("get_IsPlInElevator") == true end)
        if ok and sim then dentro = cod end
    end
    for cod, p in pairs(pedir) do
        local g = lista[cod]
        if agora > p.ate then pedir[cod] = nil
        elseif g and agora - p.vez > 0.5 then
            p.vez = agora
            local req = g:call("get_ReqFloor") or -1
            if g:call("get_CurFloor") == p.piso and req < 0 or req == p.piso then pedir[cod] = nil
            elseif req < 0 then
                veio[cod] = { piso = p.piso, t = agora }
                if espera and espera.cod == cod then espera = nil end
                pedir_piso(g, p.piso, p.fora)
                L("elevador " .. cod .. ": indo para o andar " .. p.piso .. ", como no jogo de quem apertou")
            end
        end
    end
    if espera then
        local e = espera
        if dentro == e.cod then e.fora_em = nil else e.fora_em = e.fora_em or agora end
        if e.fora_em and agora - e.fora_em > 1.5 then soltar("voce saiu, cancelado")
        elseif agora - e.t > ESPERA_MAX then
            soltar(ESPERA_MAX .. " s de espera, indo")
            pedir_piso(e.g, e.piso, false)
        elseif faltam(e.cod) == 0 then
            soltar("todos dentro")
            pedir_piso(e.g, e.piso, false)
        end
    end
end

-- ===== 3) chuveiro de nitrogenio =====
local ligando, chuveiros = false, {}
gancho("GmFreezingShowerButton", "onButton", function(args)
    if pausado or ligando then return end
    tentar("chuveiro", function()
        local cod = codigo(sdk.to_managed_object(args[2]))
        if cod then L("chuveiro " .. cod .. " ligado aqui"); mandar("c", cod) end
    end)
end)
coop_evento_ao.c = function(cod) if type(cod) == "string" then chuveiros[cod] = os.clock() + 8 end end
local function ligar_chuveiros(agora)
    if next(chuveiros) == nil then return end
    local daqui = todos("chainsaw.GmFreezingShowerButton")
    for cod, ate in pairs(chuveiros) do
        if daqui[cod] then
            chuveiros[cod] = nil
            ligando = true
            local ok, e = pcall(function() daqui[cod]:call("onButton") end)
            ligando = false
            L("chuveiro " .. cod .. " ligado como no jogo do outro" .. (ok and "" or ": " .. tostring(e)))
        elseif agora > ate then chuveiros[cod] = nil end
    end
end

-- ===== em todo quadro =====
local function faixa(t1, t2)
    local tela = imgui.get_display_size()
    local w = math.max(imgui.calc_text_size(t1).x, t2 and imgui.calc_text_size(t2).x or 0) + 48
    local x, y = (tela.x - w) / 2, tela.y * 0.08
    draw.filled_rect(x, y, w, t2 and 58 or 36, 0xB0100C0C)
    draw.filled_rect(x, y, 4, t2 and 58 or 36, 0xFFFF76A0)
    draw.text(t1, x + 24, y + 9, 0xFFFFFFFF)
    if t2 then draw.text(t2, x + 24, y + 32, 0xFFC0C0CC) end
end
coop_mundo_lib = { L = L, tentar = tentar, outros = outros, codigo = codigo, jogador = jogador, mandar = mandar, gancho = gancho, inteiro = inteiro, faixa = faixa,
    todos = todos, parado = function() return pausado end, esperando = function() return espera ~= nil end, GRUPO = GRUPO, op = op } -- para o coop_mundo2.lua
local frame = 0
re.on_pre_application_entry("UpdateBehavior", function()
    frame = frame + 1
    -- um programa mais antigo aberto depois deste deixa este arquivo na pasta: com os scripts dele, este nao faz nada
    if frame == 60 and coop_versao and (coop_versao < 112 or coop_versao > 4000 and coop_versao < 4009) then pausado = true; L("scripts de outra versao: parado") end
    if pausado then return end
    tentar("manivela", girar)
    if frame % 6 == 0 then
        local agora = os.clock()
        local ok, eu = pcall(jogador)
        if ok and eu then
            tentar("elevadores", elevadores, agora)
            if frame % 30 == 0 then tentar("chuveiros", ligar_chuveiros, agora) end
        else dentro, espera, lista, achadas, giro = nil, nil, {}, {}, nil end
    end
end)
re.on_frame(function()
    local tecla = reframework:is_key_down(F6)
    if tecla and not tecla_antes and espera and not coop_menu_aberto then
        local e = espera
        soltar("F6, indo sem esperar")
        tentar("ir sem esperar", pedir_piso, e.g, e.piso, false)
    end
    tecla_antes = tecla
    pcall(function()
        if espera then
            local n, total, k = faltam(espera.cod)
            faixa(GRUPO and TR("Elevador: esperando jogadores ", "Elevator: waiting for players ") .. (1 + total - n) .. "/" .. (1 + total)
                or TR("Esperando o parceiro entrar no elevador", "Waiting for your partner to get in the elevator"), TR("O jogo não travou. Sai sozinho em ", "The game isn't frozen. It leaves by itself in ") .. math.max(0, math.ceil(ESPERA_MAX - (os.clock() - espera.t)))
                .. TR(" s, ou aperte F6 para ir agora", " s, or press F6 to go now"))
            return
        end
        for _, J in ipairs(outros(2)) do
            if type(J.r.ele) == "string" and J.r.ele ~= dentro then
                faixa(GRUPO and coop_nome_de and coop_nome_de(J.k) .. TR(" está esperando você no elevador", " is waiting for you in the elevator")
                    or TR("Seu parceiro está esperando você no elevador", "Your partner is waiting for you in the elevator"), nil)
                return
            end
        end
    end)
end)

coop_extras = coop_extras or {}
coop_extras.mv = function()
    if not giro or os.clock() - giro.t > 0.3 then return nil end
    return { giro.cod, math.floor((giro.g:call("get_Process") or 0) * 1000 + 0.5) }
end
coop_extras.el = function() return dentro end
coop_extras.ele = function() return espera and espera.cod or nil end
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    giro, achadas, lista, dentro, espera, veio, pedir, chuveiros = nil, {}, {}, nil, nil, {}, {}, {}
    if coop_reset_manual then erros, pausado = 0, false end
end
function coop_mundo_menu(U)
    if coop_historia_menu then coop_historia_menu(U) end -- v115
    U.cartao("jog_elevador", TR("Elevadores", "Elevators"), function()
        local m, v = U.chave("elev_esperar", TR("Esperar todos entrarem", "Wait for everyone to get in"),
            TR("Quem aperta o botão espera os outros. F6 vai sem esperar.", "Whoever presses the button waits for the others. F6 leaves without waiting."), op.esperar)
        if m then op.esperar = v; if not v then espera = nil end; pcall(json.dump_file, "coop/elevador.json", op) end
    end)
end
function coop_mundo_estado() return { espera = espera, dentro = dentro, pedir = pedir, erros = erros, giro = giro, linhas = linhas, op = op } end
L("script carregado")
