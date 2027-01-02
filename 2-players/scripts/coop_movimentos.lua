-- RE4 Coop v113: cada personagem com o jeito dele de andar, correr, lutar, chutar e finalizar.
--
-- COMO: o jogo guarda os movimentos em listas numeradas (correr = 500 a 545, chute = 900 a 907...), e as listas de cada personagem dos
--   Mercenarios usam os MESMOS numeros das do Leon. E assim que o proprio jogo faz o HUNK e o Wesker: o corpo usa as listas do Leon e as
--   deles entram por cima (chainsaw.PlayerCostumeDynamicMotionBankDriver). Aqui e igual: com o personagem na tela, as listas dele entram
--   por cima no corpo do Leon. Quem escolhe a hora de correr ou chutar continua sendo o jogo, entao o golpe, o som e o tempo sao os do
--   movimento de cada um, e o parceiro ve igual porque a pose ja vai no pacote.
-- SEGURO: a lista vai para o corpo e o jogo a pula enquanto nao termina de ler; movimento que ela nao tem continua sendo o do Leon. Ela so
--   conta como do personagem depois que a duracao de um movimento dela aparece no corpo. Se um movimento do Leon sumir, ela sai.
-- REGISTRO (coop/movimentos_log.json): cada lista lida ou nao, e de quem foi cada golpe tocado.
-- NAO ENTRA: segurar e atirar (as maos ja se ajustam na arma do jeito do Leon) e o que e feito a dois com o inimigo, como a facada
--   final e o golpe por tras: ali o jogo toca um par (um movimento em cada corpo) e trocar so um lado prende os dois. O "pescoco" do HUNK e um
--   par tambem, e tem script proprio, que cuida dos dois corpos (coop_pescoco.lua).
-- Os arquivos sao os do jogo instalado; o mod so diz quais usar. Hunnigan nao tem movimentos no jogo: usa os da Ada. Salazar: os do Leon.
local CONJ = {
    ada = {
        { "_Mercenaries/Animation/ch/cha8/motlist/cha8_general.motlist", 1000, 0x0, 0x0, prova = { { 100, 90 }, { 342, 97 }, { 374, 122 } }, um = 90, falta = nil,
            dele = "90-91 100 120-121 160 165 167 169-175 180-185 240 245 250 255 310 320-323 330-333 340-342 350-354 357 360 362 367-368 370-376 380-381 400 403 406 410 413 416 420 423 426 430 433 436 440 443 446 450 453 456 460 463 466 470 473 476 490 492 495 497 500 503 506 510 513 516 520-521 526-527 530 532 534 536 540 543 545 570 600 603 606 610 613 616 620 623 626 630 633 640 643 646 650 653 656 660 663 666 670 673 700 703 706 710 713 716-718 720 726-727 730 732 734-736 740 749 800 810 812 900-908 910 913 915 917 920 923 925 927 930 933 935 937 940 943 945 947 950-952 970-973 1120-1121 1160 1165 1167 1169-1175 1180-1185 1400 1403 1406 1410 1413 1416 1420 1423 1426 1430 1433 1436 1440 1443 1446 1450 1453 1456 1460 1463 1466 1470 1473 1476 1490 1492 1495 1497 1500 1503 1506 1510 1513 1516 1600 1603 1606 1610 1613 1616 1620 1623 1626 1630 1633 1640 1643 1646 1650 1653 1656 1660 1663 1666 1670 1673 2500 2503 2506 2510 2513 2516 2520-2527 2530 2532 2534 2536 2539-2541 2543-2546 3500 3503 3506 3510 3513 3516 3520-3527 3530 3532 3534 3536 3540-3541 3543-3546 6500 6503 6506 6510 6513 6516 6520-6527 6530 6532 6534 6536 6540-6541 6543-6546 6550-6551 9000-9001 9010-9011 9050-9052 9060" },
        { "_Mercenaries/Animation/ch/cha8/motlist/cha8_general2.motlist", 1001, 0x0, 0x0, prova = { { 32, 215 }, { 33, 215 }, { 380, 510 } }, um = 0, falta = 70,
            dele = "0-3 5-8 10-13 15-18 20-23 25-28 30-33 35-36 40-43 45-48 50-53 55-56 60-61 65-68 110-111 115-116 140 142 144 146 150 152 156-167 170-177 180 182-185 190 200-207 221 225 231 235 242-243 248-261 300-301 305-306 310-315 320-325 330-335 340-341 346-357 360-363 370-375 380-415 420-429 440-445 450-455 460-465 470-475 480-485 500-501 530-531 599 601 603 605 607 609-610 612-613 650 700-701 800 804 807 810 815 817 820 822 825 827 830 832 840 842 844 846 848 850 910-913 1388-1393 3000" },
        { "_Mercenaries/Animation/ch/cha8/motlist/cha8_damage.motlist", 5000, 0x0, 0x0, prova = {  }, um = 0, falta = 520,
            dele = "0-7 11 13 20 30 100-106 110-116 120-126 130 132 134 136 138 140-143 145-148 150 152 156 158 160 170 180 182 200 205 210 215 250 255 260 265 300 350 400-403 500-506 510-516 600-603 900 902 904 906 908 910-912 914 916-917 930 932 934 936 938 940 960 2000 2005" },
        { "_Mercenaries/Animation/ch/cha8/motlist/cha8_other.motlist", 105, 0x0, 0x0, prova = { { 120, 100 }, { 121, 100 } }, um = 100, falta = nil,
            dele = "100-111 120-123 130-133 140-141 150 220-228 230-236 240-241 248 250-252 310-311 315-316 320-328 330-336 340 343-344 346 350" },
        { "_Mercenaries/Animation/ch/cha8/motlist/cha8_Add.motlist", 104, 0x0, 0x0, prova = {  }, um = 0, falta = nil,
            dele = "0-3 10 12 20 30-32 40-41 50-52 70 80 200-201 203-204 207-208 300" },
        { "_Mercenaries/Animation/ch/cha8/motlist/cha8_Ability.motlist", 106, 0x0, 0x0, prova = {  }, um = 0, falta = nil,
            dele = "0-1 20 40 43 53 57" },
        { "_Mercenaries/Animation/ch/cha8/motlist/cha8_light.motlist", 1000, 0x200, 0x200, prova = { { 0, 2433 }, { 1, 2433 }, { 2, 2433 } }, um = 0, falta = nil,
            dele = "0-49 90 100 160 165 167 400 403 406 410 413 416 420 423 426 430 433 436 440 443 446 450 453 456 460 463 466 470 473 476 550-552 554-556" },
        { "_Mercenaries/Animation/ch/cha8/motlist/cha8_danger.motlist", 1000, 0x20000000, 0x30000000, prova = {  }, um = 160, falta = nil,
            dele = "160 165 167 169-175 240 245 250 255 330-333 380-381 400 403 406 410 413 416 420 423 426 430 433 436 440 443 446 450 453 456 460 463 466 470 473 476 490 492 495 497 500 503 506 510 513 516 520 526-527 530 532 534 536 540 700 703 710 713 720 726-727 740 1160 1165 1167 1169-1175 1400 1403 1406 1410 1413 1416 1420 1423 1426 1430 1433 1436 1440 1443 1446 1450 1453 1456 1460 1463 1466 1470 1473 1476 1490 1492 1495 1497 1500 1503 1506 1510 1513 1516" },
        { "_Mercenaries/Animation/ch/cha8/motlist/cha8_defence.motlist", 1000, 0x100000, 0x100000, prova = {  }, um = 120, falta = 790,
            dele = "120-121 160 165 167 169 374 400 403 406 410 413 416 420 423 426 430 433 436 440 443 446 450 453 456 460 463 466 470 473 476 500 503 506 510 513 516 520 526-527 530 532 534 536 540 1120-1121 1169 1500 1503 1506 1510 1513 1516" },
        { "_Mercenaries/Animation/ch/cha8/motlist/cha8_wp5000LM.motlist", 1000, 0x20B, 0x3FF, prova = {  }, um = 0, falta = nil,
            dele = "0-49 90" },
    },
    krauser = {
        { "_Mercenaries/Animation/ch/chi2/motlist/chi2_general.motlist", 1000, 0x0, 0x0, prova = { { 322, 112 }, { 340, 88 }, { 342, 76 } }, um = 90, falta = nil,
            dele = "90-91 160 165 167 169-171 174-175 240 245 250 255 310 320-322 340-342 350-352 357 360 362 367-368 370 372-376 380-381 400 403 406 410 413 416 420 423 426 430 433 436 440 443 446 450 453 456 460 463 466 470 473 476 490 492 495 497 500 503 506 510 513 516 520 526-527 530 532 534 536 540 543 545 800 900-904 1160 1165 1167 1169-1175 1400 1403 1406 1410 1413 1416 1420 1423 1426 1430 1433 1436 1440 1443 1446 1450 1453 1456 1460 1463 1466 1470 1473 1476 1490 1492 1495 1497 1500 1503 1506 1510 1513 1516 1700-1701" },
        { "_Mercenaries/Animation/ch/chi2/motlist/chi2_general2.motlist", 1001, 0x0, 0x0, prova = { { 70, 1130 }, { 80, 1080 }, { 90, 1040 } }, um = 0, falta = nil,
            dele = "0-3 5-8 10-13 15-18 20-23 25-28 30-33 35-36 40-43 45-48 50-53 55-56 60-61 65-68 70-75 80-85 90-95 105-106 110-111 115-116 120-125 140 142 144 146 156-167 170-177 221 225 231 235 242-243 248-261 300-301 305-306 310-315 346-357 360-363 400-415 420-429 442-443 450-455 460-465 470-475 480-485 530-531 603 605 607 609 612-613" },
        { "_Mercenaries/Animation/ch/chi2/motlist/chi2_damage.motlist", 5000, 0x0, 0x0, prova = { { 104, 100 }, { 105, 80 }, { 114, 140 } }, um = 0, falta = nil,
            dele = "0-7 11 13 20 100-106 110-116 120-126 130 132 134 136 138 140-143 145-148 150 152 156 158 160 170 180 182 200 205 210 215 250 255 260 265 300 350 500-506 600-601 603 900 902 904 906 908 910 912 916 930 932 934 936 938 940 960" },
        { "_Mercenaries/Animation/ch/chi2/motlist/chi2_other.motlist", 105, 0x0, 0x0, prova = { { 120, 100 }, { 220, 76 }, { 230, 120 } }, um = 100, falta = nil,
            dele = "100 102 104 108 110 120 122 150 220 225-226 228 230 235-236 252 310 315-316 320 325-326 328 330 335-336 340 343-344 346 350" },
        { "_Mercenaries/Animation/ch/chi2/motlist/chi2_danger.motlist", 1000, 0x20000000, 0x30000000, prova = {  }, um = 90, falta = nil,
            dele = "90-91 160 165 167 169-175 240 245 250 255 380-381 400 403 406 410 413 416 420 423 426 430 433 436 440 443 446 450 453 456 460 463 466 470 473 476 490 492 495 497 500 503 506 510 513 516 520 526-527 530 532 534 536 540 1160 1165 1167 1169-1175 1400 1403 1406 1410 1413 1416 1420 1423 1426 1430 1433 1436 1440 1443 1446 1450 1453 1456 1460 1463 1466 1470 1473 1476 1490 1492 1495 1497 1500 1506 1510 1513 1516" },
        { "_Mercenaries/Animation/ch/chi2/motlist/chi2_defence.motlist", 1000, 0x100000, 0x100000, prova = { { 160, 333 } }, um = 160, falta = nil,
            dele = "160 165 167 169 374 400 403 406 410 413 416 420 423 426 430 433 436 440 443 446 450 453 456 460 463 466 470 473 476 500 503 506 510 513 516 520 526-527 530 532 534 536 540 1120-1121 1169 1500 1503 1506 1510 1513 1516 4500 4503 4506 4510 4513 4516 4520-4527 4530 4532 4534 4536 4540-4543 4545 4553-4555" },
    },
    hunk = {
        { "_Mercenaries/Animation/ch/chi3/motlist/chi3_general.motlist", 1000, 0x0, 0x0, prova = { { 900, 97 }, { 902, 187 }, { 906, 187 } }, um = 900, falta = nil,
            dele = "900 902 906 7900-7901" },
        -- v119: o lado dele na quebra de pescoco, num banco que o Leon nao usa: so toca quando o coop_pescoco.lua pede
        { "_Mercenaries/Animation/ch/chc0/motlist/0th/chi3/chc0_jack_chi3_0th_com.motlist", 9102, 0x0, 0x0, prova = { { 1210, 220 } }, um = 1210, falta = nil,
            dele = "1210" },
    },
    wesker = {
        { "_Mercenaries/Animation/ch/chi5/motlist/chi5_general.motlist", 1000, 0x0, 0x0, prova = { { 900, 125 }, { 901, 175 }, { 902, 120 } }, um = 900, falta = nil,
            dele = "900-903 906-907 7110" },
    },
    luis = {
        { "_Mercenaries/Animation/ch/chi1/motlist/chi1_general.motlist", 1000, 0x0, 0x0, prova = { { 91, 2540 }, { 160, 3000 }, { 182, 150 } }, um = 91, falta = nil,
            dele = "91 160 169 180-185 500 503 506 510 513 516 520 526-527 530 532 534 536 540 543 700 703 706 710 713 716 720 726-727 900-907 950-953 960 970-972 974 980 983 1050 1060 1160 1169 1180-1185 2500 2503 2506 2510 2513 2516 2520 2526-2527 2530 2532 2534 2536 2539-2540 2550-2551 3500 3503 3506 3510 3513 3516 3520 3526-3527 3530 3532 3534 3536 3540 7900-7902 9070-9071" },
        { "_Mercenaries/Animation/ch/chi1/motlist/chi1_general2.motlist", 1001, 0x0, 0x0, prova = { { 17, 270 }, { 18, 270 }, { 22, 300 } }, um = 17, falta = nil,
            dele = "17-18 22-23 25-26 30-33 37-38 42-43 150 152 154 184 240-261 420-421 900-902 922-924 926-935 950 1000-1001 1003 1160-1163 1210 2000-2001 9950-9957" },
        { "_Mercenaries/Animation/ch/chi1/motlist/chi1_damage.motlist", 5000, 0x0, 0x0, prova = { { 134, 220 }, { 400, 225 }, { 401, 158 } }, um = 134, falta = nil,
            dele = "134 400-403 520-521 525-526 530-531 540 545 550 590-591 1000 1002 1004 1006 1500 1502 1504 2000 9500" },
        { "_Mercenaries/Animation/ch/chi1/motlist/chi1_defence.motlist", 1000, 0x100000, 0x100000, prova = { { 160, 2433 }, { 500, 64 }, { 503, 72 } }, um = 160, falta = 790,
            dele = "160 500 503 506 510 513 516 523 530 532 534 536 910 915 970-973 1000-1001 1003-1004 1008 1010-1011 1013 1020 1500 1503 1506 1510 1513 1516 2500 2503 2506 2510 2513 2516 2520 2526-2527 2530 2532 2534 2536 2539-2540 6500 6520 6540" },
    },
    ashley = {
        { "_Chainsaw/Animation/ch/cha1/motlist/cha1_generalPL.motlist", 1000, 0x0, 0x0, prova = { { 160, 1810 }, { 165, 185 }, { 167, 230 } }, um = 90, falta = nil,
            dele = "90-91 130-131 160 165 167-171 174-175 180-185 240 245 250 255 310 320-321 340-342 350-352 357-358 360 362 367-368 370-375 380-381 400 403 406 410 413 416 420 423 426 430 433 436 440 443 446 450 453 456 460 463 466 470 473 476 490 492 495 497 500 503 506 510 513 516-517 520 526-527 530 532 534 536 540-541 543 545 550-552 554-556 570 580-581 700 703 706 710 713 716 720 726-727 730-731 740-742 910 913 915 917 950-957 960 970-977 980-988 1050 1060 1160 1165 1167-1171 1174-1175 1180-1185 1400 1403 1406 1410 1413 1416 1420 1423 1426 1430 1433 1436 1440 1443 1446 1450 1453 1456 1460 1463 1466 1470 1473 1476 1490 1492 1495 1497 1500 1503 1506 1510 1513 1516 2170-2171 2200 2205 2210 2215 2500 2503 2506 2510 2513 2516 2520 2526-2527 2530 2532 2534 2536 2539-2540 2546 3500 3503 3506 3510 3513 3516 3520 3526-3527 3530 3532 3534 3536 3540 5500 5503 5506 5580 5585 5590 5593 5596 5599-5600 5603 5606 5700 5703 5706 5780 5799-5800 5803 5806 6500 6520 6526-6527 6540" },
        { "_Chainsaw/Animation/ch/cha1/motlist/cha1_general2.motlist", 1001, 0x0, 0x0, prova = { { 10, 220 }, { 11, 220 }, { 17, 220 } }, um = 10, falta = nil,
            dele = "10-11 17-18 20-23 30-31 35-36 42-43 45-46 110-111 140 142 144 146 156-167 170-177 240-245 248-251 258-259 310-315 350-353 370-375 380-381 384-385 388-405 420-421 599 601 612-613 630 800-801 805-810 850-863 900-901 905-906 910-913 915-916 920-921 925-928 930-931 935-936 940-941 945-946 950-953 955 960-961 964-965 970-971 975-976 980-981 985-986 990-991 995-998 1000-1006 1010-1011 1015-1016 1020-1021 1030-1035 1100-1103 1106-1107 1160-1161 1500-1501 1505-1506 1510-1511 1515-1516 1600-1611 2000-2001 2005-2008 3000-3003 3010-3011 3042-3043 3110-3111 3925-3928 9000 9100 9103 9105 9950-9957" },
        { "_Chainsaw/Animation/ch/cha1/motlist/cha1_damage.motlist", 5000, 0x0, 0x0, prova = { { 115, 140 }, { 116, 100 }, { 143, 150 } }, um = 115, falta = nil,
            dele = "115-116 143 250 255 260 500-505 510 520-521 525-526 530-531 540 545 550 590-591 900 902 904 906 908 910 912 930 932 934 936 938 940 1000 1002 1004 1006 1150 1156 1900 9000 9010 9500" },
        { "_Chainsaw/Animation/ch/cha1/motlist/cha1_other.motlist", 105, 0x0, 0x0, prova = { { 100, 90 }, { 101, 90 }, { 104, 90 } }, um = 100, falta = nil,
            dele = "100-107 120-123 130-133 140-141 150 220 223-226 228 420-428 430-438 520-528 530-538" },
        { "_Chainsaw/Animation/ch/cha1/motlist/cha1_defencePL.motlist", 1000, 0x100000, 0x100000, prova = { { 400, 95 }, { 406, 100 }, { 410, 85 } }, um = 90, falta = 790,
            dele = "90-91 130-131 160 165 167-171 174-175 180-185 240 245 250 255 310 320-321 340-342 350-352 357-358 360 362 367-368 370-375 380-381 400 403 406 410 413 416 420 423 426 430 433 436 440 443 446 450 453 456 460 463 466 470 473 476 490 492 495 497 500 503 506 510 513 516-517 520 526-527 530 532 534 536 540-541 543 545 550-552 554-556 570 580-581 700 703 706 710 713 716 720 726-727 730-731 740-742 910 913 915 917 950-957 960 970-977 980-988 1050 1060 1160 1165 1167-1171 1174-1175 1180-1185 1400 1403 1406 1410 1413 1416 1420 1423 1426 1430 1433 1436 1440 1443 1446 1450 1453 1456 1460 1463 1466 1470 1473 1476 1490 1492 1495 1497 1500 1503 1506 1510 1513 1516 2170-2171 2200 2205 2210 2215 2500 2503 2506 2510 2513 2516 2520 2526-2527 2530 2532 2534 2536 2539-2540 2546 3500 3503 3506 3510 3513 3516 3520 3526-3527 3530 3532 3534 3536 3540 5500 5503 5506 5580 5585 5590 5593 5596 5599-5600 5603 5606 5700 5703 5706 5780 5799-5800 5803 5806 6500 6520 6526-6527 6540" },
    },
}
CONJ.hunnigan = CONJ.ada
local ARQ = "coop/movimentos.json"
local ligado = true
pcall(function() local c = json.load_file(ARQ); if c and c.ligado == false then ligado = false end end)
local linhas = {}
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 80 then table.remove(linhas, 1) end
    if coop_log_gravar then coop_log_gravar("coop/movimentos_log.json", linhas) end
