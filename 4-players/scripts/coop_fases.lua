-- RE4 Coop 4P v6: a segunda fase dos inimigos igual em todos os jogos (o mesmo desenho da v109, para ate 4 jogadores).
-- Antes, a transformacao era sorteada em cada PC: a parasita saia da cabeca (ou o morto levantava) para um, e para os outros o mesmo
-- inimigo continuava normal ou so morria. E a vida zerada no meio da troca ia no pacote como morte, que matava o dos outros.
-- Agora quem deu o golpe decide. O pacote de cada inimigo leva a fase dele (campo f, uma soma de bits) e tr = 1 enquanto ele esta no
-- meio da troca. Quem recebe faz o inimigo daqui se transformar pelo caminho do proprio jogo: um golpe de verdade, com o sorteio do
-- jogo ja decidido. Se morreu la sem se transformar, aqui o sorteio e desligado antes de ele morrer.
-- Este arquivo so le e escreve a fase. Quem usa e o coop_inimigos.lua. O que nao for achado no jogo fica como na 4P v5.
-- Onde diz "parceiro" leia "quem ja passou de fase": pode ser qualquer um dos outros tres.
--   gente (aldeao, zelote, soldado): 1 = a parasita saiu da cabeca, 2 = morreu e levantou de novo
--   regenerador: 1 = virou iron maiden        cachorro: 1 = abriu os tentaculos        armadura: 1 = a parasita saiu do elmo
local F = {}
coop_fases = F
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 200 then table.remove(linhas, 41) end
    if coop_log_gravar then coop_log_gravar("coop/fases_log.json", linhas) end
end

