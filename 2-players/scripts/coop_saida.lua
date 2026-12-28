-- v118: sair do jogo sem ficar preso na tela preta (o mesmo arquivo nas versoes de 2 e de 4 jogadores).
-- Em 28/12 o jogo ficou 3 min e 20 s em "Fechar o jogo.": andando, mas sem terminar. Para fechar, o jogo passa para o estado
-- GameStateTerminate e espera uma lista de coisas (cenas, videos, catalogos); se uma nao termina, ele espera para sempre. Antes disso o menu
-- principal tambem tem de sair (tela escurecida, cena e pasta do menu fora). So foi visto saindo de uma partida: partida, menu, fechar.
-- Aqui: 1) fora do fechamento este arquivo so olha, 2 vezes por segundo, em que estado o jogo esta; 2) se o fechamento passar de ESPERA
-- segundos, e o jogo nao estiver salvando, pede o fim pela funcao do proprio motor (via.Application.exit(0)): o ultimo passo do GameStateTerminate termina
-- numa funcao do motor com esse mesmo formato; 3) se nem assim, aparece na tela o que apertar; 4) coop/saida_log.json diz o que o jogo esperava.
-- Nao mexe em mais nada: nenhum gancho, nenhuma peca do jogo mudada antes da hora.
local ESPERA = 10        -- s fechando antes de pedir o fim (uma saida normal leva menos de 6)
local SEM_SALVAR = 3     -- s seguidos sem o jogo salvar
local AVISO = 12         -- s depois do pedido ate o aviso na tela
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 60 then table.remove(linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/saida_log.json", linhas) end
end
-- o registro da ultima saida presa fica guardado quando o jogo abre de novo
pcall(function()
    local v = json.load_file("coop/saida_log.json")
    for _, l in ipairs(type(v) == "table" and v or {}) do if tostring(l):find("fechando ha", 1, true) then json.dump_file("coop/saida_presa.json", v); break end end
end)
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local function unico(n) local ok, o = pcall(sdk.get_managed_singleton, n); return ok and o or nil end
local function nome(t) -- System.Type -> nome curto
    if not t then return nil end
    local ok, s = pcall(function() return t:call("get_FullName") end)
    return ok and type(s) == "string" and s:match("([^%.]+)$") or nil
end
local function estados(mm)
    local ok, a, b = pcall(function() return nome(mm:call("get_CurrStateType")), nome(mm:call("get_NextStateType")) end)
    if ok then return a, b end
end
local function na_fila(mm) -- o pedido de fechar ainda na fila do jogo, antes de o menu comecar a sair (+0x20: fila; cada pedido tem o estado em +0x10)
    local ok, n = pcall(function()
        local f = sdk.to_managed_object(mm:read_qword(0x20))
        if not f or f:call("get_Count") < 1 then return nil end
        return nome(sdk.to_managed_object(f:call("Peek"):read_qword(0x10)))
    end)
    return ok and n or nil
end
local function fechando(a, b) return a ~= nil and a:find("Terminate", 1, true) ~= nil or b ~= nil and b:find("Terminate", 1, true) ~= nil end
local function salvando() -- sem conseguir perguntar, conta como salvando: na duvida nao forca
    local s = unico("share.SaveDataManager") or unico("chainsaw.SaveDataManager")
    local ok, v = pcall(function() return s:call("get_IsBusy") end)
    return not (ok and v == false)
end
-- o que o jogo espera para fechar: so leitura
local PERGUNTAS = {
    { "cenas em 3D", "chainsaw.EnvSceneManager", "isWaitAll" }, { "lugares", "chainsaw.LocationSceneManager", "isWaitAll" },
    { "capitulo", "chainsaw.ChapterSceneManager", "isWaitAll" }, { "regiao", "chainsaw.PrefectureSceneManager", "isWaitAll" },
    { "cenas da fase", "chainsaw.StageTiedSceneManager", "isWaitAll" }, { "cutscenes", "chainsaw.TimelineEventMediator", "get_IsAllUnloaded" },
    { "videos", "chainsaw.MovieMediator", "get_IsAllUnloaded" }, { "catalogos", "share.CatalogManager", "isUnloadedAll" },
}
local function retrato(mm)
    local falta, sem = {}, {}
    for _, p in ipairs(PERGUNTAS) do
        local o = unico(p[2])
        local ok, v = pcall(function() return o:call(p[3]) end)
        if not o or not ok or v == nil then sem[#sem + 1] = p[1] elseif v ~= true then falta[#falta + 1] = p[1] end
    end
    local passo, dentro = "?", "?"
    pcall(function() passo = tostring(mm:read_dword(0x10)) end)
    pcall(function() -- passo do estado atual (+0x68 no GameStateTerminate, +0x70 no menu principal)
        local e = sdk.to_managed_object(mm:read_qword(0x28))
        local s = e and sdk.to_managed_object(e:read_qword(0x10))
        local n = s and s:get_type_definition():get_name() or ""
        if n == "GameStateTerminate" then dentro = tostring(s:read_dword(0x68))
        elseif n == "GameStateMainMenu" then -- para sair do menu: tela escurecida (1 ou 2), cena do menu fora (+0x60) e so entao a pasta dele
            dentro = tostring(s:read_dword(0x70))
            if s:read_byte(0x60) ~= 1 then falta[#falta + 1] = "cena do menu" end
            local tela = sdk.to_managed_object(sdk.to_managed_object(unico("share.FadeManager"):read_qword(0x10)):read_qword(0x20)):read_dword(0x68)
            if tela ~= 1 and tela ~= 2 then falta[#falta + 1] = "tela escurecida (" .. tostring(tela) .. ")" end
        end
    end)
    return "passo " .. passo .. "/" .. dentro .. ", falta: " .. (#falta > 0 and table.concat(falta, ", ") or "nada da lista")
        .. (#sem > 0 and " (sem resposta: " .. table.concat(sem, ", ") .. ")" or "") .. (salvando() and ", salvando" or "")
end

local visto, vez = nil, -10
local desde, livre, pedido, foto = nil, nil, nil, -10 -- desde quando fecha; sem salvar desde; hora do pedido; ultimo retrato
local aviso = false
local function olhar(agora)
    local mm = unico("share.MainModeManager")
    if not mm then return end
    local a, b = estados(mm)
    if a and not b then b = na_fila(mm) end
    local s = tostring(a) .. (b and " -> " .. b or "")
    if s ~= visto then visto = s; L("jogo: " .. s) end
    if not fechando(a, b) then desde, livre, pedido, aviso = nil, nil, nil, false; return end
    if not desde then desde, foto = agora, agora end
    if salvando() then livre = nil else livre = livre or agora end
    if agora - desde >= 5 and agora - foto >= 5 and agora - desde < 60 then foto = agora; L(string.format("fechando ha %.0f s: ", agora - desde) .. retrato(mm)) end
    local solto = livre and agora - livre >= SEM_SALVAR
    if not pedido and solto and agora - desde >= ESPERA then
        pedido = agora
        local ok, e = pcall(function() sdk.find_type_definition("via.Application"):get_method("exit"):call(nil, 0) end)
        L(ok and "pedi o fim ao motor do jogo" or "nao consegui pedir o fim: " .. tostring(e):sub(1, 160))
        pcall(json.dump_file, "coop/saida_log.json", linhas) -- na hora: o jogo pode fechar ja
    end
    aviso = pedido ~= nil and solto and agora - pedido >= AVISO
end
re.on_frame(function()
    local agora = os.clock()
    if agora - vez >= 0.5 or agora < vez then
        vez = agora
        local ok, e = pcall(olhar, agora)
        if not ok and visto ~= "erro" then visto = "erro"; L("erro: " .. tostring(e):sub(1, 160)) end
    end
    if aviso then
        local t = TR("O jogo não terminou de fechar. Aperte Alt+F4.", "The game didn't finish closing. Press Alt+F4.")
        draw.filled_rect(20, 60, 420, 34, 0xB0100C0C)
        draw.text(t, 34, 69, 0xFFFFFFFF)
    end
end)
function coop_saida_estado() return { desde = desde, pedido = pedido, aviso = aviso, linhas = linhas } end -- para teste
local IDI = {
    ["The game didn't finish closing. Press Alt+F4."] = { "El juego no terminó de cerrarse. Pulsa Alt+F4.", "Le jeu ne s'est pas fermé. Appuie sur Alt+F4.",
        "Das Spiel wurde nicht ganz geschlossen. Drücke Alt+F4.", "Il gioco non si è chiuso del tutto. Premi Alt+F4.", "Игра не закрылась до конца. Нажмите Alt+F4." },
}
re.on_frame(function()
    if not IDI or type(coop_idiomas_txt) ~= "table" then return end
    for k, v in pairs(IDI) do if not coop_idiomas_txt[k] then coop_idiomas_txt[k] = v end end
    IDI = nil
end)
