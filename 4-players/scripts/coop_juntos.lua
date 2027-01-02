-- v119 / 4P v16: as lutas finais e o carrinho de mina comecam juntos. O mesmo arquivo nas versoes de 2 e de 4.
-- Aqui fica so QUEM se espera, e por quanto tempo. Quem segura a cena na tela e o coop_cutscene.lua; quem segura o carrinho, o coop_mundo2.lua.
-- 1) As cenas da lista abaixo esperam todos, mesmo com a espera das cutscenes desligada. F6 comeca sem esperar.
-- 2) Nao espera quem esta em outro capitulo, quem ja passou daquela cena (vale tambem depois de carregar um save) nem, nas cenas do fim de
--    uma luta, quem nao entrou nela. Se so faltam jogadores caidos no chao, espera no maximo mais 60 s.
-- 3) Carrinho: nao espera quem ja terminou aquela viagem.
-- Campo do pacote: jt = { c = capitulo, p = ate que cena da lista ja passei, t = viagens de carrinho terminadas }
local INICIO, FIM, CAIDO = 300, 40, 60 -- segundos
-- na ordem da historia: { cena, segundos, marcas que o jogo liga nesta altura }; de = so espera quem ja passou da cena numero "de"
local CENAS = {
    { 10048, INICIO, { "86218d74-f2cd-4cf4-ba32-32fdbd1b729f" } },                                                   -- 1: Krauser, faca: comeca
    { 10049, FIM, { "9e510122-2423-42eb-89ee-167b02a322fe", "79ab5337-5ffc-44b8-9711-af616db0423a" }, de = 1 },      -- 2: faca: acaba
    { 10062, INICIO, { "e32ad8a9-a23c-4430-8f94-1f05ae04cc7d" } },                                                   -- 3: Krauser nas ruinas
    { 10063, INICIO, { "bb007e1d-970b-4552-bac3-5fd4aacef043" } },                                                   -- 4: ainda nas ruinas
    { 10136, INICIO, { "7f9e9295-e996-43fa-892e-0506c909e5e1" } },                                                   -- 5: transformado: comeca a ultima
    { 10064, FIM, { "42f96aad-2d0e-468f-9518-d8c87d7f8bec" }, de = 5 },                                              -- 6: Krauser morre
    { 10071, INICIO, { "90add47e-ccaa-48fb-8007-23537a8781e9" } },                                                   -- 7: Saddler: comeca
    { 20119, FIM, { "aa20525e-156d-4be0-b16b-72a9c00834f4" }, de = 7 },                                              -- 8: cai a primeira forma
    { 10139, 120, { "203a05f9-13af-465f-bb98-8a12b33940e5" }, de = 7 },                                              -- 9: comeca a segunda
    { 10158, FIM, { "5ad8f63d-cada-4635-b493-a2749b4cfb13" }, de = 7 },                                              -- 10: Saddler morre
    { 10073, FIM, { "84a8687a-ff5f-4adf-9001-39112d6e5fc4" }, de = 7 },                                              -- 11: a cena depois
}
local CARROS = { ["201F0100"] = "2eebf6e9-0429-45f9-af5b-1c761224ebb6", ["201F0129"] = "dcaa0975-e7b2-49b9-af19-69ec70174655" } -- carrinho -> marca do fim da viagem
local PASSOU = 10         -- segundos com a marca ligada e fora da cena: ja passei dela
local CARREGANDO = 90     -- segundos sem personagem (carregando) em que ainda valho no mesmo capitulo
local DE, ATE = 24000, 26000 -- capitulos em que isto existe

local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 80 then table.remove(linhas, 21) end
    if coop_log_gravar then coop_log_gravar("coop/juntos_log.json", linhas) end
end
local erros = 0
local function outros(seg)
    if coop_outros then return coop_outros(seg) end
    local r = coop_ler_remoto and coop_ler_remoto()
    if r and (coop_remoto_seq or 0) >= 2 and coop_remoto_chegou and os.clock() - coop_remoto_chegou < seg then return { { k = 2, r = r } } end
    return {}
end
local function unico(n) return sdk.get_managed_singleton("chainsaw." .. n) end
local function tem(l, x) if type(l) == "table" then for _, v in pairs(l) do if v == x then return true end end end return false end
local guids = {}
local function ligada(s)
    guids[s] = guids[s] or sdk.find_type_definition("System.Guid"):get_method("Parse(System.String)"):call(nil, s)
    return unico("ScenarioFlagManager"):call("checkFlag(System.Guid)", guids[s]) == true
end
local function cena_de(ids) for i, c in ipairs(CENAS) do if tem(ids, c[1]) then return i, c end end end
local function jt(J) return type(J.r.jt) == "table" and J.r.jt or nil end
local function caido(J) local rv = J.r.rv; return type(rv) == "table" and rv[2] == 1 end

local eu = nil            -- { c, p, t }: como eu estou; nil fora destes capitulos
local desde = {}          -- marca -> desde quando ela esta ligada
local sem_em = nil        -- desde quando nao tenho personagem
local caidos_em = {}      -- cena ou carrinho -> quanto ja tinha esperado quando so sobraram caidos

local passo
local function eu_agora() if not eu then pcall(passo, os.clock()) end; return eu end -- acabou de carregar: olha ja, sem esperar a vez

-- true: nao adianta esperar por ele nesta cena
function coop_juntos_nao_vem(J, ids)
    local i, c = cena_de(ids)
    local d = jt(J)
    if not i or not d or not eu_agora() or d.c ~= eu.c then return true end
    return d.p >= i or c.de ~= nil and d.p < c.de