end
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local INFO_T = "getMotionInfo(System.UInt32, System.Int32, System.UInt32, via.motion.MotionInfo)"
local info = nil
local function duracao(m, banco, tipo, id) -- quadros do movimento que o corpo tocaria agora, ou nil se ele nao tem
    info = info or sdk.create_instance("via.motion.MotionInfo", true):add_ref()
    if m:call(INFO_T, banco, tipo, id, info) ~= true then return nil end
    return info:call("get_MotionEndFrame")
end

-- numeros que sao mesmo do personagem (o resto da lista dele repete o do Leon): banco -> { numero -> true }
local function ler_faixas(s)
    local t = {}
    for a, b in s:gmatch("(%d+)%-?(%d*)") do for i = tonumber(a), tonumber(b ~= "" and b or a) do t[i] = true end end
    return t
end
local function proprios_de(c)
    local r = {}
    for _, l in ipairs(c) do
        local t = r[l[2]] or {}
        for i in pairs(ler_faixas(l.dele)) do t[i] = true end
        r[l[2]] = t
    end
    return r
end

-- listas pedidas ao jogo: caminho -> { h = arquivo pedido, b = banco deste corpo } (o arquivo e lido em segundo plano)
-- v113: um banco solto nunca diz que foi lido (o jogo so monta o conteudo dele depois que ele esta num corpo). Por isso ele entra no corpo
-- na hora e a conferencia e feita la. Enquanto o arquivo nao chega, o jogo pula essa lista e toca a do Leon; o que a lista nao tem, tambem.
local bancos = {}
local function novo_banco(l, h)
    local n = sdk.create_instance("via.motion.DynamicMotionBank"):add_ref()
    n:call(".ctor")
    n:call("set_MotionList", h)
    n:call("set_OverwriteBankID", true); n:call("set_BankID", l[2])
    n:call("set_OverwriteBankType", true); n:call("set_BankType", l[3])
    n:call("set_OverwriteBankTypeMaskBit", true); n:call("set_BankTypeMaskBit", l[4])
    n:call("set_Priority", 10)
    return n
