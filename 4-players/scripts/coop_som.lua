-- v74: arma que voce nao tem (DLC ou outra) tambem toca som; vozes do Leon caladas/trocadas nos outros personagens.
-- v79: registros (logs) gravados no maximo a cada 2 s, todos juntos, em vez de a cada linha nova (cada gravacao
-- de arquivo custa ~1 ms no quadro; no meio do tiroteio eram varias por segundo)
if not coop_log_gravar then
    local pend, ult = {}, 0
    function coop_log_gravar(arq, t) pend[arq] = t end
    re.on_frame(function()
        if next(pend) == nil then return end
        local a = os.clock()
        if a - ult < 2 then return end
        ult = a
        for arq, t in pairs(pend) do pcall(json.dump_file, arq, t, -1) end
        pend = {}
    end)
end
-- RE4 Coop v53: sons do parceiro. Cada som que o jogo toca no seu Leon (passos, voz, roupa) ou nas suas armas
-- (tiro, recarga, arremesso) vira um numero (o id do som) que vai no pacote. No outro PC o mesmo som toca no
-- corpo do "Player 2", entao voce ouve o parceiro andando, atirando e recarregando no lugar onde ele esta.
local SIG_CRIAR = "createRequestInfo(soundlib.SoundTriggerInfo, via.GameObject, via.GameObject, System.UInt32, System.Boolean, System.Boolean, System.UInt32, via.simplewwise.CallbackType, System.Action`1<soundlib.SoundManager.RequestInfo>, System.Action`1<soundlib.SoundManager.RequestInfo>, System.Action`1<soundlib.SoundManager.RequestInfo>, System.Action`1<soundlib.SoundManager.RequestInfo>)"
local SIG_TOCAR = "trigger(soundlib.SoundManager.RequestInfo)"
local ligado = true
local seq, saida = os.time() * 100, {}   -- sons que vao no pacote: { n, k, s, j, t }; comeca pela hora (nunca repete numero)
local pedidos = {}                 -- pedido de som -> dados, ate ele tocar
local tocando = false              -- true enquanto este script toca um som do parceiro (para nao mandar de volta)
local meu_corpo = nil
local dono_cache = {}              -- endereco do objeto da arma -> true se a arma e sua
local ultimo_n, vistos = {}, {} -- por jogador
local tocados, perdidos = 0, 0
local f4_antes, eco_n, eco_antes = false, 0, false
local txt = "som: aguardando"

local verificar, estat, metodo_vez, quadro, ultimo_resumo = {}, {}, 0, 0, 0
local function conta(m, chave)
    estat[m] = estat[m] or {}
    estat[m][chave] = (estat[m][chave] or 0) + 1