-- ===== campos: procurados uma vez por tipo, pelo tipo do campo (os nomes podem variar) ou pelo nome sem enfeite =====
local listas = {}
local function campos(o)
    local td = o:get_type_definition()
    local tn = td:get_full_name()
    if listas[tn] then return listas[tn] end
    local l = {}
    while td and not td:get_full_name():find("^via%.") and td:get_full_name() ~= "System.Object" do
        for _, f in ipairs(td:get_fields()) do
            if not f:is_static() then
                local n = f:get_name()
                l[#l + 1] = { n = n, s = (n:match("^<(.-)>") or n):gsub("_", ""):lower(), t = f:get_type():get_full_name(), o = f:get_offset_from_base() }
            end
        end
        td = td:get_parent_type()
    end
    listas[tn] = l
    return l
end
local achados = {} -- chave -> tipo do objeto -> campo
local function achar(o, chave, serve)
    if not o then return nil end
    local t, tn = achados[chave], o:get_type_definition():get_full_name()
    if not t then t = {}; achados[chave] = t end
    if t[tn] == nil then
        t[tn] = false
        for _, f in ipairs(campos(o)) do if serve(f) then t[tn] = f; break end end
    end
    return t[tn] or nil
end
local function por_nome(o, nome, tipo) return achar(o, nome .. ":" .. tipo, function(f) return f.s == nome and f.t == tipo end) end
local function cabeca(c) return c:call("get_HeadUpdater") end
local function corpo(c) return c:get_field("_BodyUpdater") end
-- numero guardado num campo do tipo "tipo" (ou com este nome, se for um numero comum), no contexto, na cabeca ou no corpo
local PEGAR = { function(c) return c end, cabeca, corpo }
local PARTE = { "contexto", "cabeca", "corpo" }
local em_qual, sem = {}, {} -- tipo do contexto -> tipo do numero -> em qual dos tres ele fica / ja avisei que nao achei
local function lugar(c, tipo, nome)
    local tn = c:get_type_definition():get_name()
    local q = em_qual[tn]
    if not q then q = {}; em_qual[tn] = q end
    local function ver(i)
        local o = PEGAR[i](c)
        local f = achar(o, tipo, function(f) return f.t == tipo end) or (nome and por_nome(o, nome, "System.UInt32"))
        return f and o, f, o ~= nil
    end
    if q[tipo] then return ver(q[tipo]) end
    if q[tipo] == false then return nil end
    local todos = true
    for i = 1, 3 do
        local o, f, tem = ver(i)
        if f then q[tipo] = i; L(tn .. " " .. tipo .. ": " .. PARTE[i] .. "." .. f.n); return o, f end
        todos = todos and tem
    end
    if todos then q[tipo] = false; L(tn .. " " .. tipo .. ": nao achei") end -- com o corpo ainda carregando, olha de novo depois
end
local function ler(c, tipo, nome)
    local o, f = lugar(c, tipo, nome)
    return o and o:read_dword(f.o) & 0xFFFFFFFF or nil
end
local function por_bits(c, tipo, nome, liga, desliga)
    local o, f = lugar(c, tipo, nome)
    if not o then return false end
    local v = (o:read_dword(f.o) & 0xFFFFFFFF | liga) & ~desliga
    o:write_dword(f.o, v)
    return true
end
local function por_bool(o, nome, v)
    local f = o and por_nome(o, nome, "System.Boolean")
    if f then o:write_byte(f.o, v and 1 or 0) end
    return f ~= nil
end
local function por_fracao(o, nome, v)
    local f = o and por_nome(o, nome, "System.Single")
    if f then o:write_float(f.o, v) end
    return f ~= nil
end
local function ficha(c) -- o componente de nascer deste inimigo (vazio quando a area dele foi embora)
    local p = c:call("get_CharacterSpawnParam")
    if p and p:read_qword(0x10) ~= 0 then return p end
end

-- ===== cada familia =====
local C0, D4, D2, D6 = "chainsaw.character.ch1c0z0.", "chainsaw.character.ch1d4z0.", "chainsaw.character.ch1d2z0.", "chainsaw.character.ch1d6z0."
local PARASITA = "chainsaw.Ch1c0HeadUpdaterCommon.ParasiteState" -- 0 nenhuma, 1 esperando a morte dele, 2 saindo, 3 fora, 4 morta, 5 a 7 nao saiu
local VOLTA = C0 .. "RevivalState"                               -- 0 nada, 1 vai levantar, 2 fingindo de morto, 3 levantando, 4 levantou
local TRANSFORMADO, NUNCA, ACABOU, TROCANDO = 32, 64, 524288, 8388608 -- StatusFlags do regenerador
-- para a parasita sair: o sorteio do jogo ja ganho (sair) ou ja perdido (nao sair)
local function sorteio_parasita(c, sair)
    local h = cabeca(c)
    return por_bool(h, "forceparasiteappearance", sair) and por_fracao(h, "parasiteappearanceprobability", sair and 100.0 or 0.0)
end
-- o mesmo para levantar depois de morto. Escreve na ficha e, se o jogo ja copiou, na cabeca e no corpo
local function sorteio_volta(c, levanta)
    local fez = false
    local p = ficha(c)
    for _, o in ipairs({ p or false, cabeca(c) or false, corpo(c) or false }) do
        if o then
            fez = por_bool(o, "isforcerevival", levanta) or fez
            por_bool(o, "isforbidtryrevival", not levanta)
        end
    end
    local f = p and achar(p, "volta", function(f) return f.s == "overriderevivalprobability" and f.t:find("Nullable", 1, true) ~= nil end)
    if f then p:write_byte(f.o, 1); p:write_float(f.o + 4, levanta and 100.0 or 0.0); fez = true end
    return fez
end
local function vira_iron(c) -- este regenerador ainda pode se transformar?
    local fl = ler(c, D4 .. "StatusFlags")
    if not fl or fl & (NUNCA | TRANSFORMADO | ACABOU) ~= 0 then return false end
    local p = ficha(c)
    local f = p and achar(p, "transforma", function(f) return f.s == "transformtype" end)
    return f ~= nil and p:read_dword(f.o) ~= 2 -- 2 = nunca
end
local FAMILIA = {
    gente = {
        -- fase, e se esta no meio da troca
        ler = function(c, s, v)
            local st, vo = ler(c, PARASITA), ler(c, VOLTA)
            local f = 0
            if st == 2 or st == 3 then f = 1 end
            if vo and (vo >= 2 and vo <= 4 or vo == 1 and v <= 0) then f = f | 2 end
            return f, st == 2 or (vo ~= nil and vo >= 1 and vo <= 3 and (v <= 0 or vo > 1))
        end,
        -- a proxima morte dele aqui ainda pode virar outra coisa (e quem deu o golpe e que sabe)
        pode = function(c) return ler(c, PARASITA) == 1 end,
        forcar = function(c, s, hp, v, falta, golpe)
            if falta & 1 ~= 0 then
                if ler(c, PARASITA) ~= 1 then return false, "sem parasita esperando aqui" end
                if not sorteio_parasita(c, true) then return false, "campos da parasita" end
                F.forcando = true
                return golpe(v + 100, false) -- sem "matar": o jogo segura a vida dele, zera o golpe e solta a parasita
            end
            if ler(c, PARASITA) == 1 then sorteio_parasita(c, false); hp:call("set_NoDeath", false) end
            if not sorteio_volta(c, true) then return false, "campos de levantar" end
            return golpe(v + 100, true)
        end,
        morrer = function(c, hp)
            if ler(c, PARASITA) == 1 then sorteio_parasita(c, false); hp:call("set_NoDeath", false) end
            sorteio_volta(c, false)
        end,
    },
    regenerador = {
        ler = function(c, s, v)
            local fl = ler(c, D4 .. "StatusFlags")
            if not fl then return 0, false end
            if fl & TRANSFORMADO ~= 0 and v > 0 then s.fz.viveu = true end
            if fl & (TRANSFORMADO | TROCANDO) ~= 0 then return 1, fl & TROCANDO ~= 0 or (v <= 0 and not s.fz.viveu) end
            if v <= 0 and vira_iron(c) then return 1, true end
            return 0, false
        end,
        pode = vira_iron,
        forcar = function(c, s, hp, v, falta, golpe)
            if not por_bits(c, D4 .. "StatusFlags", nil, 0, NUNCA) then return false, "estado do regenerador" end
            return golpe(v + 100, true)
        end,
        morrer = function(c) if vira_iron(c) then por_bits(c, D4 .. "StatusFlags", nil, NUNCA, 0) end end,
    },
    -- v111: o campo da fase nao aparecia pelo tipo (o registro dizia "nao achei"). O proprio jogo responde e abre: get_IsTentacleActivated
    -- diz se abriu, e o pedido na cabeca abre no fim do que ele estiver fazendo, com a animacao.
    cachorro = {
        ler = function(c) return c:call("get_IsTentacleActivated") == true and 1 or 0, false end,
        espera = 4, mesma_vida = true,
        forcar = function(c, s)
            if c:call("canActivateTentacle") == false then return false, "este cachorro nao abre" end
            if (s.f_n or 0) >= 3 then c:call("activateTentacle(System.Boolean)", false); return true end -- a cabeca nao atendeu: abre direto
            local h = cabeca(c)
            if not h then return false, "sem cabeca" end
            h:call("set_HasRequestToActivateTentacle(System.Boolean)", true)
            return true
        end,
    },
    armadura = {
        ler = function(c)
            local sv, us = ler(c, D6 .. "SaveFlag", "saveflag"), ler(c, D6 .. "UnsaveFlag", "unsaveflag")
            return ((sv and sv & 1 ~= 0) or (us and us & 512 ~= 0)) and 1 or 0, false
        end,
        espera = 4,
        forcar = function(c, s, hp, v, falta, golpe) -- a parasita sai quando a vida dela passa de um ponto E ela leva um golpe
            local baixa = math.max(2, math.floor((hp:call("get_DefaultHitPoint") or v) * 0.05))
            s.fz.volta_vida, s.fz.baixa = v, baixa
            if v > baixa then hp:call("set_CurrentHitPoint", baixa) end
            return golpe(1, false)
        end,
    },
}
local function familia(c)
    local n = c:get_type_definition():get_name()
    return n:find("^Ch1c0z") and "gente" or n:find("^Ch1d4z0") and "regenerador" or n:find("^Ch1d2z0") and "cachorro" or n:find("^Ch1d6z0") and "armadura" or false
end

-- ===== o que o coop_inimigos usa. s = estado do inimigo la; s.f = fase daqui; s.trocando = hora em que a troca comecou =====
local errou = {}
local function seguro(onde, f, ...)
    local r = table.pack(pcall(f, ...))
    if r[1] then return table.unpack(r, 2, r.n) end
    if (errou[onde] or 0) < 3 then errou[onde] = (errou[onde] or 0) + 1; L("erro em " .. onde .. ": " .. tostring(r[2]):sub(1, 200)) end
end
function F.tem(s, c) -- este inimigo tem segunda fase?
    if s.fz == nil then local n = seguro("familia", familia, c); s.fz = n and { n = n, fam = FAMILIA[n] } or false end
    return s.fz ~= false
end
function F.olhar(s, c, v, agora)
    if not F.tem(s, c) then return end
    local f, meio = seguro("ler", s.fz.fam.ler, c, s, v)
    if not f then return end
    local novo = (s.f or 0) | f
    if novo ~= (s.f or 0) then s.f = novo; s.f_em = agora end
    if meio and not s.fz.passou then
        s.trocando = s.trocando or agora
        if agora - s.trocando > 25 then s.trocando, s.fz.passou = nil, true end -- nao terminou nunca: vale o que a vida diz
    elseif s.trocando then
        s.trocando, s.trocou_em = nil, agora
    end
end
function F.mesma_vida(s) return s.fz and s.fz.fam.mesma_vida == true end -- a troca de fase nao da outra barra de vida
function F.pode(s, c) return F.tem(s, c) and s.fz.fam.pode ~= nil and seguro("pode", s.fz.fam.pode, c) == true end
-- v117: "fingindo de morto" (RevivalState 2): caido, se mexendo, ainda com vida, e o jogo zera todo dano que ele leva. So sai dai
-- levantando, e nao levanta se a vida estiver em zero ou se faltar um pedaco dele
function F.fingindo(s, c, v)
    if not F.tem(s, c) or s.fz.n ~= "gente" then return false end
    local e = seguro("fingindo", ler, c, VOLTA)
    return e == 2 or v ~= nil and v <= 0 and (e == 1 or e == 3) -- com a vida em zero ele nunca chega a levantar
end
function F.desistir(s, c) -- desiste de levantar, como o jogo faz (estado 4): dai em diante ele pode morrer
    seguro("desistir", function()
        sorteio_volta(c, false)
        cabeca(c):call("set_CurrentRevivalState", 4)
    end)
    s.trocando, s.trocou_em, s.f_quer = nil, os.clock(), nil
end
function F.morrer(s, c, hp) -- o parceiro matou de vez: aqui ele nao pode se transformar nem levantar
    if F.tem(s, c) and s.fz.fam.morrer then seguro("morrer", s.fz.fam.morrer, c, hp) end
end
-- a vida baixada so para o golpe (armadura) volta, a nao ser que o jogo ja tenha dado outra
local function devolver(s, hp)
    local w = s.fz.volta_vida
    s.fz.volta_vida = nil
    if w and (hp:call("get_CurrentHitPoint") or 0) <= s.fz.baixa then hp:call("set_CurrentHitPoint", w) end
end
-- o parceiro ja passou de fase: faz o daqui passar. golpe(dano, matar) e o golpe de verdade do coop_inimigos: true se deu, "espera" se
-- ainda nao ha nenhum tiro para copiar (voce nao atirou nesta area)
function F.forcar(id, s, c, hp, v, agora, golpe)
    local falta = s.f_quer and s.f_quer & ~(s.f or 0) or 0
    if falta == 0 then
        if s.f_quer then L(id .. " (" .. s.fz.n .. ") na fase " .. tostring(s.f) .. ", igual ao parceiro") end
        devolver(s, hp)
        s.f_quer, s.f_t, s.f_n, s.igualar = nil, nil, nil, true
        return false
    end
    if s.f_t and agora - s.f_t < (s.fz.fam.espera or 2) then return false end
    if (s.f_n or 0) >= (s.fz.fam.espera == 10 and 1 or 3) then
        L(id .. " (" .. s.fz.n .. ") nao passou para a fase " .. tostring(s.f_quer))
        s.f_nao, s.f_quer = s.f_quer | (s.f_nao or 0), nil
        devolver(s, hp)
        return false
    end
    s.f_t, s.f_n = agora, (s.f_n or 0) + 1
    local ok, motivo = seguro("forcar", s.fz.fam.forcar, c, s, hp, v, falta, golpe)
    F.forcando = false
    if ok == "espera" then
        s.f_n = s.f_n - 1
        devolver(s, hp)
        return false
    end
    L(id .. " (" .. s.fz.n .. ") o do parceiro passou para a fase " .. tostring(s.f_quer) .. ", passando o daqui: " .. (ok and "ok" or "nao deu, " .. tostring(motivo)))
    if not ok then devolver(s, hp); s.f_nao, s.f_quer = s.f_quer | (s.f_nao or 0), nil end
    return ok == true
end
-- alguns golpes (fogo, explosao) nao soltam a parasita. O golpe que o mod da copia o ultimo tiro que houve, seja qual for: so na hora
-- dele, e so ai, o jogo aceita qualquer um
pcall(function()
    for _, m in ipairs(sdk.find_type_definition("chainsaw.Ch1c0HeadUpdaterCommon"):get_methods()) do
        if m:get_name() == "checkParasiteAppearanceAttack" and m:get_return_type():get_full_name() == "System.Boolean" then
            sdk.hook(m, function() end, function(r) if F.forcando then return sdk.to_ptr(1) end; return r end)
        end
    end
end)