end
local function banco_de(l)
    local b = bancos[l[1]]
    if b ~= nil and (b == false or b.b) then return b end
    local ok, e = pcall(function()
        local h = b and b.h or sdk.create_resource("via.motion.MotionListResource", l[1]):add_ref():create_holder("via.motion.MotionListResourceHolder"):add_ref()
        local n = novo_banco(l, h)
        b = { b = n, h = h, a = n:get_address() }
    end)
    if not ok then b = false; L("nao abriu " .. l[1]:match("[^/]+$") .. ": " .. tostring(e):sub(1, 120)) end
    bancos[l[1]] = b
    return b
end
local function nome_de(l) return l[1]:match("([^/]+)%.motlist$") end

-- posto = { m = motor, corpo, quem, listas = { l... }, em, ok = { caminho -> true }, faltam = n, proprios, leon = { numero -> quadros } }
local posto = nil
local recusado = {}   -- lista que tirou um movimento do Leon neste jogo
-- v114: todo banco que o mod ja pos num corpo, mesmo depois de trocar de personagem, de corpo ou de save. Antes a troca de personagem
-- esquecia os do anterior: eles ficavam no corpo por cima dos novos (o Leon, a Ada e os outros com o jeito da Ashley).
local todos = {}
local NOMES, ver_nomes = {}, true -- nomes das listas: acha tambem as que sobraram de antes de um "Reset scripts"
for _, c in pairs(CONJ) do for _, l in ipairs(c) do NOMES[l[1]:match("([^/]+)%.motlist$"):lower()] = true end end
local function do_mod(b, a)
    if todos[a] then return true end
    if not ver_nomes then return false end
    local ok, r = pcall(function()
        if b:call("get_Priority") ~= 10 then return false end
        local p = tostring(b:call("get_MotionList"):call("get_ResourcePath")):lower()
        return NOMES[p:match("([^/\\]+)%.motlist") or ""] == true
    end)
    return ok and r