end
-- o limite de espera: se so faltam caidos, mais 60 s a partir dai
local function limite(chave, total, ha, falta)
    local n = 0
    for _, J in ipairs(outros(3)) do if falta(J) then n = n + 1; if not caido(J) then n = -100 end end end
    if n <= 0 then caidos_em[chave] = nil; return total end
    caidos_em[chave] = caidos_em[chave] or ha
    return math.min(total, caidos_em[chave] + CAIDO)
end
-- quantos segundos esta cena espera pelos outros; nil: nao e daqui. ha: quanto ja esperou
function coop_juntos_espera(ids, ha)
    local i, c = cena_de(ids)
    if not i or not eu_agora() then return nil end
    if not ha then caidos_em[c[1]] = nil; return c[2] end
    return limite(c[1], c[2], ha, function(J)
        local cs = J.r.cs
        return type(cs) == "table" and not tem(cs.i, c[1]) and not tem(cs.s, c[1]) and not coop_juntos_nao_vem(J, ids)
    end)
end
function coop_juntos_carrinho(cod) return CARROS[cod] ~= nil end
function coop_juntos_no_carrinho(J, cod) -- true: vale esperar por ele neste carrinho
    local d = jt(J)
    return d ~= nil and eu_agora() ~= nil and d.c == eu.c and not tem(d.t, cod)
end
-- ele me espera neste carrinho? (o aviso na minha tela)
function coop_juntos_espera_eu(J, cod) local d = jt(J); return d ~= nil and eu ~= nil and d.c == eu.c and not tem(eu.t, cod) end
function coop_juntos_carrinho_max(cod, ha)
    return limite(cod, INICIO, ha, function(J) return J.r.bo ~= cod and coop_juntos_no_carrinho(J, cod) end)
end

passo = function(agora)
    local cm = unico("CharacterManager")
    if not (cm and cm:call("getPlayerContextRef")) then
        sem_em = sem_em or agora
        if agora - sem_em > CARREGANDO then eu, desde = nil, {} end
        return
    end
    sem_em = nil
    local g = unico("CampaignManager")
    local cap = math.floor(tonumber(g and g:call("get_CurrentChapter")) or 0)
    if cap < DE or cap >= ATE then eu, desde = nil, {}; return end
    if not eu or eu.c ~= cap then L("capitulo " .. cap); eu = { c = cap, p = eu and eu.p or 0 } end
    local cs = coop_extras.cs and coop_extras.cs()
    local p = 0
    for i, c in ipairs(CENAS) do
        local on = false
        for _, m in ipairs(c[3]) do on = on or ligada(m) end
        if not on or tem(cs and cs.i, c[1]) then desde[i] = nil
        else
            desde[i] = desde[i] or agora
            if agora - desde[i] >= PASSOU then p = i end
        end
    end
    if p ~= eu.p then L("ja passei da cena " .. (p > 0 and CENAS[p][1] or "nenhuma")); eu.p = p end
    local t = nil
    for cod, m in pairs(CARROS) do if ligada(m) then t = t or {}; t[#t + 1] = cod end end
    eu.t = t
end
local frame = 0
re.on_pre_application_entry("UpdateBehavior", function()
    frame = frame + 1
    if erros >= 60 or frame % (eu and 15 or 60) ~= 7 then return end
    local ok, e = pcall(passo, os.clock())
    if not ok then erros = erros + 1; if erros <= 5 then L("erro: " .. tostring(e):sub(1, 220)) end end
end)
-- Reset scripts com uma destas cenas parada esperando: solta (o jogo so aceita se ela estiver mesmo parada)
re.on_script_reset(function()
    pcall(function() local m = unico("TimelineEventMediator"); for _, c in ipairs(CENAS) do m:call("requestResume", c[1]) end end)
end)

coop_extras = coop_extras or {}
coop_extras.jt = function() return eu end
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    if coop_reset_manual then return end -- a partida e a mesma
    desde, caidos_em = {}, {}
    if eu then eu.p, eu.t = 0, nil end -- a historia voltou: conta de novo
end
function coop_juntos_estado() return { eu = eu, linhas = linhas, erros = erros } end

-- textos do carrinho nos outros idiomas (o coop_idiomas.lua carrega depois deste): es, fr, de, it, ru
local IDI = {
    ["Minecart: waiting for players "] = { "Vagoneta: esperando jugadores ", "Wagonnet : en attente des joueurs ", "Lore: warte auf Spieler ", "Carrello: in attesa dei giocatori ", "Вагонетка: ждём игроков " },
    ["Minecart: waiting for player 1/2"] = { "Vagoneta: esperando al compañero 1/2", "Wagonnet : en attente du partenaire 1/2", "Lore: warte auf den Partner 1/2", "Carrello: in attesa del compagno 1/2", "Вагонетка: ждём напарника 1/2" },
    [" is waiting for you at the minecart"] = { " te espera en la vagoneta", " t'attend au wagonnet", " wartet an der Lore auf dich", " ti aspetta al carrello", " ждёт тебя у вагонетки" },
    ["Your partner is waiting for you at the minecart"] = { "Tu compañero te espera en la vagoneta", "Ton partenaire t'attend au wagonnet", "Dein Partner wartet an der Lore auf dich", "Il tuo compagno ti aspetta al carrello", "Напарник ждёт тебя у вагонетки" },
}
local idi_feito = false
re.on_frame(function()
    if idi_feito or type(coop_idiomas_txt) ~= "table" then return end
    idi_feito = true
    for k, v in pairs(IDI) do if not coop_idiomas_txt[k] then coop_idiomas_txt[k] = v end end
end)
L("script carregado")