end
local log = {}
local function L(t) log[#log + 1] = os.date("%H:%M:%S ") .. t; if #log > 80 then table.remove(log, 1) end; coop_log_gravar("coop/som_log.json", log) end

function coop_som_ligado(v) if v ~= nil then ligado = v end; return ligado end

local function nome_go(go) local ok, n = pcall(function() return go:call("get_Name") end); return ok and n or "" end

local function arma_minha(go)
    local a = go:get_address()
    local c = dono_cache[a]
    if c ~= nil then return c end
    c = false
    pcall(function()
        for _, tipo in ipairs({ "chainsaw.Gun", "chainsaw.Melee" }) do
            local comp = go:call("getComponent(System.Type)", sdk.typeof(tipo))
            local dono = comp and comp:get_field("<OwnerGameObject>k__BackingField")
            if dono then c = meu_corpo ~= nil and dono:get_address() == meu_corpo; break end
        end
    end)
    dono_cache[a] = c
    return c
end

-- 1) quando o jogo monta um pedido de som num container seu (corpo ou arma), o id do som entra no pacote.
-- v55: o gancho roda em varias linhas do jogo ao mesmo tempo (o som e feito fora do quadro principal),
-- entao ele so compara numeros: o endereco do container contra a lista dos seus, montada no quadro principal.
-- So quando bate e que ele le o id do som. (A versao anterior lia nome e dono de todo som do jogo e derrubava o jogo.)
local meus_conts = {}      -- endereco do container -> "c" (corpo) ou nome da arma; montado no on_frame
local meus_flash = {}      -- endereco do componente do clarao -> nome da arma
local corpo_end = 0
-- v74: vozes. cabeca_hash = junta "Head" (as vozes do Leon saem dela). eu_trocado = voce esta com outro personagem.
local cabeca_hash, eu_trocado = 0, false
-- vozes de dano: os numeros dos gatilhos sao os mesmos no Leon e em todos os personagens (nomes conferidos: play_cha0_vo_act_dmg_s...)
local VOZ_DANO = {
    [419213464] = "leve", [312934744] = "medio", [712466065] = "forte", [3894467164] = "forte 2",
    [788245862] = "fogo", [1173674411] = "choque", [747765203] = "choque forte", [895965152] = "gelo",
    [2793847304] = "morte", [988011787] = "morte 2", [667389037] = "morte grito", [4083469745] = "morte grito 2",
    [1773445295] = "morte fogo", [3136955154] = "morte gelo",
}
local dano_agora = nil -- ultima voz de dano que o jogo pediu no seu corpo (so para o registro)
local calar_leon, voz_personagem = true, true
pcall(function()
    local c = json.load_file("coop/vozes.json")
    if type(c) == "table" then
        if c.calar ~= nil then calar_leon = c.calar == true end
        if c.personagem ~= nil then voz_personagem = c.personagem == true end
    end
end)
pcall(function()
    local m = sdk.find_type_definition("soundlib.SoundContainer"):get_method(SIG_CRIAR)
    sdk.hook(m, function(args)
        if tocando or not ligado then return end
        local k = meus_conts[sdk.to_int64(args[2])]
        if not k then return end
        if k ~= "c" then
            -- arma: so quando o som e no seu corpo ou sem alvo (o som da granada no chao fica fora)
            local alvo = sdk.to_int64(args[5])
            if alvo ~= 0 and alvo ~= corpo_end then return end
        end
        pcall(function()
            local ti = sdk.to_managed_object(args[3])
            local id = ti and ti:get_field("_TriggerId")
            if not id then return end
            -- v74: vai junto o evento do som (e) e se e voz (v: 3 dano, 2 as outras). A voz do Leon fica na cabeca e toca 1 por vez.
            local e = ti:get_field("_EventId") or 0
            local v = 0
            -- so marca quando voce esta com outro personagem: o parceiro cala essa voz do Leon ou troca pelo gemido do personagem
            if k == "c" and eu_trocado and cabeca_hash ~= 0 and ti:get_field("_OffsetJointHash") == cabeca_hash and ti:get_field("_Limit") == 1 then
                v = VOZ_DANO[id] and 3 or 2
                if v == 3 then dano_agora = id end
            end
            seq = seq + 1
            saida[#saida + 1] = { n = seq, k = k, s = id, j = sdk.to_int64(args[6]) & 0xFFFFFFFF, t = os.clock(), e = e, v = v }
        end)
    end, function(r) return r end)
end)

-- v55: clarao do tiro. Quando a sua arma desenha o clarao, vai no pacote um evento com s = 0.
local ultimo_elemento = {}   -- nome da arma -> o clarao que ela usou por ultimo
local lugar_flash, olhar_flash = {}, {} -- v95: nome da arma -> onde o jogo pos o clarao dela; armas que acabaram de atirar
pcall(function()
    local m = sdk.find_type_definition("chainsaw.EPVExpertMuzzleFlashCustom"):get_method("playEffect(chainsaw.EPVExpertMuzzleFlashCustomData.Element)")
    sdk.hook(m, function(args)
        if tocando or not ligado then return end
        local n = meus_flash[sdk.to_int64(args[2])]
        if not n then return end
        pcall(function()
            local el = sdk.to_managed_object(args[3])
            if el and not ultimo_elemento[n] then ultimo_elemento[n] = el:add_ref() end
            if not lugar_flash[n] then olhar_flash[n] = quadro + 3 end
            seq = seq + 1
            saida[#saida + 1] = { n = seq, k = n, s = 0, j = 0, t = os.clock() }
        end)
    end, function(r) return r end)
end)

-- o que vai no pacote: sons do ultimo segundo (o pacote vai varias vezes, o outro lado ignora repetidos)
function coop_lista_sons()
    local agora, l = os.clock(), {}
    local i = 1
    while saida[i] and (agora - saida[i].t > 1.0 or #saida - i >= 40) do i = i + 1 end
    if i > 1 then
        local nova = {}
        for x = i, #saida do nova[#nova + 1] = saida[x] end
        saida = nova
    end
    for _, e in ipairs(saida) do l[#l + 1] = { e.n, e.k, e.s, e.j, e.e or 0, e.v or 0 } end
    return l
end
-- v75: arquivo de som de cada arma que tocou no ultimo segundo (ex.: wp4201 -> snd_cont_wp_4201.user).
-- O outro PC carrega esse arquivo e toca o som EXATO da arma, mesmo sem ter a arma.
local ud_minhas = {}
function coop_lista_sons_armas()
    local t, tem = {}, false
    for _, e in ipairs(saida) do
        if e.k ~= "c" and ud_minhas[e.k] and not t[e.k] then t[e.k] = ud_minhas[e.k]; tem = true end
    end
    return tem and t or nil
end

-- 3) tocar no Player 2 os sons que o parceiro mandou
local cache_cont = {}   -- chave -> { cont, go, lista = { id -> SoundTriggerInfo } }
-- O pedido de som e de clarao sai deste script e quem faz e outra parte do jogo, logo depois. Pedido com objeto que o jogo ja
-- apagou pode fechar o jogo, e o REFramework nao segura. Peca do jogo apagada perde a ligacao com o objeto dela (0x10 = 0).
-- So vale para peca que ja foi vista viva: se a conta nao servir neste jogo, tudo fica como antes.
local function sumiu(comp) local ok, v = pcall(function() return comp:read_qword(0x10) == 0 end); return ok and v end
local function morto(c) return c.viva and sumiu(c.cont) end -- c = o que container_de devolve
local function container_de(go, chave)
    local c = cache_cont[chave]
    if c and c.go_end == go:get_address() and not morto(c) then return c end
    c = { go_end = go:get_address(), lista = {} }
    pcall(function()
        for _, comp in ipairs(go:call("get_Components"):get_elements()) do
            local td = comp:get_type_definition()
            local t, voltas = td, 0
            while t and voltas < 8 do
                if t:get_full_name() == "soundlib.SoundContainer" then c.cont = comp; break end
                t = t:get_parent_type(); voltas = voltas + 1
            end
            if c.cont then break end
        end
        if c.cont then
            c.cont = c.cont:add_ref()
            c.viva = not sumiu(c.cont)
            for _, ti in ipairs(c.cont:get_field("_TriggerInfoList"):get_field("_items"):get_elements()) do
                if ti then c.lista[ti:get_field("_TriggerId")] = ti:add_ref() end
            end
        end
    end)
    cache_cont[chave] = c
    return c
end

local function cena() return sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()") end

-- o boneco do jogador k, se ele esta montado e aparecendo
local function boneco_de(k)
    local b = coop_bonecos and coop_bonecos[k]
    local go = b and b.go()
    return go and b.visivel() and go or nil
end

-- conferencia: um pedido aceito pelo motor de som ganha um PlayingId diferente de 0
local SIG_POS = "trigger(System.UInt32, via.vec3, via.GameObject, System.UInt32, via.simplewwise.CallbackType, System.Action`1<soundlib.SoundManager.RequestInfo>, System.Action`1<soundlib.SoundManager.RequestInfo>, System.Action`1<soundlib.SoundManager.RequestInfo>, System.Action`1<soundlib.SoundManager.RequestInfo>)"
local function conferir()
    local resta = {}
    for _, v in ipairs(verificar) do
        if quadro - v.f >= 10 then
            pcall(function()
                local pid = v.req:call("get_PlayingId")
                local reg = v.req:call("get_GameObjectRegistered")
                conta(v.m, (pid and pid ~= 0) and "tocando" or "sem_id")
                if reg then conta(v.m, "registrado") end
            end)
        else resta[#resta + 1] = v end
    end
    verificar = resta
    if os.clock() - ultimo_resumo > 30 and next(estat) then
        ultimo_resumo = os.clock()
        local t = {}
        for m, e in pairs(estat) do
            local p = {}
            for k2, n in pairs(e) do p[#p + 1] = k2 .. "=" .. n end
            t[#t + 1] = "metodo " .. m .. ": " .. table.concat(p, " ")
        end
        table.sort(t)
        L("conferencia: " .. table.concat(t, " | "))
    end
end

-- sua arma pelo nome (wp4000...): ha varios objetos com o mesmo nome, so serve o que tem a arma de verdade
local armas_cache, armas_lidas_em = {}, -1000
local armas_comp = {} -- nome -> a peca (Gun ou Melee) da arma, para saber se o jogo ja apagou ela
local function arma_por_nome(nome)
    for n, comp in pairs(armas_comp) do if sumiu(comp) then armas_comp[n], armas_cache[n], armas_lidas_em = nil, nil, -1000 end end
    local go = armas_cache[nome]
    if go and os.clock() - armas_lidas_em < 10 then return go end
    if os.clock() - armas_lidas_em < 1 then return go end
    armas_lidas_em, armas_cache, armas_comp = os.clock(), {}, {}
    pcall(function()
        local eu = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef"):call("get_BodyGameObject"):get_address()
        for _, tipo in ipairs({ "chainsaw.Gun", "chainsaw.Melee" }) do
            local cs = cena():call("findComponents(System.Type)", sdk.typeof(tipo))
            for _, comp in ipairs(cs and cs:get_elements() or {}) do
                pcall(function()
                    local dono = comp:get_field("<OwnerGameObject>k__BackingField")
                    if dono and dono:get_address() == eu then
                        local g = comp:call("get_GameObject")
                        armas_cache[nome_go(g)] = g:add_ref()
                        armas_comp[nome_go(g)] = not sumiu(comp) and comp:add_ref() or nil
                    end
                end)
            end
        end
    end)
    return armas_cache[nome]
end

-- v74: arma que voce nao tem (ou de DLC): os gatilhos (tiro, recarga, cair a capsula...) tem o mesmo numero em
-- todas as armas; o que muda e o evento de som. Entao usa o gatilho de uma arma sua (da mesma familia, se tiver)
-- e troca o evento pelo da arma do parceiro. Se esse evento nao estiver carregado no seu jogo (fica sem som),
-- o script percebe e passa a usar o som da sua arma mesmo.
local por_gatilho, por_gatilho_em = {}, -1000
local function montar_por_gatilho()
    if os.clock() - por_gatilho_em < 3 then return end
    por_gatilho_em = os.clock()
    local idx = {}
    arma_por_nome("")
    for nome, go in pairs(armas_cache) do
        local c = container_de(go, nome)
        if c.cont then
            for id, ti in pairs(c.lista) do
                idx[id] = idx[id] or {}
                table.insert(idx[id], { c = c, nome = nome, ti = ti })
            end
        end
    end
    por_gatilho = idx
end
local function substituto(k, id)
    montar_por_gatilho()
    local l = por_gatilho[id]
    if not l or #l == 0 then return nil end
    for i = #l, 1, -1 do if morto(l[i].c) then table.remove(l, i) end end -- arma guardada ou trocada ha pouco
    local fam, cat = k:sub(1, 4), k:sub(1, 3)
    for _, x in ipairs(l) do if x.nome:sub(1, 4) == fam then return x end end
    for _, x in ipairs(l) do if x.nome:sub(1, 3) == cat then return x end end
    return l[1]
end
local evento_ruim, evento_bom, clones_ti, testes_evento, testando = {}, {}, {}, {}, {}
-- v75: som EXATO da arma que voce nao tem: carrega o arquivo de som dela (o mesmo que a arma do parceiro usa,
-- ex.: snd_cont_wp_4201.user) e toca o gatilho de la. O arquivo leva 1 a 3 s para carregar; ate la vale a reserva.
local ud_dele, ud_cache, ud_ruim, exato_nil = {}, {}, {}, {}
local function ti_exato(k, id)
    local p = ud_dele[k]
    if not p or ud_ruim[p] then return nil end
    local u = ud_cache[p]
    if not u then
        local ok, x = pcall(function() return sdk.create_userdata("soundlib.SoundContainerListData", p) end)
        if not (ok and x) then ud_ruim[p] = true; return nil end
        u = { ud = x:add_ref(), em = os.clock() }
        ud_cache[p] = u
        L("carregando o som da arma " .. k .. " do parceiro")
    end
    if not u.lista then
        local l, n = {}, 0
        local function juntar(d)
            for _, x in ipairs(d:get_field("_UserDataList"):get_elements()) do
                pcall(function()
                    for _, ti in ipairs(x:get_field("_TriggerInfoList"):get_field("_items"):get_elements()) do
                        if ti then l[ti:get_field("_TriggerId")] = ti:add_ref(); n = n + 1 end
                    end
                end)
            end
        end
        pcall(function()
            -- primeiro os sons comuns, depois os da arma (os da arma ganham)
            for _, b in ipairs(u.ud:get_field("_BaseUserDataList"):get_elements()) do if b then juntar(b) end end
            juntar(u.ud)
        end)
        if n > 0 then
            u.lista = l
            L("som da arma " .. k .. " carregado (" .. n .. " sons)")
        elseif os.clock() - u.em > 8 then
            ud_ruim[p] = true -- o arquivo nao existe neste jogo (ex.: DLC que voce nao tem)
            L("o som da arma " .. k .. " nao existe neste jogo: fica o som de reserva")
        end
        if not u.lista then return nil end
    end
    return u.lista[id]
end
local function ti_com_evento(ti, e)
    if type(e) ~= "number" or e == 0 or evento_ruim[e] then return ti, false end
    local okb, base_e = pcall(function() return ti:get_field("_EventId") end)
    if okb and base_e == e then return ti, false end
    local chave = tostring(ti:get_address()) .. ":" .. tostring(e)
    local cl = clones_ti[chave]
    if not cl then
        local ok, x = pcall(function()
            local y = ti:call("MemberwiseClone")
            y = y:add_ref()
            y:set_field("_EventId", e)
            return y
        end)
        if not (ok and x) then evento_ruim[e] = true; return ti, false end
        cl = x
        clones_ti[chave] = cl
    end
    return cl, not evento_bom[e]
end
local function conferir_eventos()
    local resta = {}
    for _, t in ipairs(testando) do
        if quadro - t.f >= 12 then
            local pid = 0
            pcall(function() pid = t.req:call("get_PlayingId") or 0 end)
            if pid ~= 0 then
                evento_bom[t.e] = true
            elseif (testes_evento[t.e] or 0) >= 2 then
                evento_ruim[t.e] = true
                L("som da arma " .. tostring(t.k) .. " nao esta carregado aqui: usando o som da sua " .. tostring(t.base))
            end
        else resta[#resta + 1] = t end
    end
    testando = resta
end

-- vozes de dano. Com outro personagem (Ada, Ashley, Krauser...) as vozes do Leon ficam caladas, menos as de dano:
-- nessas, o gatilho do Leon passa a tocar o evento do personagem. Quem decide a hora, o volume e o limite continua
-- sendo o proprio jogo, entao nao sai voz dobrada nem repetida. O som vem dos arquivos do jogo de cada um.
local PASTA_VOZ = "/Sound/Resource/Container/Character/snd_cont_"
local ARQ_VOZ = {
    Ashley = { "_Chainsaw" .. PASTA_VOZ .. "cha1.user" },                                                   -- a parte dela na campanha
    Ada = { "_Mercenaries" .. PASTA_VOZ .. "chi4.user" },
    Luis = { "_Mercenaries" .. PASTA_VOZ .. "chi1.user", "_Chainsaw" .. PASTA_VOZ .. "cha3.user" },         -- reserva: o da campanha
    Krauser = { "_Mercenaries" .. PASTA_VOZ .. "chi2.user" },
    HUNK = { "_Mercenaries" .. PASTA_VOZ .. "chi3.user" },
    Hunnigan = { "_Mercenaries" .. PASTA_VOZ .. "chi4.user" }, -- v112: o jogo nao tem gritos de dano dela (so as falas do radio): usa os da Ada
    Wesker = { "_Mercenaries" .. PASTA_VOZ .. "chi5.user" },
    Salazar = { "_Chainsaw" .. PASTA_VOZ .. "chf6.user" },                                                  -- o da luta com ele
}
-- v90: o Salazar nao e jogavel, entao os gatilhos dele tem outros numeros. Aqui vao direto os eventos das falas curtas dele:
-- gemido de menos de 1 s no dano leve e grito de 2 a 3 s no resto (as outras falas da luta passam de 5 s).
local SLZ_GEMIDO, SLZ_GRITO = 439532877, 1062968888 -- play_chf6_vo_act_slzr_atk_s e play_chf6_vo_act_slzr_dmg_l
local EVENTO_VOZ = {
    Salazar = {
        [419213464] = SLZ_GEMIDO, [312934744] = SLZ_GRITO, [712466065] = SLZ_GRITO, [3894467164] = SLZ_GRITO, [788245862] = SLZ_GRITO,
        [1173674411] = SLZ_GRITO, [747765203] = SLZ_GRITO, [895965152] = SLZ_GRITO, [2793847304] = SLZ_GRITO, [988011787] = SLZ_GRITO,
        [667389037] = SLZ_GRITO, [4083469745] = SLZ_GRITO, [1773445295] = SLZ_GRITO, [3136955154] = SLZ_GRITO,
    },
}
-- o personagem nao tem essa voz: usa a mais parecida dele
local VOZ_PARECIDA = {
    [419213464] = { 312934744 }, [312934744] = { 712466065, 419213464 }, [712466065] = { 312934744 },
    [3894467164] = { 712466065 }, [788245862] = { 712466065 }, [1173674411] = { 712466065 }, [747765203] = { 1173674411, 712466065 },
    [895965152] = { 712466065 }, [2793847304] = { 988011787 }, [988011787] = { 2793847304 }, [667389037] = { 988011787, 2793847304 },
    [4083469745] = { 667389037, 988011787 }, [1773445295] = { 667389037, 988011787 }, [3136955154] = { 988011787 },
}
local voz_cache = {} -- nome -> { estado = "carregando"/"ok"/"falhou", lista = { id do gatilho -> SoundTriggerInfo do personagem } }
local function voz_de(nome)
    local v = voz_cache[nome]
    if v and v.estado ~= "carregando" then return v end
    local arqs = ARQ_VOZ[nome]
    if not v then
        v = { estado = arqs and "carregando" or "falhou", lista = {}, i = 1 }
        voz_cache[nome] = v
        if not arqs then return v end
    end
    if v.lido_em and os.clock() - v.lido_em < 0.3 then return v end
    v.lido_em = os.clock()
    if not v.ud then
        local ok, x = pcall(function() return sdk.create_userdata("soundlib.SoundContainerListData", arqs[v.i]):add_ref() end)
        v.ud, v.em = ok and x or nil, os.clock()
    end
    local n = 0
    if v.ud then
        pcall(function()
            for _, x in ipairs(v.ud:get_field("_UserDataList"):get_elements()) do
                pcall(function()
                    for _, ti in ipairs(x:get_field("_TriggerInfoList"):get_field("_items"):get_elements()) do
                        if ti and EVENTO_VOZ[nome] and cabeca_hash ~= 0 and not next(v.lista) then
                            for id, e in pairs(EVENTO_VOZ[nome]) do
                                local copia = ti:call("MemberwiseClone"):add_ref()
                                copia:set_field("_TriggerId", id)
                                copia:set_field("_EventId", e)
                                copia:set_field("_OffsetJointHash", cabeca_hash)
                                v.lista[id] = copia
                                n = n + 1
                            end
                        end
                        local id = ti and ti:get_field("_TriggerId")
                        local e = id and VOZ_DANO[id] and ti:get_field("_EventId") or 0
                        if e ~= 0 and e ~= 4294967295 and not v.lista[id] then v.lista[id] = ti:add_ref(); n = n + 1 end
                    end
                end)
            end
        end)
    end
    if n > 0 then
        local achei = {}
        for id in pairs(VOZ_DANO) do
            if not v.lista[id] then
                for _, outro in ipairs(VOZ_PARECIDA[id] or {}) do
                    if v.lista[outro] then achei[id] = v.lista[outro]; break end
                end
            end
        end
        for id, ti in pairs(achei) do v.lista[id] = ti end
        v.estado = "ok"
        L("voz de dano de " .. nome .. " carregada (" .. n .. " tipos)")
    elseif not v.ud or os.clock() - v.em > 8 then
        v.i, v.ud = v.i + 1, nil
        if not arqs[v.i] then
            v.estado = "falhou"
            L("voz de dano de " .. nome .. " nao existe neste jogo: fica a do Leon")
        end
    end
    return v
end

-- no seu corpo: cala as vozes do Leon e troca as de dano. Tudo volta ao normal ao voltar para o Leon ou no Reset scripts.
-- os gatilhos sao do arquivo do Leon, que o boneco do parceiro tambem usa: por isso cada um guarda uma copia limpa
local mutados, trocados, voz_chave, mudo_corpo = {}, {}, "", 0
local function soltar_vozes()
    for _, ti in ipairs(mutados) do pcall(function() ti:set_field("_Mute", false) end) end
    for _, x in pairs(trocados) do pcall(function() x.ti:set_field("_EventId", x.evento) end) end
    mutados, trocados = {}, {}
end
local function voz_limpa(ti)
    local x = ti and trocados[ti:get_address()]
    return x and x.limpo or ti
end
local function aplicar_voz(nome, corpo)
    local v = nome and voz_personagem and voz_de(nome) or nil
    local chave = nome and cabeca_hash ~= 0 and (nome .. tostring(calar_leon) .. (v and v.estado or "sem") .. tostring(corpo:get_address())) or ""
    if chave == voz_chave then return end
    soltar_vozes()
    voz_chave = chave
    if chave == "" then return end
    local nt = 0
    pcall(function()
        for id, ti in pairs(container_de(corpo, "eu").lista) do
            if ti:get_field("_OffsetJointHash") == cabeca_hash and ti:get_field("_Limit") == 1 then
                local dele = VOZ_DANO[id] and v and v.estado == "ok" and v.lista[id]
                if dele then
                    pcall(function()
                        local limpo = ti:call("MemberwiseClone"):add_ref()
                        trocados[ti:get_address()] = { ti = ti, evento = ti:get_field("_EventId"), limpo = limpo }
                        ti:set_field("_EventId", dele:get_field("_EventId"))
                        nt = nt + 1
                    end)
                elseif VOZ_DANO[id] and v and v.estado == "falhou" then
                    -- sem a voz do personagem: a de dano do Leon continua tocando
                elseif calar_leon and not ti:get_field("_Mute") then
                    ti:set_field("_Mute", true)
                    mutados[#mutados + 1] = ti
                end
            end
        end
    end)
    L("voz do Leon calada no seu personagem (" .. #mutados .. " falas), dano com a voz de " .. nome .. " (" .. nt .. " trocadas)")
end
local function mutado(ti)
    local a = ti:get_address()
    for _, x in ipairs(mutados) do if x:get_address() == a then return true end end
    return false
end
re.on_script_reset(soltar_vozes)

-- registro (coop/som_log.json): em cada voz de dano sua, se o motor de som trocou de audio (a respiracao tambem conta como voz)
local dano_id, dano_quadro, danos_vistos, midia_antes = nil, 0, 0, 0
local function registrar_dano(corpo)
    if not dano_agora and not dano_id then return end
    local midia = 0
    pcall(function() midia = container_de(corpo, "eu").cont:call("get_PlayingVoiceMediaId") or 0 end)
    if dano_agora and danos_vistos < 30 then dano_id, dano_quadro, danos_vistos, midia_antes = dano_agora, quadro, danos_vistos + 1, midia end
    dano_agora = nil
    if dano_id and (midia ~= midia_antes or quadro - dano_quadro >= 30) then
        L("dano " .. VOZ_DANO[dano_id] .. " com " .. (coop_troca_atual and coop_troca_atual() or "?") .. ": audio " .. tostring(midia)
            .. (midia ~= midia_antes and " (novo)" or " (o mesmo de antes)"))
        dano_id = nil
    end
end

local function salvar_vozes() pcall(json.dump_file, "coop/vozes.json", { calar = calar_leon, personagem = voz_personagem }) end
function coop_vozes_menu(U)
    local function T(pt, en) return coop_tr and coop_tr(pt, en) or pt end
    U.cartao("vozes", T("Voz", "Voice"), function()
        local m1, v1 = U.chave("calar", T("Calar a voz do Leon nos outros personagens", "Mute Leon's voice on other characters"), nil, calar_leon)
        if m1 then calar_leon = v1; salvar_vozes() end
        local m2, v2 = U.chave("vozp", T("Voz de dano do próprio personagem", "Character's own damage voice"), T("Só quando leva dano e quando morre.", "Only when hit and when dying."), voz_personagem)
        if m2 then voz_personagem = v2; salvar_vozes() end
        local nome = coop_troca_atual and coop_troca_atual() or "Leon"
        if nome ~= "Leon" and voz_personagem then
            local e = voz_de(nome).estado
            U.info((e == "ok" and T("Voz de %s pronta.", "%s's voice is ready.")
                or e == "carregando" and T("Carregando a voz de %s...", "Loading %s's voice...")
                or T("A voz de %s não carregou. Fica a do Leon.", "%s's voice didn't load. Using Leon's.")):format(nome), e == "ok" and U.VERDE or nil)
        end
    end)
end

local function tocar(p2, ev, quem)
    if coop_sons_parceiro == false then return end -- v81: opcao do F10 > Parceiro
    local k, id, junta = ev[2], ev[3], ev[4]
    local c, alvo = nil, p2
    local ti, avisar, base_nome, exato, ti_voz = nil, false, nil, nil, nil
    if k == "c" then
        -- v74: voz do Leon num parceiro com outro personagem: gemido do personagem dele, ou nada
        local v = ev[6] or 0
        if v > 0 then
            local J = coop_jogador and coop_jogador(quem)
            local nome = J and J.pers or "Leon"
            if coop_eco_ativo and coop_troca_atual then nome = coop_troca_atual() end
            if VOZ_DANO[id] and voz_personagem and nome ~= "Leon" then
                local vz = voz_de(nome)
                if vz.estado == "carregando" then return end
                ti_voz = vz.lista[id]
                local e = ti_voz and ti_voz:get_field("_EventId")
                if e and evento_ruim[e] then ti_voz = nil end
                -- daqui para baixo o evento e o do personagem; sem ele, fica a voz de dano do Leon (melhor que silencio)
                if ti_voz then ev = { ev[1], "voz de " .. nome, id, junta, e, v }; avisar, base_nome = not evento_bom[e], "voz do Leon" end
            elseif calar_leon then return end
        end
        c = container_de(p2, "p" .. quem)
        if not (c.cont and c.lista[id]) then
            -- o corpo do Player 2 nao tem esse som: usa o seu corpo, mas com o som no Player 2
            local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
            c = container_de(cm:call("getPlayerContextRef"):call("get_BodyGameObject"), "eu")
        end
        ti = c and c.cont and (ti_voz or voz_limpa(c.lista[id]))
    else
        -- no teste sozinho com F11 (arma de DLC) finge que voce nao tem a arma, para testar o som de reserva
        local go = not (coop_eco_ativo and coop_teste_dlc) and arma_por_nome(k) or nil
        if go then c = container_de(go, k) end
        ti = c and c.cont and c.lista[id]
        if not ti then
            local x = substituto(k, id)
            if x then
                c, base_nome = x.c, x.nome
                local te = ti_exato(k, id)
                if te and not evento_ruim[ev[5]] then
                    ti, avisar, exato = te, not evento_bom[ev[5]], x.ti
                else
                    ti, avisar = ti_com_evento(x.ti, ev[5])
                end
            end
        end
    end
    if ti and morto(c) then ti = nil end
    if not ti then
        perdidos = perdidos + 1
        L(string.format("sem som %s %s (container %s)", tostring(k), tostring(id), c and c.cont and "ok" or "nao achado"))
        return
    end
    local desmutar = k == "c" and #mutados > 0 and mutado(ti)
    if desmutar then pcall(function() ti:set_field("_Mute", false) end) end
    tocando = true
    metodo_vez = metodo_vez + 1
    -- (os jeitos 2 e 3 do teste anterior derrubaram o motor de som e sairam)
    -- no teste os jeitos 1 e 4 tocaram; fica o 1 (som no boneco do parceiro)
    local metodo = coop_som_metodo or 1
    local ok, err = pcall(function()
        local req = nil
        if metodo == 1 then
            -- 1: origem e alvo no boneco do parceiro
            req = c.cont:call(SIG_CRIAR, ti, p2, alvo, junta or 0, false, false, 0, 0, nil, nil, nil, nil)
            -- v75: o jogo recusou o som exato: volta para a reserva agora e nao tenta mais esse evento
            if not req and exato then
                exato_nil[ev[5]] = (exato_nil[ev[5]] or 0) + 1
                if exato_nil[ev[5]] >= 3 then evento_ruim[ev[5]] = true end
                ti, avisar = exato, false
                req = c.cont:call(SIG_CRIAR, ti, p2, alvo, junta or 0, false, false, 0, 0, nil, nil, nil, nil)
            end
        end
        if req then
            pcall(function() req:set_field("<Container>k__BackingField", c.cont) end)
            c.cont:call(SIG_TOCAR, req)
            -- conferencia so quando pedida (segurar os pedidos na memoria pode pesar)
            if coop_som_conferir and #verificar < 50 then verificar[#verificar + 1] = { req = req:add_ref(), m = metodo, f = quadro } end
            -- v74: som de reserva com o evento da arma do parceiro: confere (2 vezes no maximo) se o jogo tocou
            if avisar and #testando < 8 and (testes_evento[ev[5]] or 0) < 2 then
                testes_evento[ev[5]] = (testes_evento[ev[5]] or 0) + 1
                testando[#testando + 1] = { req = req:add_ref(), e = ev[5], f = quadro, k = k, base = base_nome }
            end
        end
    end)
    tocando = false
    if desmutar then pcall(function() ti:set_field("_Mute", true) end) end
    if not ok then conta(metodo, "erro") end
    if ok then
        tocados = tocados + 1
        if tocados <= 5 then L(string.format("tocou %s %s no %s", tostring(k), tostring(id), nome_go(p2))) end
    else perdidos = perdidos + 1; L("erro ao tocar " .. tostring(k) .. " " .. tostring(id) .. ": " .. tostring(err)) end
end

-- clarao do tiro do parceiro. v92: antes a SUA arma desenhava o clarao e o efeito era passado para a arma do boneco; quando
-- a passagem falhava, o clarao dele aparecia na sua arma. Agora o efeito ja nasce na arma do boneco, na ponta do cano dela
-- (junta vfx_muzzle1). A sua arma so empresta qual e o efeito. Se nao der para criar la, fica sem clarao: nunca na sua.
local claroes, boneco_sem_arma = 0, {}
local T_CLARAO = "chainsaw.EPVExpertMuzzleFlashCustom"
local SIG_EFEITO = "createEffectAutoDestroy(via.GameObject, via.effect.ProviderData, via.vec3, via.Quaternion, via.GameObject, System.String, via.effect.ExternParameter[])"
-- v112: em algumas armas o jogo recusa criar o clarao fora da mao dela, e cada tentativa custava um erro no meio do tiroteio (135 numa
-- partida). A arma recusada descansa 60 s e o clarao sai de outra
local recusou = {}
local function elemento_de(nome, go) -- o efeito de clarao desta arma sua, ou nil
    if recusou[nome] and os.clock() < recusou[nome] then return nil end
    if ultimo_elemento[nome] then return ultimo_elemento[nome] end
    local ok, el = pcall(function()
        local comp = go:call("getComponent(System.Type)", sdk.typeof(T_CLARAO))
        local l = comp and comp:get_field("_Elements")
        return l and l:call("get_Count") > 0 and l:call("get_Item", 0) or nil
    end)
    return ok and el or nil
end
-- v74: arma que voce nao tem: o clarao sai de uma arma de fogo sua (da mesma familia, se tiver)
local function elemento_para(k)
    local minha = not (coop_eco_ativo and coop_teste_dlc) and arma_por_nome(k) or nil
    local el = minha and elemento_de(k, minha)
    if el then return el, k end
    local fam, cat, nota, melhor = k:sub(1, 4), k:sub(1, 3), 0, nil
    arma_por_nome("")
    local de = nil
    for nome, go in pairs(armas_cache) do
        local n = nome:sub(1, 4) == fam and 3 or nome:sub(1, 3) == cat and 2 or 1
        if n > nota then
            local x = elemento_de(nome, go)
            if x then nota, melhor, de = n, x, nome end
        end
    end
    return melhor, de
end
-- v95: depois do primeiro tiro de cada arma sua, le onde o jogo pendurou o clarao dela (junta, posicao e giro), para o do
-- parceiro sair igual. So le. Ate la vale a ponta do cano (vfx_muzzle1)
local function aprender_lugar()
    for nome, ate in pairs(olhar_flash) do
        local achei = nil
        local ok, e = pcall(function()
            local go = armas_cache[nome]
            local f = go and go:call("get_Transform"):call("get_Child")
            while f do
                if nome_go(f:call("get_GameObject")):find("^effect_") then
                    local j, p, r = f:call("get_ParentJoint") or "", f:call("get_LocalPosition"), f:call("get_LocalRotation")
                    if not achei or (j:find("muzzle") and not achei.j:find("muzzle")) then achei = { j = j, x = p.x, y = p.y, z = p.z, rx = r.x, ry = r.y, rz = r.z, rw = r.w } end
                end
                f = f:call("get_Next")
            end
        end)
        if ok and achei then
            -- so vale se esta numa junta do cano; pendurado noutro lugar fica so no registro
            achei.vale = achei.j:find("muzzle") ~= nil
            lugar_flash[nome], olhar_flash[nome] = achei, nil
            L(string.format("clarao da sua %s: junta '%s' lugar %.3f %.3f %.3f giro %.2f %.2f %.2f %.2f", nome, achei.j, achei.x, achei.y, achei.z, achei.rx, achei.ry, achei.rz, achei.rw))
        elseif not ok or quadro > ate then olhar_flash[nome] = nil; if not ok then L("lugar do clarao: " .. tostring(e):sub(1, 120)) end end
    end
end
local efeitos, sem_extras = nil, nil
local clarao
function clarao(k, quem, de_novo)
    local el, de = elemento_para(k)
    if not el then perdidos = perdidos + 1; return end
    local b = coop_bonecos and coop_bonecos[quem]
    local alvo = b and b.peca(k) or nil
    if not alvo then
        if not boneco_sem_arma[k] then boneco_sem_arma[k] = true; L("boneco sem a arma " .. k .. " na mao, sem clarao") end
        return
    end
    local ok, err = pcall(function()
        efeitos = efeitos or sdk.get_managed_singleton("via.effect.script.EffectManager")
        -- v95: a lista de extras vai vazia, como o proprio jogo faz
        sem_extras = sem_extras or sdk.create_managed_array("via.effect.ExternParameter", 0):add_ref()
        local ta, junta, p, q = alvo:call("get_Transform"), "", Vector3f.new(0, 0, 0), Quaternion.new(1, 0, 0, 0)
        local g = lugar_flash[k]
        if g and g.vale and ta:call("getJointByName", g.j) then junta, p, q = g.j, Vector3f.new(g.x, g.y, g.z), Quaternion.new(g.rw, g.rx, g.ry, g.rz)
        elseif ta:call("getJointByName", "vfx_muzzle1") then junta = "vfx_muzzle1" end
        local c = efeitos:call(SIG_EFEITO, alvo, el, p, q, alvo, junta, sem_extras)
        if not c then error("o jogo nao criou o efeito") end
        claroes = claroes + 1
        if claroes <= 3 then L("clarao na arma do boneco (" .. k .. (junta == "" and ", sem junta" or ", " .. junta) .. ")") end
    end)
    if not ok then
        if de then recusou[de], ultimo_elemento[de] = os.clock() + 60, nil end
        L("o jogo recusou o clarao da " .. tostring(de) .. " para a " .. tostring(k) .. ": " .. tostring(err):sub(1, 100))
        if not de_novo then return clarao(k, quem, true) end -- tenta uma vez com outra arma
        perdidos = perdidos + 1
    end
end
local devo_armas = false
local function evento(p2, ev, quem)
    if ev[3] == 0 then clarao(ev[2], quem) else tocar(p2, ev, quem) end
end

re.on_frame(function()
    local ok, e = pcall(function()
        local cm = sdk.get_managed_singleton("chainsaw.CharacterManager")
        local ctx = cm and cm:call("getPlayerContextRef")
        local corpo = ctx and ctx:call("get_BodyGameObject")
        if not corpo then meu_corpo = nil; return end
        quadro = quadro + 1
        conferir()
        if #testando > 0 then conferir_eventos() end
        if next(olhar_flash) then aprender_lugar() end
        -- v74: vozes. A cada meio segundo ve se voce esta com outro personagem (so com o corpo do Leon)
        if quadro % 30 == 2 or corpo:get_address() ~= mudo_corpo then
            pcall(function()
                if cabeca_hash == 0 then
                    local j = corpo:call("get_Transform"):call("getJointByName", "Head")
                    if j then cabeca_hash = j:call("get_NameHash") or 0 end
                end
                local kind = nil
                pcall(function() kind = ctx:call("get_KindID") end)
                local nome = coop_troca_atual and coop_troca_atual() or "Leon"
                eu_trocado = (kind == nil or kind == 100000) and nome ~= "Leon"
                aplicar_voz(eu_trocado and nome or nil, corpo)
                mudo_corpo = corpo:get_address()
                -- a voz do personagem de cada um ja fica pronta
                for _, J in ipairs(coop_outros and voz_personagem and coop_outros(3) or {}) do if J.pers and J.pers ~= "Leon" then voz_de(J.pers) end end
            end)
        end
        registrar_dano(corpo)
        -- lista dos seus containers de som e dos claroes das suas armas (o gancho so compara enderecos)
        if quadro % 120 == 1 then devo_armas = true end
        if corpo:get_address() ~= corpo_end or (devo_armas and (not coop_vez or coop_vez())) then
            devo_armas = false
            pcall(function()
                local novo, flash = {}, {}
                corpo_end = corpo:get_address()
                local cb = container_de(corpo, "eu")
                if cb.cont then novo[cb.cont:get_address()] = "c" end
                armas_lidas_em = -1000
                arma_por_nome("")
                for nome, go in pairs(armas_cache) do
                    local c = container_de(go, nome)
                    if c.cont then
                        novo[c.cont:get_address()] = nome
                        if not ud_minhas[nome] then
                            pcall(function()
                                local u = c.cont:get_field("_UserDataList"):get_field("_items"):get_elements()[1]
                                local p = u and u:call("get_Path")
                                if type(p) == "string" and p:find("%.user$") and #p < 120 then ud_minhas[nome] = p end
                            end)
                        end
                    end
                    local fx = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.EPVExpertMuzzleFlashCustom"))
                    if fx then flash[fx:get_address()] = nome end
                end
                meus_conts, meus_flash = novo, flash
            end)
        end
        if corpo:get_address() ~= meu_corpo then meu_corpo = corpo:get_address(); dono_cache = {}; pedidos = {} end
        -- limpa pedidos que nunca tocaram
        local n = 0; for _ in pairs(pedidos) do n = n + 1 end
        if n > 500 then pedidos = {} end

        -- v71: a tecla F4 (teste de eco dos seus sons no boneco do parceiro) foi tirada: quem apertava sem
        -- querer ouvia os proprios sons repetidos. O teste so liga com o boneco de mentira do F9 (coop_teste).
        local eco = coop_eco or coop_parceiro_teste ~= nil
        if eco and not eco_antes then eco_n = seq; L("teste ligado (F9/F4), boneco: " .. (boneco_de(coop_slot_teste()) and "ok" or "nenhum")) end
        eco_antes = eco
        coop_eco_ativo = eco
        if eco then
            for k, p in pairs(ud_minhas) do ud_dele[k] = p end -- teste sozinho: o "parceiro" usa os seus arquivos de som
            local p2 = boneco_de(coop_slot_teste())
            if p2 then
                for _, ev in ipairs(saida) do
                    if ev.n > eco_n and os.clock() - ev.t >= 0.5 then eco_n = ev.n; evento(p2, { ev.n, ev.k, ev.s, ev.j, ev.e or 0, ev.v or 0 }, coop_slot_teste()) end
                end
            end
            txt = string.format("som TESTE (eco no boneco%s): %d tocados, %d claroes, %d sem som", p2 and "" or " - aperte F9", tocados, claroes, perdidos)
            return
        end
        if not coop_novos then return end
        coop_novos(vistos, function(quem, r, J)
            -- v75: arquivos de som das armas dele (so caminhos de som do proprio jogo)
            if type(r.sa) == "table" then
                for k, p in pairs(r.sa) do
                    if type(k) == "string" and k:find("^wp%d+$") and type(p) == "string" and #p < 120
                        and p:find("^_%w+/Sound/Resource/Container/") and p:find("%.user$") then ud_dele[k] = p end
                end
            end
            local lista = r.sn
            if type(lista) ~= "table" or #lista == 0 then return end
            local maior = type(lista[#lista]) == "table" and tonumber(lista[#lista][1]) or 0
            local de = ultimo_n[quem]
            ultimo_n[quem] = maior
            -- primeiro pacote, ou ele reiniciou o jogo: so marca onde esta, sem tocar o que ja passou
            if not de or maior < de or not ligado or (J.dist and J.dist > 100) then return end
            local p2 = boneco_de(quem)
            if not p2 then return end
            local tocou = 0
            for _, ev in ipairs(lista) do
                if type(ev) == "table" and type(ev[1]) == "number" and ev[1] > de and tocou < 12 then evento(p2, ev, quem); tocou = tocou + 1 end
            end
        end)
        txt = string.format("som dos outros: %d tocados, %d sem som aqui", tocados, perdidos)
    end)
    if not ok then txt = "som erro: " .. tostring(e) end
end)

re.on_frame(function()
    if not coop_hud_limpo then draw.text(txt, 20, 186, 0xFFB0E0FF) end
end)

-- v53: posicao.lua coloca no pacote tudo que estiver em coop_extras
coop_extras = coop_extras or {}
coop_extras.sn = coop_lista_sons
coop_extras.sa = coop_lista_sons_armas

-- v80: save carregado (o posicao.lua chama uns 2 s depois): esquece o que era da partida anterior,
-- como o Reset scripts fazia. Opcoes e escolhas do menu ficam.
coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    pedidos, meu_corpo, dono_cache, meus_conts, meus_flash, corpo_end = {}, nil, {}, {}, {}, 0
    cache_cont, armas_comp = {}, {}
    armas_cache, armas_lidas_em, por_gatilho, por_gatilho_em = {}, -1000, {}, -1000
    -- as vozes carregadas ficam; so tenta de novo a que falhou. As caladas/trocadas do Leon ficam, para poder soltar depois
    for n, v in pairs(voz_cache) do if v.estado == "falhou" then voz_cache[n] = nil end end
    ultimo_elemento, olhar_flash, recusou, efeitos = {}, {}, {}, nil -- v95: o clarao guardado era da arma da partida anterior
    voz_chave = "refazer" -- o corpo pode ter gatilhos novos: aplica de novo
    boneco_sem_arma = {}
end
coop_ao_trocar_jogador = coop_ao_trocar_jogador or {}
coop_ao_trocar_jogador[#coop_ao_trocar_jogador + 1] = function(k) ultimo_n[k], cache_cont["p" .. k] = nil, nil end