end
-- deixa no corpo so os bancos que nao sao daqui (ou tira so um), na mesma ordem
local function tirar(m, so)
    pcall(function()
        local meus, n, fica = so or todos, m:call("getDynamicMotionBankCount"), {}
        for i = 0, n - 1 do
            local b = m:call("getDynamicMotionBank", i)
            if not (b and meus[b:get_address()]) then fica[#fica + 1] = b or false end
        end
        if #fica == n then return end
        for i, b in ipairs(fica) do if b then m:call("setDynamicMotionBank", i - 1, b) end end
        for i = #fica, n - 1 do m:call("setDynamicMotionBank", i, nil) end -- solta o banco do corpo antes de encolher a lista
        m:call("setDynamicMotionBankCount", #fica)
    end)
end
local function por(m, l)
    local b, n = banco_de(l), m:call("getDynamicMotionBankCount")
    if not b then return end
    for i = 0, n - 1 do local x = m:call("getDynamicMotionBank", i); if x and x:get_address() == b.a then return end end
    m:call("setDynamicMotionBankCount", n + 1)
    m:call("setDynamicMotionBank", n, b.b)
    todos[b.a] = b.b
end
-- listas do mod que estao no corpo e nao sao do personagem de agora, e quantas das dele estao la
local function contar(m)
    local minhas, sobra, resto, tem = {}, {}, 0, 0
    if posto then for _, l in ipairs(posto.listas) do local b = bancos[l[1]]; if b and b.a then minhas[b.a] = true end end end
    for i = 0, m:call("getDynamicMotionBankCount") - 1 do
        local b = m:call("getDynamicMotionBank", i)
        local a = b and b:get_address()
        if a and minhas[a] then tem = tem + 1
        elseif a and do_mod(b, a) then sobra[a] = true; resto = resto + 1 end
    end
    return tem, resto, sobra
end
-- o jogo ja leu esta lista? "corpo" = o corpo toca com a duracao dela; "banco" = a lista responde, mas nao ha duracao para comparar
local TEM_NO_BANCO = "hasMotion(System.UInt32, System.UInt32, System.Int32)"
local function lida(m, l)
    if #l.prova > 0 then
        local pior
        for _, p in ipairs(l.prova) do
            local d = duracao(m, l[2], l[3], p[1])
            if not d or math.abs(d - p[2]) > 1.5 then pior = "movimento " .. p[1] .. " com " .. tostring(d) .. " quadros, o dele tem " .. p[2]; break end
        end
        if not pior then return "corpo" end
        local ok, r = pcall(function() local b = bancos[l[1]].b; return b:call(TEM_NO_BANCO, l[2], l.um, l[3]) == true or b:call(TEM_NO_BANCO, 0, l.um, 0) == true end)
        return nil, pior .. (ok and r and " (arquivo lido)" or " (arquivo ainda nao lido)"), ok and r
    end
    local ok, r = pcall(function() local b = bancos[l[1]].b; return b:call(TEM_NO_BANCO, l[2], l.um, l[3]) == true or b:call(TEM_NO_BANCO, 0, l.um, 0) == true end)
    if ok and r then return "banco" end
    return nil, "o banco nao responde" .. (ok and "" or ": " .. tostring(r):sub(1, 60))
end
local function colocar(m, corpo, quem)
    local c, vao, leon = CONJ[quem], {}, {}
    -- quantos quadros tem cada golpe do Leon, para o registro dizer de quem foi o golpe tocado
    for i = 900, 907 do leon[i] = duracao(m, 1000, 0, i) end
    for _, i in ipairs({ 500, 520 }) do leon[i] = duracao(m, 1000, 0, i) end
    for _, l in ipairs(c) do
        if not recusado[l[1]] and banco_de(l) then
            l.tinha = l.falta and duracao(m, l[2], l[3], l.falta) ~= nil
            por(m, l); vao[#vao + 1] = l
        end
    end
    posto = { m = m, corpo = corpo, quem = quem, listas = vao, em = os.clock(), ok = {}, faltam = #vao, proprios = {}, leon = leon, vezes = {} }
    L("movimentos de " .. quem .. ": " .. #vao .. " de " .. #c .. " listas postas no corpo, esperando o jogo ler")
end
-- confere as listas que ainda nao responderam
local function conferir()
    local p, agora = posto, os.clock()
    if p.faltam == 0 or agora < (p.ver or 0) then return end
    local t = agora - p.em
    if t > 30 then p.ver = agora + 2 end -- demorou: continua olhando, com calma
    local mudou = false
    for i = #p.listas, 1, -1 do
        local l = p.listas[i]
        if not p.ok[l[1]] then
            local como, motivo, arquivo = lida(p.m, l)
            if not como and arquivo and t > 6 then como = "arquivo" end -- lida, so a duracao nao bate com a que eu tinha anotado
            if como then
                p.faltam = p.faltam - 1
                if l.tinha and not duracao(p.m, l[2], l[3], l.falta) then
                    recusado[l[1]] = true
                    tirar(p.m, { [bancos[l[1]].a] = true }); table.remove(p.listas, i)
                    L(nome_de(l) .. ": tirou o movimento " .. l.falta .. " do Leon, entao saiu")
                else
                    p.ok[l[1]] = true; mudou = true
                    L(string.format("%s: lida em %.1f s e valendo no corpo (%s)%s", nome_de(l), t, como, como == "arquivo" and " " .. motivo or ""))
                end
            elseif t > 12 and not p.de_novo then
                -- nao veio: pede o arquivo outra vez, com banco novo
                tirar(p.m, { [bancos[l[1]].a] = true }); bancos[l[1]] = nil
                por(p.m, l); p.refeitas = (p.refeitas or 0) + 1
            elseif t > 24 and not p.avisei then
                L(nome_de(l) .. ": NAO entrou, fica o do Leon: " .. tostring(motivo))
            end
        end
    end
    if t > 12 and not p.de_novo then p.de_novo = true; if p.refeitas then L(p.refeitas .. " listas nao vieram em 12 s: pedidas de novo") end end
    if t > 24 then p.avisei = true end
    if mudou then
        -- numeros que sao do personagem: so das listas que o corpo ja toca
        local r = {}
        for _, l in ipairs(p.listas) do if p.ok[l[1]] then r[#r + 1] = l end end
        p.proprios = proprios_de(r)
        if p.faltam == 0 then L("movimentos de " .. p.quem .. ": " .. #r .. " de " .. #CONJ[p.quem] .. " listas valendo") end
    end
end

local eu, eu_a, motor = nil, nil, nil -- corpo do Leon de agora
local quadro, peso, peso_em = 0, 0, 0
local function quer() -- personagem que esta na tela agora e tem movimentos
    if not ligado or not coop_troca_montado then return nil end
    local q = coop_troca_montado()
    return q and CONJ[q] and q or nil
end
local function hora_boa() -- nao mexe no meio de uma cena, de um agarrao ou da queda
    if coop_caido and coop_caido() then return false end
    local ok, r = pcall(function()
        if sdk.get_managed_singleton("chainsaw.GuiManager"):call("get_IsPlayingEvent") == true then return false end
        local p = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef")
        return p:call("get_IsJacked") ~= true and p:call("get_IsInGrappleDamage") ~= true
    end)
    return not ok or r
end
local function olhar()
    local corpo = nil
    pcall(function() corpo = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef"):call("get_BodyGameObject") end)
    local a = corpo and corpo:get_address()
    if a ~= eu_a then
        eu, eu_a, motor, posto, ver_nomes = corpo, a, nil, nil, true
        for _, b in pairs(bancos) do if b then b.b, b.a = nil, nil end end -- corpo novo, bancos novos (os arquivos ja lidos continuam)
    end
    if not eu then return end
    motor = motor or eu:call("getComponent(System.Type)", sdk.typeof("via.motion.Motion"))
    if not motor then return end
    local q = quer()
    if posto and posto.quem ~= q then
        if not hora_boa() then return end
        tirar(posto.m); L("movimentos de " .. posto.quem .. " tirados"); posto = nil
    end
    -- v114: primeiro sai tudo o que sobrou de outro personagem; so depois entra o do personagem de agora
    local tem, resto, sobra = contar(motor)
    if resto > 0 then
        if not hora_boa() then return end
        tirar(motor, sobra); L(resto .. " listas de outro personagem tiradas do corpo")
        tem, resto = contar(motor)
        if resto > 0 then return end
    end
    ver_nomes = false
    if not q then return end
    if not posto then
        if hora_boa() then colocar(motor, eu, q) end
        return
    end
    -- o jogo pode refazer a lista de bancos (troca de arma, de area): poe de novo
    if tem < #posto.listas and hora_boa() then for _, l in ipairs(posto.listas) do por(motor, l) end end
    if posto.faltam > 0 and hora_boa() then conferir() end -- v120: a conferencia tambem tira e poe listas
end

-- registro: de quem foi o golpe (900 a 999) ou o primeiro passo de corrida que o corpo acabou de comecar
local ultimo_mov = nil
local function anotar(banco, id, camada, dele)
    local k = banco .. "|" .. id
    if k == ultimo_mov then return end
    ultimo_mov = k
    if banco ~= 1000 or not (id >= 900 and id <= 999 or id == 500 or id == 520) then return end
    local p = posto
    local v = (p.vezes[id] or 0) + 1; p.vezes[id] = v
    if v > (id >= 900 and 4 or 1) then return end
    local d = camada:call("get_EndFrame")
    local do_leon = p.leon[id]
    L(string.format("%s %d: %s (%.0f quadros; o do Leon tem %s)", id >= 900 and "golpe" or "corrida", id, dele and "de " .. p.quem or "do Leon", d or -1,
        do_leon and string.format("%.0f", do_leon) or "nenhum"))
end

-- quanto do movimento de agora e do proprio personagem (0 = do Leon, 1 = dele). A troca de aparencia usa isto: movimento do Leon e
-- convertido para o corpo novo; movimento feito para esse corpo passa direto, sem conversao.
function coop_mov_nativo()
    local agora = os.clock()
    local dt = math.min(0.1, agora - peso_em); peso_em = agora
    local alvo = 0
    if posto and motor then
        pcall(function()
            local c = motor:call("getLayer", 0)
            local bk, id = c:call("get_MotionBankID"), c:call("get_MotionID")
            local t = posto.proprios[bk]
            if t and t[id] then alvo = 1 end
            anotar(bk, id, c, alvo == 1)
        end)
    end
    local passo = dt * 6 -- uns 0,17 s, o tempo da mistura entre dois movimentos do jogo
    if peso < alvo then peso = math.min(alvo, peso + passo) else peso = math.max(alvo, peso - passo) end
    return peso
end

-- v119: o motor do corpo, se este movimento do personagem ja foi lido e esta nele (coop_pescoco.lua)
function coop_mov_tem(banco, id)
    local t = posto and motor and posto.proprios[banco]
    return t and t[id] and motor or nil
end

-- v117: o golpe que esta tocando agora: quem, numero, quadro, quantos quadros tem (coop_pescoco.lua)
-- v118: com o HUNK vale qualquer golpe de perto (900 a 907). So 900, 902 e 906 tem movimento dele; nos outros cinco o jogo toca o do Leon, e
-- por isso a quebra de pescoco nunca comecava.
function coop_mov_golpe()
    if not posto or not motor then return nil end
    local ok, id, q, fim = pcall(function()
        local c = motor:call("getLayer", 0)
        if c:call("get_MotionBankID") ~= 1000 then return nil end
        return c:call("get_MotionID"), c:call("get_Frame"), c:call("get_EndFrame")
    end)
    if not ok or not id then return nil end
    if posto.proprios[1000] and posto.proprios[1000][id] or posto.quem == "hunk" and id >= 900 and id <= 907 then return posto.quem, id, q or 0, fim end
end

-- o golpe: cada movimento de chute diz com que nome procurar a area de acerto no corpo ("FootballKick" do HUNK, "FatalKick_RS" da Ada,
-- "FatalKnife" do Krauser). O corpo do Leon nao tem esses nomes, e o chute passaria sem acertar: nesse caso vale a area do chute do Leon.
-- v117: o golpe do Wesker. Os quatro golpes de mao dele (900 a 903) batem com uma area de 1 m em volta de cada mao, mas ela so existe no corpo
-- dele: no do Leon o mesmo nome ("FatalRoundKick") e a perna direita, que fica de 1,1 a 1,7 m antes do inimigo. Por isso nao tirava vida.
-- Duas coisas, so com o Wesker e so nesses quatro: (1) vale a area da perna da frente, que e maior; (2) enquanto o golpe esta valendo, quem
-- estiver a 1 m das maos leva o golpe pelo pedido do proprio jogo (HitController.requestAttack): o dano, a reacao, a morte, a dificuldade e o
-- envio ao parceiro sao os de um chute normal. Uma vez por inimigo em cada golpe, e so com o corpo dele pronto (ver coop_corpo.lua).
local MAO = { [900] = "FatalKick_R", [901] = "FatalKick", [902] = "FatalKick_R", [903] = "FatalKick" }
local PONTOS = { -- as areas deste golpe no corpo dele no jogo: junta, raio, e onde fica o centro a partir da junta
    { "L_Hand", 1.0, -0.168, -0.027, -0.024 }, { "R_Hand", 1.0, -0.024, -0.378, -0.21 }, { "R_Forearm", 1.0, -0.522, -0.207, 0.391 },
    { "L_Shin", 0.3, 0, 0, 0 }, { "R_Shin", 0.4, 0, 0, 0 }, { "L_Foot", 0.3, 0, 0, 0 }, { "R_Foot", 0.4, 0, 0, 0 },
}
local DEPOIS, MAX = 0.15, 8
local mao = nil           -- o golpe de mao de agora: { id, chave, g, h, em, hc, feito = { inimigo -> true }, vida = { inimigo -> vida } }
local mao_vezes = 0
local T_HC, T_CC
local function dado_de(col, tipo) -- o dado de ataque ou de dano de uma area, se for mesmo desse tipo
    local ud = col and col:call("get_UserData")
    if not ud then return end
    if ud:get_type_definition():is_a(tipo) then return ud end
    -- v119: numa area de ataque o dado da forma e um intermediario, e o AttackUserData e o "pai" dele. Por isso os golpes de mao do Wesker
    -- diziam "sem dado de ataque" e nao pegavam ninguem
    local ok, pai = pcall(function() return ud:call("get_ParentUserData") end)
    if ok and pai and pai:get_type_definition():is_a(tipo) then return pai end
    return nil, ud:get_type_definition():get_full_name()
end
-- v119: o dado de ataque da area "h" (nome dela em numero). Primeiro pelo caminho direto; se o jogo guarda a area noutro lugar, olha todas as do corpo
local ATAQUE = "chainsaw.collision.AttackUserData"
local function achar_ataque(r, grupo, id, h)
    local ok, d, vi = pcall(function() return dado_de(r:call("getCollidable(System.UInt32, System.UInt32, System.UInt32)", grupo, id, 0), ATAQUE) end)
    if not ok then d, vi = nil, tostring(d):sub(1, 60) end
    if d then return d end
    pcall(function()
        for g = 0, math.min(r:call("getRequestSetGroupsCount") or 0, 16) - 1 do
            for i = 0, math.min(r:call("getNumRequestSets(System.UInt32)", g) or 0, 256) - 1 do
                pcall(function()
                    if (r:call("getNumCollidablesFromIndex(System.UInt32, System.UInt32)", g, i) or 0) < 1 then return end
                    local x, y = dado_de(r:call("getCollidableFromIndex(System.UInt32, System.UInt32, System.UInt32)", g, i, 0), ATAQUE)
                    vi = vi or y
                    if x and x:call("get_KeyNameHash") == h then d = x end
                end)
                if d then return end
            end
        end
    end)
    return d, vi
end
local function corpo_pronto(go) -- "pronto" do coop_corpo.lua; sem ele, a mesma conferencia feita aqui
    if coop_corpo_estado then return coop_corpo_estado(go, true) == "pronto" end
    local ef = go:call("getComponent(System.Type)", sdk.typeof("chainsaw.EPVExpertDamageEffect"))
    if ef then
        for _, f in ipairs(sdk.find_type_definition("chainsaw.EPVExpertDamageEffect"):get_fields()) do
            if not f:is_static() and f:get_type():get_full_name():find("EPVExpertDamageEffectPlayer", 1, true) then
                local l = f:get_data(ef)
                if l == nil then return false end
                local n = l:get_size()
                if n > 0 and (l:get_element(0) == nil or l:get_element(n - 1) == nil) then return false end
            end
        end
    end
    return go:call("get_UpdateSelf") ~= false
end
local function area_de_dano(hit) -- por onde o inimigo recebe golpe: o tronco (nos inimigos do jogo a area 0 e a cabeca e a 1 e o tronco)
    local r, um = hit:call("get_RequestSetCollider"), nil
    if r then
        for g = 0, math.min(r:call("getRequestSetGroupsCount") or 0, 6) - 1 do
            for i = 0, math.min(r:call("getNumRequestSets(System.UInt32)", g) or 0, 64) - 1 do
                for j = 0, math.min(r:call("getNumCollidablesFromIndex(System.UInt32, System.UInt32)", g, i) or 0, 2) - 1 do
                    local ud = dado_de(r:call("getCollidableFromIndex(System.UInt32, System.UInt32, System.UInt32)", g, i, j), "chainsaw.collision.DamageUserData")
                    if ud and j == 1 then return ud end
                    um = um or ud
                end
                if um then return um end
            end
        end
    end
    local ok, ud = pcall(function() return hit:call("get_DamageCalcInfo"):call("get_DamageUserData") end) -- por onde ele levou o ultimo golpe
    return ok and ud or nil
end
local function inimigos(f)
    local l = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("get_EnemyContextList")
    for i = 0, (l and l:call("get_Count") or 0) - 1 do
        pcall(function()
            local c = l:call("get_Item", i)
            local go = c and c:call("get_BodyGameObject")
            local hp = go and c:call("get_HitPoint")
            local v = hp and hp:call("get_CurrentHitPoint") or 0
            if v > 0 then f(c, go, v) end
        end)
    end
end
local function dist2(m, p, alto) -- da mao ao inimigo em pe: uma linha dos pes ate a cabeca
    local y = math.max(p.y, math.min(p.y + alto, m.y))
    local dx, dy, dz = m.x - p.x, m.y - y, m.z - p.z
    return dx * dx + dy * dy + dz * dz
end
local function golpe_de_mao(f, hc) -- no gancho, com a area do golpe valendo. Devolve a chave a usar
    if posto.quem ~= "wesker" or not motor then return nil end
    local c = motor:call("getLayer", 0)
    if c:call("get_MotionBankID") ~= 1000 then return nil end
    local id, q = c:call("get_MotionID"), c:call("get_Frame") or 0
    local chave = MAO[id]
    if not chave or not (posto.proprios[1000] and posto.proprios[1000][id]) then return nil end
    local agora = os.clock()
    if not mao or mao.id ~= id or q < mao.q - 1 or agora - mao.em > 0.5 then mao = { id = id, chave = chave, feito = {}, n = 0, quadros = 0, t = agora } end
    mao.em, mao.q, mao.hc = agora, q, hc
    return chave
end
local vida_antes = nil -- { id, inimigo -> vida }: a ultima vista antes de a area valer, para nao somar com a do proprio jogo
local function ver_antes()
    local c = motor:call("getLayer", 0)
    local id = c:call("get_MotionBankID") == 1000 and c:call("get_MotionID")
    if not id or not MAO[id] then vida_antes = nil; return end
    local v = {}
    inimigos(function(_, go, hp) v[go:get_address()] = hp end)
    vida_antes = { id = id, v = v }
end
local function bater()
    local g = mao
    if not g then if posto and posto.quem == "wesker" and motor then ver_antes() end return end
    local agora = os.clock()
    if agora - g.em > DEPOIS or not posto or posto.quem ~= "wesker" or not eu or g.t and agora - g.t > 1.5 then
        if g.n > 0 or mao_vezes < 6 then mao_vezes = mao_vezes + 1; L("golpe de mao " .. g.id .. ": " .. g.n .. " inimigos" .. (g.porque and " (" .. g.porque .. ")" or "")) end
        mao = nil; return
    end
    g.quadros = g.quadros + 1
    if not g.vida then g.vida = vida_antes and vida_antes.id == g.id and vida_antes.v or {}; vida_antes = nil end
    if g.quadros < 2 or g.n >= MAX or not g.h then return end -- o primeiro quadro e da area do proprio jogo
    local tr = eu:call("get_Transform")
    local ms = {}
    for _, o in ipairs(PONTOS) do
        local j = tr:call("getJointByName", o[1])
        if j then
            local p, q, x, y, z = j:call("get_Position"), j:call("get_Rotation"), o[3], o[4], o[5]
            local tx, ty, tz = 2 * (q.y * z - q.z * y), 2 * (q.z * x - q.x * z), 2 * (q.x * y - q.y * x)
            ms[#ms + 1] = { { x = p.x + x + q.w * tx + q.y * tz - q.z * ty, y = p.y + y + q.w * ty + q.z * tx - q.x * tz, z = p.z + z + q.w * tz + q.x * ty - q.y * tx }, o[2] }
        end
    end
    if #ms == 0 then g.porque = "sem as maos"; return end
    if not g.dado then
        local id = g.hc:call("findRequestSetId", g.g, g.h)
        local r = g.hc:call("get_RequestSetCollider")
        if not r or not id or id == 4294967295 or id == -1 then g.porque = "sem area"; return end
        if g.procurei then return end -- ja olhou neste golpe e nao achou
        g.procurei = true
        local vi
        g.dado, vi = achar_ataque(r, g.g, id, g.h)
        if not g.dado then g.porque = "sem dado de ataque, so " .. tostring(vi); return end
        g.dado = g.dado:add_ref()
    end
    T_HC, T_CC = T_HC or sdk.typeof("chainsaw.HitController"), T_CC or sdk.typeof("via.physics.CharacterController")
    inimigos(function(c, go, v)
        local a = go:get_address()
        if g.feito[a] or g.n >= MAX then return end
        local p = go:call("get_Transform"):call("get_Position")
        if math.abs(p.x - ms[1][1].x) > 5 or math.abs(p.z - ms[1][1].z) > 5 then return end
        local raio = 0.25
        pcall(function() local cc = go:call("getComponent(System.Type)", T_CC); local x = cc and cc:call("get_Radius"); if x then raio = math.max(0.2, math.min(1.5, x)) end end)
        local perto = false
        for _, m in ipairs(ms) do if dist2(m[1], p, 1.6) <= (m[2] + raio) ^ 2 then perto = true end end
        if not perto then return end
        if g.vida[a] and v < g.vida[a] then g.feito[a] = true; g.n = g.n + 1; return end -- a area do jogo ja pegou
        local hit = go:call("getComponent(System.Type)", T_HC)
        if not hit or hit:call("get_Setuped") ~= true or hit:call("get_Delegate") == nil or not corpo_pronto(go) then g.porque = "corpo ainda nao pronto"; return end
        local dano = area_de_dano(hit)
        if not dano then g.porque = "inimigo sem area de dano"; return end
        g.feito[a] = true -- antes do pedido: um erro no meio nunca repete o golpe
        g.hc:call("requestAttack(via.GameObject, chainsaw.collision.AttackUserData, chainsaw.collision.DamageUserData)", go, g.dado, dano)
        g.n = g.n + 1
    end)
end
local PADRAO = "FatalKick"
-- v118: a area do chute so entra no lugar da de um golpe de perto. A facada comum ("KnifeAttack", "KnifeAttackCombo") tambem nao existe no corpo do
-- Leon, porque quem acerta e a faca; sem o mod o jogo nao faz nada com ela no corpo. Trocada pela do chute, cada facada batia como um chute.
local FACA = { [3130781808] = true, [3414751484] = true }
local DE_GOLPE = { [2970507752] = true, [386066785] = true, [3103505388] = true, [658554481] = true } -- FootballKick, FatalKick_RS, FatalKnife, Hidden_Blade
local function de_golpe(h)
    if FACA[h] then return false end
    if DE_GOLPE[h] then return true end
    local c = motor and motor:call("getLayer", 0)
    if not c or c:call("get_MotionBankID") ~= 1000 then return false end
    local id = c:call("get_MotionID")
    return id >= 900 and id <= 999 or id >= 7900 and id <= 7999
end
local tem_area, trocados = {}, {}
local gancho = false
local function por_gancho()
    if gancho then return end
    gancho = true
    local ok, e = pcall(function()
        local T = sdk.find_type_definition("chainsaw.HitController")
        local procurar = T:get_method("findRequestSetId")
        sdk.hook(T:get_method("onUpdateMotionColliderTrack"), function(args)
            if not posto then return end
            pcall(function()
                local hc = sdk.to_managed_object(args[2])
                if not hc or hc:call("get_GameObject"):get_address() ~= eu_a then return end
                local f = sdk.to_managed_object(args[3])
                local h = f:call("get_KeyNameHash")
                if h == 0 then return end
                local g = f:call("get_RequestSetGroup")
                local bem, chave = pcall(golpe_de_mao, f, hc) -- v117
                if bem and chave then
                    if mao.hash == nil then
                        f:call("set_KeyNameForm", chave)
                        local n = f:call("get_KeyNameHash")
                        local id = procurar:call(hc, g, n)
                        if id ~= nil and id ~= 4294967295 and id ~= -1 then mao.hash = n
                        else mao.hash = false; mao.g, mao.h = g, h; f:call("set_KeyNameForm", "FatalRoundKick") end -- nao ha essa area: fica a de antes
                    elseif mao.hash and h ~= mao.hash then f:call("set_KeyNameForm", chave) end
                    if mao.hash then mao.g, mao.h = g, mao.hash end
                    return
                end
                local k = g .. "|" .. h
                if tem_area[k] == nil then
                    local id = procurar:call(hc, g, h)
                    tem_area[k] = id ~= nil and id ~= 4294967295 and id ~= -1
                    if not tem_area[k] then L("area que o corpo do Leon nao tem (" .. k .. "): " .. (de_golpe(h) and "golpe, usa a do chute dele" or "nao e golpe de perto, fica como no jogo")) end
                end
                if not tem_area[k] and de_golpe(h) then f:call("set_KeyNameForm", PADRAO); trocados[k] = true end
            end)
        end, function(r) return r end)
    end)
    L("gancho do golpe: " .. (ok and "ok" or tostring(e):sub(1, 120)))
end

-- ===== v119: o Wesker avanca ate o inimigo para bater, como no modo Mercenarios =====
-- O jogo ja tem esse avanco: todo golpe de perto estica o passo ate o alvo (PlayerBehaviorTreeAction_MFSM_AdjustApproach), andando de verdade,
-- com parede, chao e inimigo valendo. So que a tabela da campanha foi feita para os chutes do Leon: com o inimigo a menos de 2 m o golpe ja comeca
-- no quadro 31 ou 35, e o soco do Wesker bate no 23; mais longe, o passo acaba depois do soco. Por isso ele so acertava colado. E la o alcance dele
-- e de 10 m, contra 3 do Leon.
-- Aqui a tabela em memoria (nunca o arquivo) passa a ser a dos golpes dele, enquanto ele esta na tela: comeca antes, chega antes de bater, e o
-- golpe pode ser pedido de ate 6 m, que e o que o passo do jogo cobre. Trocou de personagem, desligou, carregou um save: volta tudo.
-- SEM CAIR: de longe, so com chao seguido ate o inimigo (coop_chao). Com um buraco no meio, o alcance fica o de sempre.
local AV = { quem = nil, lista = {}, alc = {}, dado = nil, perto = nil, falhou = false, ver = 0 }
AV.LONGE, AV.NOTA = 6.0, 10.0
-- golpe -> { quadro em que o passo termina (antes de bater), a que distancia do inimigo ele para, { quadro inicial, mistura } de perto, do meio e de longe }
AV.GOLPES = {
    wesker = {
        [900] = { 22, 0.9, { 10, 6 }, { 5, 8 }, { 0, 10 } }, [901] = { 37, 0.9, { 20, 6 }, { 14, 8 }, { 0, 10 } },
        [902] = { 20, 0.8, { 8, 6 }, { 3, 8 }, { 0, 10 } }, [903] = { 24, 0.8, { 11, 6 }, { 6, 8 }, { 0, 10 } },
        [906] = { 36, 1.0, { 20, 6 }, { 14, 8 }, { 0, 10 } }, [907] = { 37, 1.0, { 20, 6 }, { 12, 8 }, { 0, 10 } },
        [904] = {}, [905] = {}, -- estes dois sao os do Leon: so valem de mais longe
    },
    hunk = { [900] = { 22, 1.0, { 10, 6 }, { 4, 8 }, { 0, 10 } } }, -- o dele bate no 23, com o mesmo problema
}
AV.FAIXAS = { { 0, 1.6 }, { 1.6, 1.4 }, { 3, 9 } } -- distancia: de onde, e por quantos metros
AV.TIPOS = { [200000] = true, [200001] = true, [200002] = true, [200005] = true, [200008] = true } -- mais o padrao; os chefes ficam como no jogo
function AV.lugar(o, nome) -- onde o campo fica no objeto
    AV.onde = AV.onde or {}
    local t = o:get_type_definition()
    local k = t:get_full_name() .. nome
    if not AV.onde[k] then AV.onde[k] = t:get_field(nome):get_offset_from_base() end
    return AV.onde[k]
end
function AV.mudar(l, o, nome, mais, v, inteiro) -- muda um numero do objeto e guarda o de antes
    local a = AV.lugar(o, nome) + mais
    local antes = inteiro and o:read_dword(a) or o:read_float(a)
    l[#l + 1] = { o, a, antes, v, inteiro }
    if inteiro then o:write_dword(a, v) else o:write_float(a, v + 0.0) end
end
function AV.voltar(l) -- devolve o que ainda esta como o mod deixou
    for i = #l, 1, -1 do
        local x = l[i]
        pcall(function()
            if x[5] then if x[1]:read_dword(x[2]) == x[4] then x[1]:write_dword(x[2], x[3]) end
            elseif math.abs(x[1]:read_float(x[2]) - x[4]) < 0.001 then x[1]:write_float(x[2], x[3]) end
        end)
        l[i] = nil
    end
end
function AV.tirar()
    AV.voltar(AV.alc); AV.voltar(AV.lista)
    if AV.quem then L("avanco de " .. AV.quem .. " tirado: tabela do jogo de volta") end
    AV.quem, AV.dado, AV.perto, AV.longo, AV.buraco = nil, nil, nil, nil, nil
end
function AV.elementos(a) return a and a:get_elements() or {} end
function AV.achar() -- os numeros do jogador neste jogo (PlayerCommonParamUserData)
    local ctx = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef")
    for _, de in ipairs({ "get_HeadUpdater", "get_BodyUpdater" }) do
        local ok, r = pcall(function()
            local p = ctx:call(de):call("get_CommonParam")
            if p and not p:get_type_definition():get_field("_KickApproachData") then p = p:call("get_PlayerCommonParamUserData") end
            return p
        end)
        if ok and r and r:get_type_definition():get_field("_KickApproachData") then return r end
    end
    -- por outro nome neste jogo: procura no proprio jogador o campo que e desse tipo
    local ok, r = pcall(function()
        local t = ctx:get_type_definition()
        while t do
            for _, f in ipairs(t:get_fields()) do
                if not f:is_static() and f:get_type():get_full_name() == "chainsaw.PlayerCommonParameter" then
                    local p = f:get_data(ctx)
                    if p then return p:call("get_PlayerCommonParamUserData") end
                end
            end
            t = t:get_parent_type()
        end
    end)
    return ok and r or nil
end
function AV.por(quem, d)
    local n, estranho = 0, 0
    for _, a in ipairs(AV.elementos(d:get_field("_KickApproachData"))) do
        local g = a:get_field("_BankID") == 1000 and AV.GOLPES[quem][a:get_field("_MotionID")]
        local info = g and AV.elementos(a:get_field("_Info"))
        if info and #info == 3 then
            -- so mexe se a tabela for a que eu li no jogo: tres faixas, 0 a 2, 2 a 3 e 3 a 5 m
            local certa = true
            for i, x in ipairs(info) do
                local r = AV.lugar(x, "_DistanceRange")
                if math.abs(x:read_float(r) - ({ 0, 2, 3 })[i]) > 0.01 or math.abs(x:read_float(r + 4) - ({ 2, 1, 2 })[i]) > 0.01 then certa = false end
            end
            if not certa then estranho = estranho + 1
            else
                n = n + 1
                if quem == "wesker" then AV.mudar(AV.lista, info[3], "_DistanceRange", 4, 9) end
                if g[1] then
                    AV.mudar(AV.lista, a, "_AdjustEndFrame", 0, g[1]); AV.mudar(AV.lista, a, "_AdjustDistance", 0, g[2])
                    AV.mudar(AV.lista, info[1], "_Type", 0, 1, true) -- 2 = nao anda; de perto ele tambem acerta o passo
                    AV.mudar(AV.lista, info[1], "_DistanceRange", 4, AV.FAIXAS[1][2])
                    AV.mudar(AV.lista, info[2], "_DistanceRange", 0, AV.FAIXAS[2][1]); AV.mudar(AV.lista, info[2], "_DistanceRange", 4, AV.FAIXAS[2][2])
                    for i = 1, 3 do AV.mudar(AV.lista, info[i], "_BeginFrame", 0, g[2 + i][1]); AV.mudar(AV.lista, info[i], "_InterpolationFrame", 0, g[2 + i][2]) end
                end
            end
        end
    end
    AV.quem, AV.dado = quem, d
    L("avanco de " .. quem .. ": " .. n .. " golpes com o tempo dele" .. (estranho > 0 and ", " .. estranho .. " com tabela diferente da que eu conheco, deixados como estao" or ""))
end
function AV.alcance() -- quem: de quao longe o golpe pode ser pedido
    local f = AV.dado:get_field("_FatalRangeUserData")
    local function um(c)
        local k, r, nt = c:get_field("_Kick"), c:get_field("_RoundKick"), c:get_field("_Notice")
        local q = AV.lugar(k, "_Range")
        if math.abs(k:read_float(q) - 3) > 0.01 or math.abs(r:read_float(q) - 3.5) > 0.01 then return end
        AV.mudar(AV.alc, k, "_Range", 0, AV.LONGE); AV.mudar(AV.alc, r, "_Range", 0, AV.LONGE)
        if nt:read_float(q) < AV.NOTA then AV.mudar(AV.alc, nt, "_Range", 0, AV.NOTA) end
    end
    um(f:get_field("_FatalRange"))
    for _, x in ipairs(AV.elementos(f:get_field("_FatalRangeList"))) do if AV.TIPOS[x:read_dword(AV.lugar(x, "_CharacterKindID"))] then um(x:get_field("_CharacterFatalRange")) end end
end
function AV.tem_chao(p, t) -- chao seguido de p ate t? (o jogo confere as paredes; buraco, nao)
    if not coop_chao then return false end
    local dx, dz = t.x - p.x, t.z - p.z
    local n, y = math.ceil(math.sqrt(dx * dx + dz * dz) / 0.7), p.y
    for i = 1, n - 1 do
        local h = coop_chao(p.x + dx * i / n, y, p.z + dz * i / n, 1.5)
        if not h or h < y - 0.75 then return false end
        if h < y + 0.75 then y = h end -- mais alto que isso e alguem no caminho, nao o chao
    end
    return math.abs(y - t.y) < 1.2
end
function AV.alvo_longe(p) -- o inimigo que o jogo escolheu para o golpe esta longe e sem chao ate ele?
    local ctx, a = sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef"), {}
    pcall(function()
        local s = ctx:call("get_HeadUpdater"):call("get_TargetSelectorDriver")
        for _, m in ipairs({ "get_LastFatalTarget", "get_LockonTarget", "get_TargetObject" }) do pcall(function() local o = s:call(m); if o then a[o:get_address()] = true end end) end
    end)
    local ruim = nil
    inimigos(function(c, go)
        local e = go:get_address()
        if ruim or not (a[e] or a[c:get_address()] or AV.buraco == e) then return end
        local t = go:call("get_Transform"):call("get_Position")
        local d = math.sqrt((t.x - p.x) ^ 2 + (t.z - p.z) ^ 2)
        if d > 2.8 and d < AV.LONGE + 1.5 and not AV.tem_chao(p, t) then ruim = e end
    end)
    return ruim
end
function AV.olhar() -- umas 4 vezes por segundo
    local q = posto and posto.quem
    if q and not (AV.GOLPES[q] and quer() == q and posto.proprios[1000] and posto.proprios[1000][900]) then q = nil end
    if AV.quem and AV.quem ~= q then AV.tirar() end
    if not q or AV.falhou then return end
    local agora = os.clock()
    if not AV.quem or agora - AV.ver > 1 then
        AV.ver = agora
        local d = AV.achar()
        if AV.dado and (not d or d:get_address() ~= AV.dado:get_address()) then AV.tirar() end -- outra area, outros dados
        if not d then if not AV.avisei then AV.avisei = true; L("avanco: os dados do jogador ainda nao apareceram") end return end
        if not AV.quem then AV.por(q, d) end
    end
    if q ~= "wesker" then return end
    AV.buraco = AV.alvo_longe(eu:call("get_Transform"):call("get_Position"))
    if AV.buraco and #AV.alc > 0 then AV.voltar(AV.alc); if not AV.disse then AV.disse = true; L("sem chao ate o inimigo: alcance do jogo") end
    elseif not AV.buraco and #AV.alc == 0 then AV.alcance(); if not AV.longo then AV.longo = true; L("alcance do golpe: ate " .. AV.LONGE .. " m (" .. #AV.alc .. " numeros)") end end
end
function coop_mov_avanco() return AV end -- para teste

re.on_pre_application_entry("UpdateBehavior", function()
    if not mao and not (posto and posto.quem == "wesker") then return end
    local ok, e = pcall(bater)
    if not ok then mao = nil; L("golpe de mao: " .. tostring(e):sub(1, 160)) end
end)
re.on_frame(function()
    quadro = quadro + 1
    if quadro % 15 ~= 7 then return end
    if quer() then por_gancho() elseif not (posto or ver_nomes or next(todos) or AV.quem) then return end
    local ok, e = pcall(olhar)
    if not ok then L("erro: " .. tostring(e):sub(1, 160)) end
    ok, e = pcall(AV.olhar)
    if not ok then L("avanco: " .. tostring(e):sub(1, 160)); AV.tirar(); AV.falhou = true end
end)

-- menu: dentro do cartao "Seu personagem"
function coop_mov_menu(U)
    local m, v = U.chave("mov_proprio", TR("Movimentos do personagem", "The character's own moves"),
        TR("Corrida, luta, chutes e finalizações de cada um. Desligado, tudo como o Leon.", "Running, fighting, kicks and finishers of each one. Off: everything like Leon."), ligado)
    if m then ligado = v; pcall(json.dump_file, ARQ, { ligado = ligado }) end
    if ligado and coop_pescoco_menu and coop_troca_montado and coop_troca_montado() == "hunk" then coop_pescoco_menu(U) end -- v117
end

coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() AV.tirar(); posto, eu, eu_a, motor, tem_area, ver_nomes, mao = nil, nil, nil, nil, {}, true, nil end -- o corpo e limpo na conferencia seguinte (olhar)
re.on_script_reset(function() AV.tirar(); local m = posto and posto.m or motor; if m then tirar(m) end end)
