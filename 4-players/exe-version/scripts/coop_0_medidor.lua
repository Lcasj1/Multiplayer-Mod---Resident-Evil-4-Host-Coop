-- RE4 Coop 4P v5: medidor. Quanto cada script gasta por quadro. So existe na pasta quando a tecla M da janela do RE4Coop liga.
-- Ele abre antes dos outros e troca o re.on_frame, o re.on_pre_application_entry e o sdk.hook por versoes que contam o tempo.
-- O relogio anda de 1 em 1 ms: um quadro sozinho nao diz nada, a media de alguns segundos diz.
-- Na tela: os 6 que mais gastam. No arquivo coop/medidor.json: todos, a cada 5 s.
local relogio = os.clock
local soma, vezes, pior = {}, {}, {}   -- por script, nesta janela
local quadro_de = {}                   -- por script, neste quadro
local quadros, lentos, pior_quadro, comeco, antes = 0, 0, 0, relogio(), nil
local pilha = 0                        -- gancho chamado de dentro de outro script: conta so no de fora
local linhas, culpados = {}, {}

local function quem()
    for i = 3, 6 do
        local d = debug and debug.getinfo and debug.getinfo(i, "S")
        local n = d and tostring(d.source):match("([^\\/@]+)%.lua")
        if n and n ~= "coop_0_medidor" then return n end
    end
    return "?"
end
local function contar(nome, f)
    if type(f) ~= "function" then return f end
    return function(...)
        if pilha > 0 then return f(...) end
        pilha = 1
        local a = relogio()
        local r = table.pack(pcall(f, ...))
        local d = relogio() - a
        pilha = 0
        soma[nome], vezes[nome] = (soma[nome] or 0) + d, (vezes[nome] or 0) + 1
        quadro_de[nome] = (quadro_de[nome] or 0) + d
        if not r[1] then error(r[2], 0) end
        return table.unpack(r, 2, r.n)
    end
end
local re_frame, re_pre, sdk_hook = re.on_frame, re.on_pre_application_entry, sdk.hook
re.on_frame = function(f) return re_frame(contar(quem(), f)) end
re.on_pre_application_entry = function(n, f) return re_pre(n, contar(quem(), f)) end
sdk.hook = function(m, a, d, ...) local n = quem() .. " (ganchos)"; return sdk_hook(m, contar(n, a), contar(n, d), ...) end
-- o posicao.lua e o ultimo do mod: chama isto no fim, e os scripts de outros mods que abrem depois ficam de fora
function coop_medidor_fim() re.on_frame, re.on_pre_application_entry, sdk.hook, coop_medidor_fim = re_frame, re_pre, sdk_hook, nil end

local function fechar(agora)
    local l, total = {}, 0
    for n, s in pairs(soma) do l[#l + 1] = { n, s * 1000 / quadros, vezes[n] / quadros, (pior[n] or 0) * 1000 }; total = total + s end
    table.sort(l, function(a, b) return a[2] > b[2] end)
    local fps = quadros / math.max(0.001, agora - comeco)
    linhas = { string.format("medidor: mod %.1f ms de %.1f ms por quadro (%.0f fps)  |  quadros lentos %d, o pior %.0f ms", total * 1000 / quadros, 1000 / math.max(1, fps), fps, lentos, pior_quadro * 1000) }
    for i = 1, math.min(6, #l) do linhas[#linhas + 1] = string.format("%5.2f ms  %s  (pior %.0f ms)", l[i][2], l[i][1], l[i][4]) end
    local s = {}
    for _, x in ipairs(l) do s[#s + 1] = string.format("%.3f ms | %.1f chamadas | pior %.0f ms | %s", x[2], x[3], x[4], x[1]) end
    local jog = coop_outros and #coop_outros(3) + 1 or 1
    local t = { quando = os.date("%H:%M:%S"), jogadores = jog, resumo = linhas[1], scripts = s, lentos = culpados }
    if coop_log_gravar then coop_log_gravar("coop/medidor.json", t) end
    soma, vezes, pior, quadros, lentos, pior_quadro, comeco = {}, {}, {}, 0, 0, 0, agora
end
re_frame(function() -- o primeiro a rodar: fecha a conta do quadro anterior
    local agora = relogio()
    local do_mod, maior, maior_n = 0, 0, "?"
    for n, d in pairs(quadro_de) do
        do_mod = do_mod + d
        if d > (pior[n] or 0) then pior[n] = d end
        if d > maior then maior, maior_n = d, n end
    end
    quadro_de = {}
    if antes then
        local dt = agora - antes
        quadros = quadros + 1
        if dt > pior_quadro then pior_quadro = dt end
        if dt > 0.035 then -- quadro lento: anota se o tempo foi do mod ou do jogo
            lentos = lentos + 1
            culpados[#culpados + 1] = string.format("%s quadro de %.0f ms, mod %.0f ms (%s %.0f)", os.date("%H:%M:%S"), dt * 1000, do_mod * 1000, maior_n, maior * 1000)
            if #culpados > 60 then table.remove(culpados, 1) end
        end
    end
    antes = agora
    if agora - comeco >= 5 and quadros > 0 then pcall(fechar, agora) end
    for i, t in ipairs(linhas) do draw.text(t, 20, 520 + i * 18, i == 1 and 0xFF66DDFF or 0xFFFFFFFF) end
end)
