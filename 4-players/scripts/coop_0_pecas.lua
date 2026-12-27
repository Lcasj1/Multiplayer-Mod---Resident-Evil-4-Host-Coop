-- v111: nenhuma copia fica parada no cenario.
-- O corpo do personagem trocado (F10) e os bonecos dos outros sao objetos que o co-op cria. Quando o seu corpo trocava (jogo novo,
-- save, area nova), o script esquecia os antigos sem esconder: eles so sumiam se ainda estivessem pendurados no corpo de agora. Foi
-- assim que sobrou um Salazar parado na tela com dois jogadores. Agora todo objeto criado entra numa lista, e o que nenhum script
-- esta usando some sozinho, tambem na tela inicial e ao reiniciar os scripts. So mexe no que o proprio co-op criou.
local lista = {}                       -- { go, dono, em }
coop_pecas_dono = {}                   -- dono -> function() que volta { [endereco] = true } do que esta em uso
local quadro, sumiram = 0, 0
local function vivo(go) local ok, v = pcall(function() return go:read_qword(0x20) ~= 0 end); return ok and v end
local function some(go)
    if not vivo(go) then return end
    pcall(function() go:call("set_DrawSelf", false) end)
    pcall(function() go:call("set_Name", "coop_apagado") end)
end
function coop_peca_nova(go, dono)
    if go then lista[#lista + 1] = { go = go, dono = dono, em = os.clock() } end
    return go
end
function coop_pecas_varrer()
    local usos, resta, agora = {}, {}, os.clock()
    for _, p in ipairs(lista) do
        local u = usos[p.dono]
        if u == nil then
            local f = coop_pecas_dono[p.dono]
            local ok, r = pcall(f or function() return {} end)
            u = ok and r or false; usos[p.dono] = u
        end
        if u == false or u[p.go:get_address()] then p.fora = nil; resta[#resta + 1] = p
        elseif agora - p.em < 0.5 then resta[#resta + 1] = p
        else
            some(p.go)
            -- confere mais uma vez na volta seguinte antes de esquecer
            if not p.fora then p.fora = true; sumiram = sumiram + 1; resta[#resta + 1] = p end
        end
    end
    lista = resta
end
function coop_pecas_conta() return #lista, sumiram end -- para teste
re.on_frame(function()
    quadro = quadro + 1
    if quadro % 30 == 7 and #lista > 0 then pcall(coop_pecas_varrer) end
end)
re.on_script_reset(function()
    for _, p in ipairs(lista) do some(p.go) end
    lista = {}
end)
