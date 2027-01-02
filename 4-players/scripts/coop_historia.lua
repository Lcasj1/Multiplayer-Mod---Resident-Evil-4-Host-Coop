-- RE4 Coop v115: a historia igual para todos. O mesmo arquivo serve nas versoes de 2 e de 4 jogadores.
-- Itens de historia (chaves, emblemas, cabecas, cartoes, engrenagem), o que eles abrem (portas, gavetas, altares, enigmas) e o que se
-- puxa ou gira (alavancas, manivelas, relogios), tambem na parte da Ashley.
-- Antes ia um AVISO na hora em que acontecia: quem entrava depois, saia e voltava ou carregava um save perdia o aviso para sempre.
-- Agora cada um manda o ESTADO: um bit por peca da historia ja resolvida, por item ja obtido e por marca que eles ligam. Quem nao tem,
-- faz aqui pelo caminho do proprio jogo (que toca a animacao, liga as marcas e vai para o save). Nada volta atras.
-- Regras: so da campanha do Leon; so do mesmo capitulo ou de um anterior (quem esta na frente manda tambem o retrato do capitulo de quem
-- esta atras); so mexe no que ja carregou perto de mim, ou no que uma porta carregada aqui precisa para abrir; item so entra com o Leon parado
-- (coop_itens.lua). Enquanto eu estou numa cena ou animacao, espera.
-- A lista abaixo saiu das cenas do jogo (so codigos e numeros).
local VERS = 1
local MARCAS = {
  "006cd629-cd1a-4d9e-b1a7-95346be9938d", "007f9db4-9ee1-4620-ab47-0060675bd269", "015590dc-675c-4a17-a745-4a5d89238cfe",
  "0abf96cb-a815-40dc-bfb6-ab0f5f932194", "0acfde24-bcad-4cb2-bd4b-a1c14150d531", "0c69a2ed-4f34-4aef-a7fb-f3e6f99e23ec",
  "1486e3fa-b473-4756-9c47-ba3acf3bb359", "16401ab7-4f1a-4ca6-8cf7-0b3ea209f8f6", "1c1b7bc4-82c1-46ae-bf32-5444673b0640",
  "1d6a68dd-11de-4a53-ab4f-3a90c8eeb100", "1e5b5c72-49e2-41d9-afd6-a7d3cf28d328", "1f720e6c-394b-46c0-be21-080d63f64814",
  "2174e0dc-766c-4dcb-83bf-c3303699669c", "23b8a6d7-8c8e-4060-b819-1383371f1bdc", "23d2d9df-d1db-4a62-9d03-814d11bac062",
  "268de69b-f321-4c0b-8404-f247a7a4806a", "2b5215d3-1c40-4473-9a37-2e149cfe0498", "2b795cab-fe8d-43fe-b213-cb8e902f46d8",
  "2c4a2a2b-ac94-4578-8f0e-dd62b64597b3", "2dec56f7-6be7-4693-ba11-f32a4d7c6635", "2e99d4b1-9726-4bf3-9fb8-41ac5f879853",
  "319b884a-a483-4640-8284-e7cc87edb40f", "3245b315-2ad9-4967-a274-a6c22edbd46c", "35dfb91b-c58a-4c88-ae71-d077a32282af",
  "3656b59c-d5a3-48b6-bee1-9d02d6eb58b0", "3c1e42cc-abed-423c-b244-2dad247daf04", "3c427c48-6073-41fb-9ca6-147012056b13",
  "3c581d56-43b5-477a-9a16-3b594105af94", "3d3bbeb0-aca9-46c0-85d8-75bd216813fa", "3e169c8e-4d82-4167-8a97-b832168a5a31",
  "43cb4e6f-2fd4-47ae-b0ef-784a35adb5e1", "449a07e9-6dd4-4c07-a9c2-8833ebb6d35f", "49529928-554c-4fb8-a886-988c7d6d0ccf",
  "4a764d68-9ad5-49da-9219-e8bd8407b30b", "4e26644e-af1e-4adf-85ed-f8ec1e14fc05", "517c534e-a585-484f-aa67-43a0f52bde40",
  "530119e4-b906-4c8b-8f78-5c98a7461fc2", "55698767-0d1e-4394-bd5c-ba58147898d5", "55738f12-12e3-4f5a-983b-e72a0a355203",
  "558fb228-4828-4f12-88bc-160b204d39aa", "568f74e1-a3f4-4585-b8a7-67eb5468c717", "57765911-6a9a-40a8-8d66-ee4ed01d95ed",
  "5a31682a-2c09-4857-b3c0-78ee1a65d663", "5a8e9d14-a47a-4186-b7fc-32adaae56a90", "5acc7706-36a2-4ecd-a93f-a9fd7ae0a469",
  "5c374460-2369-4f3b-bd34-ce4c14daf11b", "5c91b8d8-6a16-49be-a2f7-c77a75f4830c", "5ef2ed78-685d-4321-a133-b29a5c148513",
  "64e93888-fccb-4aea-ad03-4d543afa2780", "66c3edb3-2ce1-4fa9-a23e-6f62ff200bc1", "66e5e289-c2ea-48ca-ab6b-105f1203c5b7",
  "68885228-6955-4543-a7b5-2e7ce416463f", "6a703ed2-af21-4240-ae25-dabc99540fa8", "6b472ca8-53d8-4ccf-b959-5f95d23239b5",
  "6b500d6a-7259-46d2-9103-cceff785678f", "6d719fb6-dd0a-4bb3-891d-1eaaf31cec96", "6e23a0bd-f8b8-49c6-b433-e61a842652e3",
  "6f4d5ca1-ca33-496c-af72-bed2008343f1", "71469674-9532-40f7-8464-37eca3eeaa64", "72faef56-9595-4d91-9432-1197a40de089",
  "73d2cdef-2725-441f-b978-3358b36b6307", "75b2c92a-e311-4187-b096-3a982ff628b5", "75e26240-0f56-4536-b71c-9f78eea28505",
  "783998f1-4900-4700-8c79-94384394badb", "791a34cc-84d8-4748-bee5-744df033ac75", "7ada618b-6ebe-4eab-8b7b-f3e20423a728",
  "7bf34729-523f-4630-b840-971b437cdf9a", "7d6d8a6c-0d26-44b3-9076-a62129b44152", "7e861795-2d73-4c45-b3c4-f595c0504fef",
  "835979fc-30f4-4dfa-a748-8891af4c2754", "83f2e576-6a23-4afe-8ede-1e838ea73b35", "89737253-78b5-4787-b5c5-480b21943fa1",
  "8bb5dbef-6089-4ec6-85dd-0806d85dc22c", "8d62c28f-792a-4347-83ee-c28cb6bb924e", "8ec88ee2-1c01-45ed-9312-1d173c5dabac",
  "8f9fa01c-30bd-436c-b0d3-420bcf105bee", "910cd23a-9f67-4a0e-954c-42683e92f74e", "9281fdd0-4815-48d0-a2a0-1c25fb708b94",
  "94b72e80-fcb9-490e-bdfa-7880d387774d", "94bea661-88af-43d0-96e7-5051e05014bc", "950d9fa1-78cc-415b-83b1-47eb6d11636e",
  "97c21aac-2abf-4174-a46c-ad9ba171ba91", "98101eac-7d20-444f-a6a3-d96f1f28735e", "9b70afa4-bd9c-457f-a40d-301e935df5f6",
  "9cde2fdb-4122-46d9-9a40-34bdb15e48c3", "9d494417-7024-4f19-bcf7-b69cfbd79834", "9feb5f72-0a8b-48c1-a126-f41cfc8535c3",
  "a4f7d2f4-85c5-4264-acc1-af34eace4a9b", "a6d53854-f30a-43a7-8bdf-ac6bfa91fa13", "aaf2f5d1-1451-4771-aaec-435279130e9b",
  "aec8eab5-b3a8-416b-88bd-c749670e7388", "b104709e-cb4b-46d4-9489-7964eaa1c7e4", "b2d78ddd-3692-47fb-b247-6e6a91df8752",
  "b5e11a46-bba1-49c0-82dc-214ce7dffc2b", "b7a27d14-bc98-4a72-8759-6286418745c4", "b8261839-f5ad-493b-91a1-dda7f7da0495",
  "baf1ecf5-e885-4384-9e99-2529550a507a", "bc32c30f-1f7f-4d93-b969-069c637700f8", "bd783c4a-7250-4d63-82d2-fb33d70bda33",
  "bd96a300-a51a-42db-ba66-6a2fe451020a", "bf914bfd-d62a-4731-be50-7bbbfece36f8", "c0f1bd93-3518-4e66-b6b4-9d60c5c0e7ae",
  "c30b7b6f-bb62-43f8-9f4f-decdb749573a", "c32203a5-18d8-4c4d-9aac-850baea1e3d1", "c3e6f853-cc4d-4301-bdac-ac9bca8d6ac4",
  "c715f8be-efde-4a50-af38-b9189d7defbb", "ce4dddef-562a-4afd-ab76-8f046bdedd79", "cec7657e-0104-452a-bc1b-3eb734349bc9",
  "cf48e05d-310f-415d-bbcf-ddfa8099dc81", "d3d42b60-46fc-4d36-9b79-e6e8be45c953", "d5afa64a-817a-4490-ac07-15ed606364fe",
  "d9194128-c5ed-432a-aeab-2ced8ca57f1d", "d940b976-8545-40e3-8714-b34893d116cc", "dbd1bbc3-1361-4b6a-9ae0-35c2e41250e4",
  "dd34ba8e-f298-4e46-ae69-f8e1d6c68c44", "dd69f88a-8aa5-4833-bb43-5729cf3a3b98", "dd9080b0-2a6e-4051-ab11-240d6add1c7d",
  "de5e93e3-c933-4c4a-a8f8-ec78c7fe8ef9", "df2fbaf9-87cd-4f43-b4e5-ba40a2887ae8", "df4d57ed-9d5b-4366-b5bc-a05c083c4284",
  "e0befb77-c6db-4be4-b9c8-35345df405aa", "e4533b4d-cf81-4e05-9ff8-a79b17f0292c", "e8160399-c602-4150-a741-78a442e1f1ba",
  "e8986624-7b97-45dd-aadc-f603b67eb1df", "e8a1d757-7061-4f47-983f-71ecbb4fa6e8", "ea31e329-68a5-4ec3-8b55-9b7dc92a8d1a",
  "f0c9abbc-c581-4003-b19e-593eb94801fb", "f2ed3320-ee96-4056-887e-d162fe4ded42", "f35f2cb8-68be-4b5d-b34f-d9634e7890aa",
  "f75da1e6-23ab-4e7f-8070-8820f45df31d", "f80edab4-15f6-4fe2-ac18-ded036eb7c58", "f8d9bbd4-9ce3-448d-bad0-be8b9d2c68ec",
  "fe1e1dd9-e585-453a-b75f-6f568e5b75c2", "fede45e0-6a61-4ef4-9e74-6ddd5672020d", "fee2ab6d-59a5-4540-b6c2-4ca714f86dfc",
  "ff29dca3-96eb-43ae-abd4-bb2c16ced707",
}
-- codigo, classe, o que fazer aqui, { item = pode usar de novo }, marcas, quem depende dele, extra
local LISTA = {
  { 0x200B0588, "GmBrokenGate", "CHAMA", nil, { 131 }, { 0x200B0E26 }, { met = "executeBreak" } },
  { 0x200B0598, "GmHoldHandle", "MANIVELA", nil, nil, { 0x200B05BB } },
  { 0x200B0599, "GmHoldHandle", "MANIVELA", nil, { 112, 122 }, { 0x200B05BB, 0x200B0FD9, 0x200B0FDA } },
  { 0x200B059A, "GmHoldHandle", "MANIVELA", nil, { 71, 136 }, { 0x200B05BB, 0x200B0FD9, 0x200B0FDA } },
  { 0x200B05A7, "GmBigDoorLock", "FSM", nil, { 121 }, { 0x20410055 } },
  { 0x200B0601, "GmHoldHandle", "MANIVELA", { [504] = false }, { 35, 53 }, { 0x200B0600 }, { poe = true } },
  { 0x200B0627, "GmCrestPuzzleDoor", "CHAMA", nil, { 48 }, nil, { met = "forceOpened" } },
  { 0x200B0628, "GmCrestPuzzleDoor", "CHAMA", nil, { 48 }, nil, { met = "forceOpened" } },
  { 0x200B06A1, "GmLever", "USA", nil, nil, { 0x200B0B79 } },
  { 0x200B06A3, "GmDoorLock", "FSM", nil, nil, { 0x200B0544 } },
  { 0x200B0743, "GmMultiModify", "VARIOS", { [514] = false, [515] = false, [516] = false }, { 4, 36, 43, 54, 69, 93 }, { 0x200B0742 }, { n = 3 } },
  { 0x200B077C, "GmDoorLock", "FSM", nil, nil, { 0x200B0779 } },
  { 0x200B078F, "GmDoubleInteract", "ROTINA", nil, { 52 }, { 0x200B075E }, { rot = 2 } },
  { 0x200B0799, "GmDoorLock", "FSM", nil, nil, { 0x200B0FBA } },
  { 0x200B0936, "GmHoldHandle", "MANIVELA", { [504] = false }, { 42 }, { 0x200B0943 }, { poe = true } },
  { 0x200B0946, "GmDoorLock", "FSM", nil, nil, { 0x200B0945 } },
  { 0x200B09F9, "GmHoldHandle", "MANIVELA", nil, nil, { 0x200B0DD3 } },
  { 0x200B0A6D, "GmChimeraHeadCase", "ROTINA", nil, { 113 }, nil, { rot = 1 } },
  { 0x200B0A6E, "GmPuzzleBooks", "ROTINA", { [541] = false, [542] = false, [543] = false, [544] = false }, { 44, 89, 132 }, nil, { rot = 4 } },
  { 0x200B0A87, "GmWeighingWeight", "ROTINA", nil, { 128 }, { 0x200B0AFD }, { rot = 1 } },
  { 0x200B0A88, "GmWeighingWeight", "ROTINA", nil, { 13 }, { 0x200B0A93 }, { rot = 1 } },
  { 0x200B0A89, "GmWeighingWeight", "ROTINA", nil, { 46 }, { 0x200B0A94 }, { rot = 1 } },
  { 0x200B0A8A, "GmWeighingWeight", "ROTINA", nil, nil, { 0x200B0B49 }, { rot = 1 } },
  { 0x200B0A8B, "GmWeighingWeight", "ROTINA", nil, nil, { 0x200B0B49 }, { rot = 1 } },
  { 0x200B0A8C, "GmWeighingWeight", "ROTINA", nil, { 100 }, { 0x200B0A91 }, { rot = 1 } },
  { 0x200B0A96, "GmWeighingWeight", "ROTINA", nil, nil, { 0x200B0A92 }, { rot = 1 } },
  { 0x200B0A97, "GmDoorLock", "FSM", nil, nil, { 0x200B0929 } },
  { 0x200B0AAE, "GmHoldHandle", "MANIVELA", nil, { 66 }, { 0x200B0AAF } },
  { 0x200B0ABC, "GmHoldHandle", "MANIVELA", nil, { 75 }, { 0x200B0AD7 } },
  { 0x200B0AE8, "GmDoorLock", "FSM", nil, nil, { 0x200B0AE7 } },
  { 0x200B0B14, "GmPuzzleLantern2", "LIGA", nil, { 133 }, nil, { port = { "Correct" } } },
  { 0x200B0B18, "GmBreakMove", "LIGA", nil, { 26 } },
  { 0x200B0B29, "GmWeighingWeight", "ROTINA", nil, { 90 }, nil, { rot = 1 } },
  { 0x200B0B3B, "GmDoorLock", "FSM", nil, nil, { 0x200B0A6C } },
  { 0x200B0B4E, "GmFlagLever", "USA", nil, { 28 }, { 0x200B088C } },
  { 0x200B0B4F, "GmFlagLever", "USA", nil, { 70 }, { 0x200B088C } },
  { 0x200B0B50, "GmFlagLever", "USA", nil, { 86 }, { 0x200B088C } },
  { 0x200B0B54, "GmBrokenGate", "CHAMA", nil, { 97 }, { 0x200B0E27 }, { met = "executeBreak" } },
  { 0x200B0B55, "GmUseItem", "LIGA", { [513] = false }, { 5, 78 } },
  { 0x200B0B7E, "GmWeighingWeight", "ROTINA", nil, nil, { 0x200B0D80 }, { rot = 1 } },
  { 0x200B0B96, "GmCrestPuzzleDoor", "CHAMA", nil, { 88 }, nil, { met = "forceOpened" } },
  { 0x200B0BB6, "GmKeyBundleAttachment", "LIGA", { [547] = true }, { 102 } },
  { 0x200B0BC0, "GmDoorLock", "FSM", nil, { 6 } },
  { 0x200B0BEB, "GmLever", "USA", nil, { 49 }, { 0x200B0BED, 0x204D004E, 0x204D0074 } },
  { 0x200B0C15, "GmDoorLock", "FSM", nil, nil, { 0x200B0C13 } },
  { 0x200B0C27, "GmBigDoorLock", "FSM", nil, { 63 }, { 0x200B0C26, 0x200B0E14 } },
  { 0x200B0C37, "GmSwordWall", "ESPADA", { [538] = false, [539] = false, [549] = false, [550] = false }, nil, { 0x200B09FA } },
  { 0x200B0C38, "GmSwordWall", "ESPADA", { [538] = false, [539] = false, [549] = false, [550] = false }, nil, { 0x200B09FA } },
  { 0x200B0C39, "GmSwordWall", "ESPADA", { [538] = false, [539] = false, [549] = false, [550] = false }, nil, { 0x200B09FA } },
  { 0x200B0C3A, "GmSwordWall", "ESPADA", { [538] = false, [539] = false, [549] = false, [550] = false }, nil, { 0x200B09FA } },
  { 0x200B0C42, "GmCubeCase", "LIGA", nil, { 65 }, nil, { port = { "Unlock" } } },
  { 0x200B0C43, "GmCubeCaseAttachment", "CUBO", { [548] = true } },
  { 0x200B0C47, "GmCubeCase", "LIGA", nil, { 20 }, nil, { port = { "Unlock" } } },
  { 0x200B0C48, "GmCubeCaseAttachment", "CUBO", { [548] = true } },
  { 0x200B0C55, "GmKeyBundleAttachment", "LIGA", { [547] = true } },
  { 0x200B0C58, "GmCubeCase", "LIGA", nil, { 104 }, nil, { port = { "Unlock" } } },
  { 0x200B0C59, "GmCubeCaseAttachment", "CUBO", { [548] = true } },
  { 0x200B0C9C, "GmHeadStatue", "LIGA", { [552] = false }, { 19 }, { 0x200B07CA } },
  { 0x200B0C9D, "GmHeadStatue", "LIGA", { [552] = false }, { 45 }, { 0x200B07CA } },
  { 0x200B0C9F, "GmWeighingWeight", "ROTINA", nil, nil, { 0x200B0C9E }, { rot = 1 } },
  { 0x200B0CD3, "GmWeighingWeight", "ROTINA", nil, { 109 }, nil, { rot = 1 } },
  { 0x200B0D44, "GmCubeCase", "LIGA", nil, { 68 }, nil, { port = { "Unlock" } } },
  { 0x200B0D45, "GmCubeCaseAttachment", "CUBO", { [548] = true } },
  { 0x200B0D58, "GmKeyBundleAttachment", "LIGA", { [547] = true } },
  { 0x200B0D87, "GmPuzzleChair2Control", "ROTINA", nil, { 116 }, { 0x200B0A6D }, { rot = 5, port = { "EndCorrect" } } },
  { 0x200B0DA9, "GmCubeCase", "LIGA", nil, { 134 }, nil, { port = { "Unlock" } } },
  { 0x200B0DAA, "GmCubeCaseAttachment", "CUBO", { [548] = true } },
  { 0x200B0DB1, "GmDoorLock", "FSM" },
  { 0x200B0DC0, "GmCrestPuzzleDoor", "CHAMA", nil, { 91 }, nil, { met = "forceOpened" } },
  { 0x200B0DD2, "GmLever", "USA", nil, { 31 } },
  { 0x200B0E20, "GmBigDoorLock", "FSM", nil, nil, { 0x200B0E1F } },
  { 0x200B0E23, "GmUseItem", "LIGA", { [506] = false }, { 12 } },
  { 0x200B0E32, "GmKeyBundleAttachment", "LIGA", { [547] = true } },
  { 0x200B0E51, "GmSwitchRiseLever", "SUBE", nil, { 61, 119 }, { 0x200B07D2, 0x200B0E70 } },
  { 0x200B0E52, "GmLever", "USA", nil, { 96 }, { 0x200B07C5 } },
  { 0x200B0E53, "GmLever", "USA", nil, { 9 }, { 0x200B07C4 } },
  { 0x200B0E57, "GmKeyHole", "LIGA", { [534] = true }, nil, { 0x200B0E56 } },
  { 0x200B0EAA, "GmWallClock", "ROTINA", nil, { 2, 34, 51, 76 }, { 0x200B0EAE }, { rot = 2 } },
  { 0x200B0EAC, "GmWallClock", "ROTINA", nil, { 1, 40, 76, 80, 110, 123, 126 }, { 0x200B0EAF }, { rot = 2 } },
  { 0x200B0F02, "GmKeyHole", "LIGA", { [528] = false } },
  { 0x200B0F03, "GmKeyHole", "LIGA", { [528] = false } },
  { 0x200B0F1F, "GmDoorLock", "FSM", nil, nil, { 0x200B0D36 } },
  { 0x200B0F7D, "GmKeyHole", "LIGA", { [528] = false } },
  { 0x200B0F8D, "GmDoorLock", "FSM", nil, { 27 }, { 0x200B0BD3 } },
  { 0x200C02F6, "GmPadlock", "CHAMA", nil, nil, { 0x200C02F5 }, { met = "requestBreak" } },
  { 0x200C03AE, "GmDoorBar", "ROTINA", nil, nil, { 0x200C03B0 }, { rot = 1 } },
  { 0x200C0418, "GmDoorLock", "FSM" },
  { 0x200C0456, "GmPushMove", "EMPURRA" },
  { 0x200C0471, "GmPuzzleCrystalBall", "LIGA", { [511] = false }, nil, { 0x200C0470 }, { port = { "Correct" } } },
  { 0x200C04A1, "GmFloorBoard", "TABUAS", nil, { 55 }, { 0x200C04C8 } },
  { 0x200C04B7, "GmKeyHole", "LIGA", { [503] = true }, nil, { 0x200C04B6 } },
  { 0x200C04C9, "GmThumbTurn", "FSM", nil, nil, { 0x200C0413, 0x200C0414 } },
  { 0x200C04D0, "GmBigDoorLock", "FSM", nil, nil, { 0x200C03DA } },
  { 0x200C04D1, "GmFloorBoard", "TABUAS", nil, { 87 }, { 0x200C04D2 } },
  { 0x200C04D9, "GmPowerUnitLever", "USA", nil, { 117 }, { 0x200C04D8 } },
  { 0x200C04DA, "GmMultiModify", "VARIOS", { [522] = false }, nil, nil, { n = 1 } },
  { 0x200C04FF, "GmDoorLock", "FSM", nil, nil, { 0x200C04FE } },
  { 0x200C054C, "GmHeadStatue", "LIGA", { [519] = false, [520] = false }, { 111 }, { 0x200C054B, 0x200C066F } },
  { 0x200C054D, "GmHeadStatue", "LIGA", { [519] = false, [520] = false }, { 118 }, { 0x200C054B, 0x200C066F } },
  { 0x200C054E, "GmHeadStatue", "LIGA", { [519] = false, [520] = false } },
  { 0x200C059B, "GmStonePiecePuzzle", "ROTINA", { [530] = false, [531] = false, [532] = false }, nil, nil, { rot = 1 } },
  { 0x200C05DB, "GmKeyHole", "LIGA", { [528] = false } },
  { 0x200C05FB, "GmMultiModify", "VARIOS", { [535] = true }, { 3 }, nil, { n = 1 } },
  { 0x200C05FE, "GmBigDoorSeptum", "LIGA", { [536] = false }, nil, { 0x200C05F7 } },
  { 0x200C0605, "GmMultiModify", "VARIOS", { [535] = true }, nil, nil, { n = 1 } },
  { 0x200C0606, "GmMultiModify", "VARIOS", { [535] = true }, nil, nil, { n = 1 } },
  { 0x200C060C, "GmKeyHole", "LIGA", { [528] = false } },
  { 0x200C060E, "GmKeyHole", "LIGA", { [528] = false } },
  { 0x200C0610, "GmKeyHole", "LIGA", { [528] = false } },
  { 0x200C0615, "GmPadlock", "CHAMA", nil, nil, { 0x200C049F }, { met = "requestBreak" } },
  { 0x200C061B, "GmMultiModify", "VARIOS", { [535] = true }, nil, nil, { n = 1 } },
  { 0x200C0625, "GmKeyHole", "LIGA", { [528] = false } },
  { 0x200C0628, "GmBigDoorLock", "FSM", nil, nil, { 0x200C0307 } },
  { 0x200C0638, "GmPuzzleStainedGlass", "ROTINA", { [553] = false }, nil, { 0x200C068B }, { rot = 2 } },
  { 0x200C066F, "GmChurchEmblemHolder", "ALTAR", nil, { 101 } },
  { 0x200C0670, "GmHeptaPuzzle", "ROTINA", nil, { 73 }, { 0x200C0671 }, { rot = 1 } },
  { 0x200C06C3, "GmHoldHandle", "MANIVELA", { [502] = true }, nil, { 0x200C0602, 0x200C0856 }, { poe = true } },
  { 0x200C06D9, "GmFatBreak", "ROTINA", nil, nil, nil, { rot = 2 } },
  { 0x200C0783, "GmPadlock", "CHAMA", nil, nil, { 0x200C06C7 }, { met = "requestBreak" } },
  { 0x200C078D, "GmMotionDoor", "FSM" },
  { 0x200C07A5, "GmHeptaPuzzle", "ROTINA", nil, { 62 }, { 0x200C07A4 }, { rot = 1 } },
  { 0x200C07D1, "GmKeyHole", "LIGA", { [551] = true }, { 57 }, { 0x200C07D0 } },
  { 0x200C0815, "GmKeyHole", "LIGA", { [503] = true }, nil, { 0x200C0450 } },
  { 0x200C0869, "GmLever", "USA", nil, { 47 }, { 0x200C0887 } },
  { 0x200C086A, "GmFallPicture", "LIGA", nil, nil, { 0x200C0869 }, { port = { "Fall" } } },
  { 0x200C086B, "GmDoorLock", "FSM" },
  { 0x200C086C, "GmDoorLock", "FSM", nil, nil, { 0x200C0417 } },
  { 0x200C0884, "GmPadlock", "CHAMA", nil, nil, { 0x200C0873 }, { met = "requestBreak" } },
  { 0x200C08B4, "GmHoldHandle", "MANIVELA", nil, { 14 }, { 0x200C05C7 } },
  { 0x200C08DF, "GmLever", "USA", nil, { 7 } },
  { 0x200C08E2, "GmPadlock", "CHAMA", nil, nil, { 0x200C08E1 }, { met = "requestBreak" } },
  { 0x200C0900, "GmKeyHole", "LIGA", { [503] = true }, { 124 }, { 0x200C08FF } },
  { 0x200C0924, "GmPadlock", "CHAMA", nil, nil, nil, { met = "requestBreak" } },
  { 0x200C0927, "GmPadlock", "CHAMA", nil, nil, { 0x200C03CB }, { met = "requestBreak" } },
  { 0x200C0928, "GmPadlock", "CHAMA", nil, nil, { 0x200C03C8 }, { met = "requestBreak" } },
  { 0x200C093C, "GmPushMove", "EMPURRA" },
  { 0x200C0A00, "GmDoorLock", "FSM", nil, nil, { 0x200C0673 } },
  { 0x201102D0, "GmPadlock", "CHAMA", nil, nil, { 0x201102CF }, { met = "requestBreak" } },
  { 0x201F0178, "GmTimingShutterGauge", "PORTAO" },
  { 0x201F01D7, "GmTimingShutterGauge", "PORTAO" },
  { 0x202000D8, "GmLever", "USA", nil, { 56, 74 }, { 0x202302B1 } },
  { 0x202000D9, "GmLever", "USA", nil, { 24, 79 }, { 0x202302B1 } },
  { 0x20210065, "GmGrateBox", "LIGA" },
  { 0x20210066, "GmGrateBox", "LIGA" },
  { 0x202100A4, "GmFreezerAuthenticationDevice", "CARTAO", { [507] = true, [508] = true }, nil, { 0x202100A5, 0x202100A6 } },
  { 0x202100AA, "GmFreezerAuthenticationDevice", "CARTAO", { [507] = true, [508] = true, [509] = true }, { 30, 67 } },
  { 0x202100B0, "GmCardKeyRewriteDevice", "GRAVA", { [508] = false, [512] = true }, { 10, 16, 99 }, { 0x2021014C } },
  { 0x202100BB, "GmCardKeyRewriteDevice", "GRAVA", { [507] = false }, { 17, 106, 135 } },
  { 0x202100BE, "GmUnlockPuzzle", "LIGA", nil, { 29 }, { 0x20220047 } },
  { 0x202100BF, "GmUnlockPuzzle", "LIGA", nil, { 127 }, { 0x20370018, 0x20370041, 0x20370044, 0x20370045, 0x20370046 } },
  { 0x202100F6, "GmMonitorRoomControlDevice", "LIGA", nil, { 32 }, { 0x202100F5, 0x20210147 }, { port = { "Open" } } },
  { 0x20210111, "GmBlastWall", "PAREDE", { [523] = false }, { 98, 114 }, { 0x2021014D } },
  { 0x2021011E, "GmFreezerAuthenticationDevice", "CARTAO", { [507] = true, [508] = true }, { 39, 64 }, { 0x20210120, 0x20210121 } },
  { 0x20210132, "GmLever", "USA", nil, nil, { 0x20210135 } },
  { 0x202201B4, "GmPadlock", "CHAMA", nil, { 95 }, { 0x202201B3 }, { met = "requestBreak" } },
  { 0x20220250, "GmPadlock", "CHAMA", nil, nil, { 0x2022024F }, { met = "requestBreak" } },
  { 0x20220272, "GmBigDoorLock", "FSM", nil, nil, { 0x20220271 } },
  { 0x2022027B, "GmDoorLock", "FSM", nil, nil, { 0x20110332 } },
  { 0x202202A6, "GmHoldHandle", "MANIVELA", { [529] = false }, { 37, 81 }, { 0x202202A5, 0x202202D0 }, { poe = true } },
  { 0x202202C5, "GmClosingBoardLock", "CHAMA", nil, { 115 }, { 0x202202C4 }, { met = "requestBreak" } },
  { 0x20220373, "GmMultiModify", "VARIOS", { [535] = true }, { 85 }, nil, { n = 1 } },
  { 0x20230063, "GmPowerSupplyLever", "LIGA", nil, { 72 }, { 0x2023017F } },
  { 0x2023012C, "GmDoorLock", "FSM", nil, nil, { 0x20250047 } },
  { 0x20230131, "GmGrateBox", "LIGA" },
  { 0x20230178, "GmFreezerAuthenticationDevice", "CARTAO", { [507] = true, [508] = true, [509] = true }, { 103 }, { 0x20230176, 0x20230177 } },
  { 0x2023024C, "GmDoorLock", "FSM", nil, { 83 }, { 0x202302B0, 0x20250039 } },
  { 0x202302A2, "GmBigDoorLock", "FSM", nil, nil, { 0x202300BA } },
  { 0x202302DE, "GmUnlockPuzzle", "LIGA", nil, { 41 }, { 0x2022004A } },
  { 0x2044001A, "GmHoldHandle", "MANIVELA", nil, { 38 }, { 0x2044001E, 0x204402E1 } },
  { 0x204B001D, "GmBigDoorLock", "FSM", nil, nil, { 0x20230197 } },
  { 0x204D004C, "GmLever", "USA", nil, { 58 }, { 0x204D004B } },
  { 0x204D0052, "GmHoldHandle", "MANIVELA", nil, nil, { 0x204D0051 } },
  { 0x20570001, "GmIronPipeLockDoor", "PROPRIA", nil, { 8 } },
  { 0x200C06FD, "GmDoor", "PORTA", { [551] = false } },
  { 0x201F00B2, "GmBoat", "BARCO", { [546] = false }, { 130 } },
}
-- alavancas que vao e voltam: vale a ultima mexida
local TROCAS = { { 0x200B08A4, "GmLeverKeep" }, { 0x200B0AD8, "GmSwitchLever" }, { 0x200B0AD9, "GmSwitchLever" }, { 0x200B0ADA, "GmSwitchLever" }, { 0x200B0ADB, "GmSwitchLever" }, { 0x200B0ADC, "GmSwitchLever" }, { 0x200B0B39, "GmSwitchLever" }, { 0x200B0B53, "GmSwitchLever" }, { 0x2018003E, "GmLeverKeep" }, { 0x202100F1, "GmPowerSwitchingLever" }, { 0x202100F2, "GmPowerSwitchingLever" }, { 0x202302B0, "GmLeverKeep" } }
local ITENS = {
  { 502, "Emblema Hexagonal", "Hexagonal Emblem", nil, { 94 } },
  { 503, "Chave com Insígnia", "Insignia Key", nil, { 60 } },
  { 504, "Roda de Halo", "Halo Wheel", nil, { 129 } },
  { 506, "Lanterna Rubra", "Crimson Lantern" },
  { 507, "Cartão do Andar 1", "Level 1 Keycard", nil, { 120, 21 } },
  { 508, "Cartão do Andar 2", "Level 2 Keycard", nil, { 77 } },
  { 509, "Cartão do Andar 3", "Level 3 Keycard", nil, { 108 } },
  { 511, "Bola de Cristal", "Crystal Marble", nil, { 23 } },
  { 512, "Chave Inglesa", "Wrench" },
  { 513, "Insígnia - Família Salazar", "Salazar Family Insignia", nil, { 22 } },
  { 514, "Cabeça de Leão", "Lion Head", nil, { 59 } },
  { 515, "Cabeça de Bode", "Goat Head", nil, { 15 } },
  { 516, "Cabeça de Serpente", "Serpent Head", nil, { 107 } },
  { 519, "Cabeça do Blasfemo", "Blasphemer's Head", nil, { 92 } },
  { 520, "Cabeça do Apóstata", "Apostate's Head", nil, { 82 } },
  { 522, "Engrenagem de Madeira", "Wooden Cog", nil, { 11 } },
  { 523, "Dinamite", "Dynamite", nil, { 33 } },
  { 524, "Chave do Luis", "Luis's Key", "cena" },
  { 528, "Chave Pequena", "Small Key", "lugares" },
  { 529, "Manivela do Ponto", "Checkpoint Crank", nil, { 84 } },
  { 530, "Peça Hexagonal A", "Hexagon Piece A", nil, nil, { 0x400301B1 } },
  { 531, "Peça Hexagonal B", "Hexagon Piece B", nil, nil, { 0x40030150 } },
  { 532, "Peça Hexagonal C", "Hexagon Piece C", nil, nil, { 0x40030151 } },
  { 534, "Chave da Masmorra", "Dungeon Key", nil, { 105 } },
  { 535, "Chave do Antigo Santuário", "Old Wayshrine Key", nil, nil, { 0x40030175 } },
  { 536, "Insígnia da Igreja", "Church Insignia" },
  { 537, "Chave da Moto Aquática", "Water Scooter Key", "cena" },
  { 538, "Espada Dourada", "Golden Sword", "parede" },
  { 539, "Espada de Ferro", "Iron Sword", "parede" },
  { 541, "Litografia Misteriosa A", "Lithographic Stone A" },
  { 542, "Litografia Misteriosa B", "Lithographic Stone B", nil, nil, { 0x4002C181, 0x4002C1BF } },
  { 543, "Litografia Misteriosa C", "Lithographic Stone C", nil, nil, { 0x4002C182, 0x4002C1C0 } },
  { 544, "Litografia Misteriosa D", "Lithographic Stone D", nil, nil, { 0x4002C183, 0x4002C1C1 } },
  { 546, "Combustível do Barco", "Boat Fuel", nil, { 125 } },
  { 547, "Molho de Chaves", "Bunch of Keys", nil, { 18 } },
  { 548, "Dispositivo Cúbico", "Cubic Device", nil, { 25 } },
  { 549, "Espada Ensanguentada", "Bloodied Sword", nil, { 50 } },
  { 550, "Espada Enferrujada", "Rusted Sword", "parede" },
  { 551, "Chave do Chalé do Caçador", "Hunter's Lodge Key", nil, nil, { 0x40030197, 0x4003019E } },
  { 552, "Chifre de Unicórnio", "Unicorn Horn" },
  { 553, "Dial Azul", "Blue Dial", nil, nil, { 0x400301C6 } },
}
-- os 8 lugares da Chave Pequena
local LUGARES = { 0x400301BB, 0x4003015C, 0x40030173, 0x40030147, 0x4003017F, 0x4002C1DD, 0x4002C1DA, 0x4002C1DC }

local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end
local ID0, PASSO_ID = 118400000, 1600 -- numero do item no jogo = ID0 + n * PASSO_ID
local PEQUENA = 528
local op = { ligado = true }
pcall(function() local c = json.load_file("coop/historia_opcoes.json"); if type(c) == "table" then for k in pairs(op) do if c[k] ~= nil then op[k] = c[k] == true end end end end)
local linhas, erros, pausado = {}, 0, false
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 300 then table.remove(linhas, 41) end
    if coop_log_gravar then coop_log_gravar("coop/historia_log.json", linhas) end
end
local function tentar(onde, f, ...)
    if pausado then return end
    local ok, a, b = pcall(f, ...)
    if ok then return a, b end
    erros = erros + 1
    if erros <= 20 then L("erro em " .. onde .. ": " .. tostring(a):sub(1, 220)) end
    if erros >= 120 then pausado = true; L("parei: erros demais nesta sessao") end
end
local function gerente(n) return sdk.get_managed_singleton("chainsaw." .. n) end
local function jogador() local cm = gerente("CharacterManager"); return cm and cm:call("getPlayerContextRef") or nil end
local function outros(seg)
    if coop_outros then return coop_outros(seg) end
    local r = coop_ler_remoto and coop_ler_remoto()
    if r and (coop_remoto_seq or 0) >= 2 and coop_remoto_chegou and os.clock() - coop_remoto_chegou < seg then return { { k = 2, r = r } } end
    return {}
end
local function nome_de(k) return coop_max_jog and coop_max_jog > 2 and coop_nome_de and coop_nome_de(k) or TR("Seu parceiro", "Your partner") end

-- ===== as listas em ordem =====
local P, POR_COD, N_BITS = {}, {}, 0 -- P[i] = peca; pos = primeiro bit dela
for i, x in ipairs(LISTA) do
    local e = x[7] or {}
    local p = { i = i, cod = x[1], classe = "chainsaw." .. x[2], modo = x[3], itens = x[4], marcas = x[5], dep = x[6], n = e.n or 1, rot = e.rot, port = e.port, met = e.met, poe = e.poe,
        pos = N_BITS, tem = 0, quer = 0 }
    N_BITS = N_BITS + p.n
    P[i], POR_COD[p.cod] = p, p
end
local IT, POR_N = {}, {}
for i, x in ipairs(ITENS) do
    local t = { i = i, n = x[1], id = ID0 + x[1] * PASSO_ID, pt = x[2], en = x[3], forma = x[4], marcas = x[5], chao = x[6], usos = {}, obt = false, tem = 0 }
    IT[i], POR_N[t.n] = t, t
end
POR_N[504].volta = true -- a roda pode ser tirada da primeira escada e levada para a outra
-- v119: chaves que o jogo deixa vender quando terminam (lista do proprio jogo). Estas ninguem tira da mochila: a pessoa vende a dela
for _, n in ipairs({ 503, 509, 512, 534, 535, 547, 548, 551 }) do POR_N[n].vende = true end
-- v119: so servem numa regiao, e da regiao seguinte nao se volta (2 = vila, 3 = castelo). Sobrou na mochila depois dela: nao serve mais
for _, n in ipairs({ 502, 511, 519, 520, 522, 529, 536, 546, 553 }) do POR_N[n].ate = 23000 end
for _, n in ipairs({ 504, 506, 513, 514, 515, 516, 541, 542, 543, 544, 549, 552 }) do POR_N[n].ate = 25000 end
for _, p in ipairs(P) do
    for n, volta in pairs(p.itens or {}) do if POR_N[n] then table.insert(POR_N[n].usos, { p = p, volta = volta }) end end
end
-- v121: a parte em que se joga com a Ashley (castelo, biblioteca e mausoleu): cada um resolve os puzzles dele, no tempo dele. O que o amigo
-- resolve la nao mexe em nada aqui, mesmo com a opcao ligada, e a insignia e o molho de chaves sao de cada um. Antes, a insignia que um pegava
-- ligava a marca do "caminho de volta" no jogo do outro, e com ela o jogo desliga o elevador da biblioteca: quem estava atras nao passava mais.
-- Inimigos nao entram aqui: continuam os mesmos para todos
local MINHA = {}
for _, cod in ipairs({ 0x200B0AAE, 0x200B0ABC, 0x200B0B14, 0x200B0B18, 0x200B0B55, 0x200B0B96, 0x200B0BB6, 0x200B0C55, 0x200B0D58, 0x200B0E32, 0x200B0EAA, 0x200B0EAC,
    0x200B0C54, 0x200B0D57, 0x200B0E31 }) do MINHA[cod] = true end -- os tres ultimos: baus que abrem com o molho de chaves
for _, n in ipairs({ 513, 547 }) do POR_N[n].forma = "ashley" end
function coop_historia_propria(cod) return MINHA[cod] == true end
-- qual bit do altar de varios encaixes e de qual item: a ordem e a do proprio objeto (lida dele); sem ele carregado, qualquer item conta o altar inteiro
local LUG = {}
for i, c in ipairs(LUGARES) do LUG[i] = { cod = c, vazio = false } end

-- ===== bits <-> texto (6 por letra) =====
local LETRAS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local VALOR = {}
for i = 1, 64 do VALOR[LETRAS:byte(i)] = i - 1 end
local function texto(n, f) -- f(k) = 0 ou 1, k de 0 a n - 1
    local t = {}
    for a = 0, n - 1, 6 do
        local v = 0
        for b = 0, 5 do if a + b < n and f(a + b) then v = v | (1 << b) end end
        t[#t + 1] = LETRAS:sub(v + 1, v + 1)
    end
    return (table.concat(t):gsub("A+$", "")) -- os zeros do fim nao vao
end
local function bit(s, k)
    local c = s:byte(k // 6 + 1)
    return c ~= nil and ((VALOR[c] or 0) >> (k % 6)) & 1 == 1
end

-- ===== o jogo daqui =====
local aplicando = false
function coop_historia_aplicando() return aplicando end
local gm_vez, fm_vez = nil, nil -- v120: dentro da volta do quadro, o gerente e a lista sao os mesmos para as 8 pecas (e as 4 marcas)
local function contexto(cod)
    local gm = gm_vez and gm_vez[1] or gerente("GimmickManager")
    local col = gm_vez and gm_vez[2] or gm and gm:get_field("_Context")
    if not col or col:call("ContainsKey", cod) ~= true then return nil, gm end
    return col:call("get_Item", cod), gm
end
local function atributo(c, i)
    local v = tonumber(c:call("getAttr(System.Int32)", i))
    if not v and i == 0 then return c:call("getGmFlag") == true and 1 or 0 end
    return math.floor(v or 0) & 0xFF
end
local tipos = {}
local function objeto(gm, c, classe) -- o objeto carregado, ja pronto, ou nil
    local nucleo = gm:call("findGimmick(chainsaw.ContextID)", c:call("get_ID"))
    local go = nucleo and nucleo:call("get_GameObject")
    if not go then return nil end
    tipos[classe] = tipos[classe] or sdk.typeof(classe)
    local g = go:call("getComponent(System.Type)", tipos[classe])
    return g and g:call("get_HasInitialized") == true and g or nil, g ~= nil
end
local GUIDS, tipo_guid = {}, nil
local function guid(i)
    if GUIDS[i] then return GUIDS[i] end
    tipo_guid = tipo_guid or sdk.find_type_definition("System.Guid")
    local g = tipo_guid:get_method("Parse(System.String)"):call(nil, MARCAS[i])
    GUIDS[i] = g
    return g
end
local function ver_marca(i) return (fm_vez or gerente("ScenarioFlagManager")):call("checkFlag(System.Guid)", guid(i)) == true end
local function por_marca(i) gerente("ScenarioFlagManager"):call("requestSetFlag(System.Guid, System.Boolean)", guid(i), true) end
local marca_aqui, vez_marca = {}, 0

-- capitulo: 20100 a 25999 = campanha do Leon
local cap, partida = nil, nil
local function ver_capitulo()
    local c = gerente("CampaignManager")
    local v = math.floor(tonumber(c:call("get_CurrentChapter")) or 0)
    cap = v >= 20000 and v < 26000 and v or nil
    local g = c:call("get_CampaignUniqueGuid"):call("ToString()")
    return type(g) == "string" and not g:find("^0+%-") and g or nil
end
-- em que capitulo cada peca e item ficou pronto, por campanha: serve para quem esta num capitulo de tras
local feito_em, sujo, gravei = {}, false, 0
local ARQ = "coop/historia.json"
local function carregar_partida(g)
    partida, feito_em = g, {}
    local ok, t = pcall(json.load_file, ARQ)
    local l = ok and type(t) == "table" and type(t.p) == "table" and t.p or {}
    for _, x in ipairs(l) do if x.g == g and x.v == VERS and type(x.f) == "table" then for k, v in pairs(x.f) do if type(v) == "number" then feito_em[k] = v end end end end
end
local function gravar()
    if not sujo or not partida or os.clock() - gravei < 5 then return end
    sujo, gravei = false, os.clock()
    local ok, t = pcall(json.load_file, ARQ)
    local l = { { g = partida, v = VERS, f = feito_em } }
    for _, x in ipairs(ok and type(t) == "table" and type(t.p) == "table" and t.p or {}) do if x.g ~= partida and #l < 12 then l[#l + 1] = x end end
    pcall(json.dump_file, ARQ, { p = l }, -1)
end
local function anotar_cap(chave, sim)
    if sim and not feito_em[chave] then feito_em[chave] = cap; sujo = true
    elseif not sim and feito_em[chave] then feito_em[chave] = nil; sujo = true end
end

-- ===== avisos =====
-- v116: nada aparece na tela durante o jogo; os ultimos ficam no F10, na janelinha dos itens
local avisos = {}
local function avisar(t) table.insert(avisos, 1, t); avisos[6] = nil end

-- ===== o que os outros tem =====
local lidos = {}    -- [k] = { s = texto, v = visao }
local visoes = {}   -- os que valem para mim agora: { k, cap, feito, marca, obt, tem, lug }
local function ler(s) -- "versao:capitulo:feitos:marcas:obtidos:na mochila:lugares:alavancas"
    local a = {}
    for x in (s .. ":"):gmatch("([^:]*):") do a[#a + 1] = x end
    if tonumber(a[1]) ~= VERS or not tonumber(a[2]) then return nil end
    return { cap = tonumber(a[2]), feito = a[3] or "", marca = a[4] or "", obt = a[5] or "", tem = a[6] or "", lug = a[7] or "", troca = a[8] or "" }
end
local function recolher()
    visoes = {}
    if not cap then return end
    for _, J in ipairs(outros(3)) do
        local s, ho = J.r.hs, J.r.ho
        local usar = nil
        if type(s) == "string" then
            local m = lidos[J.k]
            if not m or m.s ~= s then m = { s = s, v = ler(s), ho = {} }; lidos[J.k] = m end
            if m.v and m.v.cap <= cap then usar = m.v
            elseif m.v and type(ho) == "table" then -- ele esta na frente: so o que ele tinha feito ate o meu capitulo
                for _, t in ipairs(ho) do
                    if type(t) == "string" then
                        m.ho[t] = m.ho[t] or ler(t) or false
                        if m.ho[t] and m.ho[t].cap == cap then usar = m.ho[t] end
                    end
                end
            end
        end
        if usar then visoes[#visoes + 1] = { k = J.k, v = usar } end
    end
    for _, p in ipairs(P) do
        local q, de = 0, nil
        for _, V in ipairs(MINHA[p.cod] and {} or visoes) do
            for b = 0, p.n - 1 do if bit(V.v.feito, p.pos + b) and q & (1 << b) == 0 then q = q | (1 << b); de = de or V.k end end
        end
        p.quer, p.de = q, de
    end
end

-- ===== fazer aqui o que outro ja fez =====
local LIGAR = "setGmFlag(System.Boolean, chainsaw.InteractTrigger, chainsaw.InteractActionArgs)"
local function tocar(g, chave) -- toca uma das animacoes do objeto pelo nome dela
    local s = g:get_field("_Portrayal") or g:get_field("_Portray")
    if s then s:call("call(System.String, chainsaw.InteractTrigger, chainsaw.InteractActionArgs)", chave, nil, nil) end
end
local function num_de(x) -- numero de item lido de uma lista do jogo
    if type(x) == "number" then return math.floor(x) end
    for _, c in ipairs({ "value__", "mValue", "m_value" }) do
        local ok, v = pcall(function() return x:get_field(c) end)
        if ok and type(v) == "number" then return math.floor(v) end
    end
end
local function ligar(g) if g:call("getGmFlag") ~= true then g:call(LIGAR, true, nil, nil) end end
local ALTAR_DE = { [0x200C054C] = 0x200C066F, [0x200C054D] = 0x200C066F }
-- o altar da igreja conta as estatuas prontas e toca a cena com a camera dele. Aqui a pessoa pode estar longe ou lutando: digo ao altar
-- que essa parte ja passou. Com as duas prontas ele mesmo solta a insignia, sem prender a camera
local function avisar_altar(p)
    local a = ALTAR_DE[p.cod] and contexto(ALTAR_DE[p.cod])
    if not a then return end
    local n = 1
    for cod in pairs(ALTAR_DE) do if cod ~= p.cod and POR_COD[cod].tem ~= 0 then n = n + 1 end end
    for i = 1, n do a:call("pushAttr(System.Int32, System.Byte)", i, 1) end
end
local FAZER = {}
-- v120: PROPRIA = cada um faz a sua (uma porta por onde se passa correndo e que trava atras: abre sozinha quando a pessoa chega, e marcada
-- como feita de longe ela nao abria mais para quem ainda nao tinha passado). A dos outros vai no pacote, mas aqui nao mexe em nada
function FAZER.LIGA(g, p, c)
    if p.classe == "chainsaw.GmHeadStatue" then -- qual cabeca aparece no pescoco
        for i = 1, 3 do
            local ok, id = pcall(function() return g:get_field("_Item" .. i) end)
            local t = ok and id and POR_N[(math.floor(tonumber(id) or 0) - ID0) // PASSO_ID]
            local foi = false
            for _, V in ipairs(visoes) do if t and bit(V.v.obt, t.i - 1) and not bit(V.v.tem, t.i - 1) then foi = true end end
            if foi and not (t.posta and t.posta ~= p.cod) then t.posta = p.cod; pcall(tocar, g, "Item" .. i); break end
        end
        avisar_altar(p)
    elseif p.classe == "chainsaw.GmPuzzleCrystalBall" then c:call("pushAttr(System.Int32, System.Byte)", 1, 1) end
    ligar(g)
    for _, k in ipairs(p.port or {}) do pcall(tocar, g, k) end
end
function FAZER.FSM(g) g:call("executeFSMAction", 10); g:call("executeFSMAction", 0) end -- 10 = a peca se mexe, 0 = fica feito (o que a animacao de quem abre chama)
-- v120: alcapao (cabana do Luis e sotao do celeiro). No jogo sao DUAS etapas: arrancar as tabuas (animacao "Use", registro 1) e levantar a
-- tampa (animacao "Open"; no fim dela, "Opened", o jogo tira o bloqueio do buraco). O 10 sozinho faz so a etapa que falta: sem as tabuas
-- arrancadas aqui, ele tirava as tabuas e o 0 ja marcava como aberto. A tampa ficava no lugar, e marcada como aberta ninguem abria de novo.
function FAZER.TABUAS(g, p, c)
    if atributo(c, 1) == 0 then g:call("executeFSMAction", 10); g:call("executeFSMAction", 1) end
    g:call("executeFSMAction", 10); g:call("executeFSMAction", 2); g:call("executeFSMAction", 0)
    p.conferir, p.conferi = os.clock() + 6, 0
end
-- v120: depois das animacoes, deixa as duas no fim, como o proprio jogo faz ao carregar um save com o alcapao aberto. Se uma delas parou no
-- meio (a pessoa se afastou, uma cena comecou), a tampa nao fica fechada
local function conferir(p, agora)
    if agora < p.conferir then return end
    p.conferir = nil
    local c, gm = contexto(p.cod)
    local g = c and atributo(c, 0) ~= 0 and objeto(gm, c, p.classe)
    local s = g and g:get_field("_Port")
    if not s then return end -- descarregou: ao carregar de novo o jogo ja monta aberto
    if s:call("hasPlaying") == true and p.conferi < 5 then p.conferi, p.conferir = p.conferi + 1, agora + 2; return end
    s:call("makeFinish", "Use"); s:call("makeFinish", "Open")
    L(string.format("%s %X: conferido, aberto", p.classe:sub(10), p.cod))
end
function FAZER.SUBE(g) g:call("executeFSMAction", 10); g:call("executeFSMAction", 1) end
function FAZER.USA(g) g:call("setUsed") end
function FAZER.MANIVELA(g, p, c)
    if p.poe and atributo(c, 1) == 0 then g:call("putHandle", true) end
    g:call("setForceProcessMax")
end
function FAZER.VARIOS(g, p, c, falta)
    local l = g:get_field("_Items")
    for i, id in ipairs(l and l:get_elements() or {}) do
        id = num_de(id)
        if falta & (1 << (i - 1)) ~= 0 then g:call("setDone", id) end
    end
end
function FAZER.ROTINA(g, p)
    ligar(g)
    if p.classe == "chainsaw.GmPuzzleStainedGlass" then g:set_field("_CurrentRoutine", p.rot) else g:call("set_Routine", p.rot) end
    for _, k in ipairs(p.port or {}) do pcall(tocar, g, k) end
end
function FAZER.CHAMA(g, p) if p.classe == "chainsaw.GmClosingBoardLock" then g:call(p.met, true) else g:call(p.met) end end
function FAZER.ESPADA(g) g:call("set_CurrentItem", g:call("get_CorrectItem")); g:call("saveData"); ligar(g) end
function FAZER.CARTAO(g) ligar(g); g:call("setPowerOnPanel", 3) end
function FAZER.GRAVA(g) g:set_field("_Rno", 7) end -- 7 = "deu certo": o aparelho mostra e solta o cartao novo sozinho
function FAZER.PAREDE(g) ligar(g); g:call("setDisplayAfter", true); g:set_field("_Rno", 5) end -- ja explodida, sem a explosao perto de mim
function FAZER.PORTAO(g) g:call("AllLeverUnLock"); g:call("AllShutterKeepOpen", true); ligar(g) end
function FAZER.EMPURRA(g)
    ligar(g)
    g:call("setGmMotion", sdk.find_type_definition("chainsaw.GmPushMove"):get_field("MotMoved"):get_data(nil))
    g:call("moveEffectorShape", g:get_field("_Move"))
end
function FAZER.ALTAR(g, p, c)
    c:call("pushAttr(System.Int32, System.Byte)", 1, 1); c:call("pushAttr(System.Int32, System.Byte)", 2, 1)
    ligar(g); g:call("set_Routine", 4)
end
function FAZER.PORTA(g) g:call("setOpen(chainsaw.GmGateBase.DoorSide, System.Boolean)", 0, true) end
function FAZER.CUBO(g) ligar(g); g:call("changeCubePhase", 3) end
-- sem o objeto carregado: o registro dele (o jogo monta ja pronto quando carregar)
local function no_registro(c, p, falta)
    avisar_altar(p)
    if p.modo == "VARIOS" then c:call("pushAttr(System.Int32, System.Byte)", 0, atributo(c, 0) | falta)
    else c:call("setGmFlag", true) end
    if p.poe or p.modo == "ALTAR" or p.classe == "chainsaw.GmPuzzleCrystalBall" or p.classe == "chainsaw.GmFloorBoard" then c:call("pushAttr(System.Int32, System.Byte)", 1, 1) end
    if p.modo == "ALTAR" then c:call("pushAttr(System.Int32, System.Byte)", 2, 1) end
end
local function carregado(cod)
    local c, gm = contexto(cod)
    return c ~= nil and gm:call("findGimmick(chainsaw.ContextID)", c:call("get_ID")) ~= nil
end
local function estado(p, c)
    if p.modo == "BARCO" then return marca_aqui[p.marcas[1]] and 1 or 0 end
    local a = c and atributo(c, 0) or 0
    if p.modo == "VARIOS" then return a & ((1 << p.n) - 1) end
    if p.modo == "PORTA" then -- a porta pode ser fechada de novo; destrancada ela continua. Chave que ja tive e nao tenho mais = usada nela
        if a ~= 0 or p.tem == 1 then return 1 end
        for n in pairs(p.itens) do if POR_N[n].pego and POR_N[n].tem == 0 then return 1 end end
        return 0
    end
    return a ~= 0 and 1 or 0
end
local function rotulo(p) return p.classe:sub(10) .. string.format(" %X", p.cod) end
-- v121: estou usando este objeto agora? O jogo prende a pessoa no puzzle e o puzzle nela, e so solta quando ela sai ou resolve. Marcado como
-- pronto pelo mod com alguem dentro (o das luzes da igreja), o puzzle parava de ler os botoes e a pessoa ficava presa ali para sempre
local function numero(id) return math.floor(tonumber(id:call("get_Code")) or -1) & 0xFFFFFFFF end
local function preso_a(c, cod)
    local o = c:call("get_OccupiedInfo")
    if not o or (tonumber(o:call("get_LockBit")) or 0) == 0 then return false end
    for i = 0, 3 do if math.floor(tonumber(o:call("getUser", i)) or 0) & 0xFFFFFFFF == cod then return true end end
    return false
end
local function ocupo(c)
    local ok, v = pcall(function()
        local eu = jogador()
        return eu ~= nil and (preso_a(c, numero(eu:call("get_ID"))) or preso_a(eu, numero(c:call("get_ID"))))
    end)
    return ok and v == true
end
function coop_historia_ocupo(cod) -- para o coop_partilha.lua
    local ok, v = pcall(function() local c = contexto(cod); return c ~= nil and ocupo(c) end)
    return ok and v == true
end
-- rede de seguranca: se mesmo assim o mod terminou o puzzle no instante em que eu entrava, solta do jeito do jogo (os dois lados)
local PUZZLE = {}
for _, n in ipairs({ "GmPuzzleStainedGlass", "GmPuzzleCrystalBall", "GmPuzzleBooks", "GmPuzzleChair2Control", "GmStonePiecePuzzle", "GmHeptaPuzzle", "GmUnlockPuzzle" }) do PUZZLE["chainsaw." .. n] = true end
local function soltar(p, agora)
    local c = contexto(p.cod)
    if not c or atributo(c, 0) == 0 or not ocupo(c) then p.preso = nil; return end
    p.preso = p.preso or agora
    if agora - p.preso < 6 then return end
    p.preso = nil
    local om, eu, ele = gerente("OccupiedMediator"), jogador():call("get_ID"), c:call("get_ID")
    om:call("requestUnlock(chainsaw.ContextID, chainsaw.ContextID)", eu, ele)
    om:call("requestUnlock(chainsaw.ContextID, chainsaw.ContextID)", ele, eu)
    L(rotulo(p) .. ": ja estava pronto e eu continuava preso nele: soltei")
end
-- os pedacos de itens usados nesta peca que ja nao fazem falta, e o aviso do que ainda serve
local terminou -- mais abaixo
local function fazer(p)
    local c, gm = contexto(p.cod)
    if not c then return end
    p.tem = estado(p, c)
    local falta = p.quer & ~p.tem
    if falta == 0 or p.modo == "BARCO" or p.modo == "PROPRIA" then return end
    local agora = os.clock()
    if agora < (p.prox or 0) then return end
    p.prox = agora + 3
    local g, tem_obj = objeto(gm, c, p.classe)
    if not g and tem_obj then return end -- esta acabando de carregar
    if not g then
        local precisa = false
        for _, d in ipairs(p.dep or {}) do if carregado(d) then precisa = true; break end end
        if not precisa then return end
    end
    if g and ocupo(c) then -- v121: estou nele agora. Espero eu sair (ou resolver o meu)
        p.prox = agora + 0.5
        if not p.espero then p.espero = true; L(rotulo(p) .. ": o P" .. tostring(p.de) .. " ja fez, mas eu estou usando: espero eu sair") end
        return
    end
    p.espero = nil
    p.vezes = (p.vezes or 0) + 1
    if p.vezes > 6 then p.prox = agora + 60 end
    aplicando = true
    local ok, e = true, nil
    if g and p.vezes <= 2 then ok, e = pcall(FAZER[p.modo], g, p, c, falta) end
    if g and p.vezes > 1 and p.modo ~= "VARIOS" and p.modo ~= "PORTA" then -- o caminho da animacao nao marcou em 3 s: marca direto
        local ok2, e2 = pcall(ligar, g)
        if not ok2 then ok, e = false, e2 end
    end
    if not g or p.vezes > 2 then
        local ok2, e2 = pcall(no_registro, c, p, falta)
        if not ok2 then ok, e = false, e2 end
    end
    aplicando = false
    p.fiz_em = agora
    L(string.format("%s: feito aqui, veio do P%s (%s, vez %d)", rotulo(p), tostring(p.de), g and "carregado" or "registro", p.vezes))
    if not ok then error(rotulo(p) .. ": " .. tostring(e)) end
end

-- ===== alavancas de vai e volta: vale a ultima mexida =====
local T, T_COD = {}, {}
for i, x in ipairs(TROCAS) do T[i] = { i = i, cod = x[1], classe = "chainsaw." .. x[2], v = nil, n = 0 }; T_COD[x[1]] = T[i] end
local function em_minhas_maos(g)
    local ok, r = pcall(function()
        local u, eu = g:get_field("_User"), jogador()
        return u ~= nil and eu ~= nil and u:call("get_Code") == eu:call("get_ID"):call("get_Code")
    end)
    return ok and r == true
end
local function trocas(agora)
    for _, t in ipairs(T) do
        local c, gm = contexto(t.cod)
        if c then
            local v = atributo(c, 0) ~= 0 and 1 or 0
            if t.v == nil then t.v = v
            elseif v ~= t.v and agora >= (t.calma or 0) then t.v, t.n, t.eu = v, t.n + 1, true end -- mexi aqui
            -- a mexida mais nova entre os outros
            local m = nil
            for _, V in ipairs(visoes) do
                if V.v.cap == cap then
                    local n = tonumber(V.v.troca:match(string.format("%%f[%%d]%d=(%%d+)", t.i)) or nil)
                    if n and n // 2 > t.n and (not m or n // 2 > m // 2) then m = n end
                end
            end
            if m then
                local quer = m % 2
                if quer == v then t.v, t.n = v, m // 2
                elseif agora >= (t.prox or 0) then
                    t.prox = agora + 3
                    local g = objeto(gm, c, t.classe)
                    if g and not (quer == 0 and em_minhas_maos(g)) then
                        aplicando = true
                        local ok, e = pcall(function()
                            if t.classe == "chainsaw.GmSwitchLever" then g:call("executeFSMAction", quer == 1 and 10 or 11); g:call("executeFSMAction", quer)
                            else g:call(LIGAR, quer == 1, nil, nil) end
                        end)
                        aplicando = false
                        t.v, t.n, t.calma = quer, m // 2, agora + 1
                        L(string.format("alavanca %X: agora %d", t.cod, quer))
                        if not ok then error(e) end
                    end
                end
            end
        end
    end
end
-- a alavanca que passa a energia de uma sala para outra: repete aqui o que a animacao de quem puxou chamou
pcall(function()
    sdk.hook(sdk.find_type_definition("chainsaw.GmPowerSwitchingLever"):get_method("executeFSMAction"), function(args)
        if aplicando or pausado or not op.ligado then return end
        pcall(function()
            local g = sdk.to_managed_object(args[2])
            local cod = math.floor(g:call("get_ID"):call("get_Code")) & 0xFFFFFFFF
            local t = T_COD[cod]
            if t then t.calma = nil end
            if coop_evento_mandar then coop_evento_mandar("hf", cod, sdk.to_int64(args[3]) & 0xFF) end
        end)
    end, function(r) return r end)
end)
coop_evento_ao = coop_evento_ao or {}
coop_evento_ao.hf = function(cod, a)
    if type(cod) ~= "number" or type(a) ~= "number" or not T_COD[cod] or not op.ligado then return end
    tentar("energia", function()
        local c, gm = contexto(cod)
        local g = c and objeto(gm, c, T_COD[cod].classe)
        if not g then return end
        T_COD[cod].calma, T_COD[cod].prox = os.clock() + 4, os.clock() + 4
        aplicando = true
        local ok, e = pcall(function() g:call("executeFSMAction", a) end)
        aplicando = false
        if not ok then error(e) end
    end)
end

-- ===== itens =====
local function mochila()
    local inv = gerente("InventoryManager")
    local tab = inv and inv:get_field("_ControllerTable")
    if not tab then return nil end
    local en = tab:call("get_Values"):call("GetEnumerator")
    while en:call("MoveNext") do
        local c = en:call("get_Current")
        if c and c:get_type_definition():get_full_name() == "chainsaw.KeyItemInventoryController" then return c, inv end
    end
end
local UM_LUGAR = { [519] = true, [520] = true, [552] = true } -- servem em mais de um lugar, mas sao usadas uma vez so
local function usado_em(u, t) -- 1 = esta peca ja levou o item (ou a porta ja foi aberta com ele)
    local p = u.p
    if p.modo ~= "VARIOS" then return p.tem ~= 0, p.quer ~= 0 end
    local c, gm = contexto(p.cod)
    if p.ordem == nil and c then
        local g = objeto(gm, c, p.classe)
        local l = g and g:get_field("_Items")
        if l then
            p.ordem = {}
            for i, id in ipairs(l:get_elements()) do
                id = num_de(id)
                if id then p.ordem[id] = i - 1 end
            end
        end
    end
    local b = p.n == 1 and 0 or p.ordem and p.ordem[t.id]
    if b then return p.tem & (1 << b) ~= 0, p.quer & (1 << b) ~= 0 end
    local tudo = (1 << p.n) - 1
    return p.tem == tudo, p.quer == tudo
end
local function contar_usos(t) -- feitos, total, falta algum que ninguem fez
    local f, n, falta, gasto, gasta_tudo = 0, #t.usos, false, false, #t.usos > 0
    for _, u in ipairs(t.usos) do
        local aqui, la = usado_em(u, t)
        if aqui then f = f + 1 end
        if not aqui and not la then falta = true end
        if not u.volta then
            if aqui then gasto = true else gasta_tudo = false end
        end
    end
    return f, n, falta, gasto, gasta_tudo
end
local function texto_uso(t) -- a situacao do item em palavras: para o F10 e para o aviso
    if t.n == PEQUENA then
        local g, f = 0, 0
        for _, x in ipairs(LUG) do if x.vazio then g = g + 1 end end
        for _, u in ipairs(t.usos) do if u.p.tem ~= 0 then f = f + 1 end end
        if f >= #t.usos then return TR("todas as gavetas abertas, item não mais necessário", "every drawer is open, item no longer needed"), true end
        return string.format(TR("%d na mochila, %d de %d gavetas abertas", "%d on you, %d of %d drawers opened"), t.tem, f, #t.usos), false
    end
    local f, n, _, _, tudo = contar_usos(t)
    if n == 0 then return TR("usada na cena da história", "used in its story scene"), false end
    -- um item que some ao usar e tem mais de um lugar possivel (as cabecas da igreja) acaba quando sai da mochila
    if UM_LUGAR[t.n] then f, n = t.tem == 0 and t.obt and f > 0 and 1 or 0, 1 end
    if f >= n or t.tem == 0 and f > 0 and not t.volta then return TR("item não mais necessário", "item no longer needed"), true end
    return string.format(TR("usado %d de %d", "used %d of %d"), f, n), false
end
local function nome_item(t) return TR(t.pt, t.en) end
-- v119: este item ja nao faz falta AQUI? So olho o que esta no save (pecas feitas, capitulo, o que o jogo deixa vender): assim vale tambem
-- depois de carregar um save, voltar ou entrar depois. So conta como vendido o que eu ja tive nesta campanha
local function vendavel(t)
    if not t.vende then return false end
    local ok, v = pcall(function() return gerente("ItemManager"):call("isSellable(chainsaw.ItemID)", t.id) == true end)
    return ok and v
end
local function sem_uso(t)
    if t.ate and cap >= t.ate then return true end
    if feito_em["v" .. t.n] and vendavel(t) then return true end
    local f, n = contar_usos(t)
    if n == 0 then return false end
    if t.n == 519 or t.n == 520 then return POR_COD[0x200C066F].tem ~= 0 end -- as cabecas da igreja: o altar ja abriu
    if t.n == 552 then return f > 0 end
    return f >= n
end
local desde_item = {}
-- ja obtido NESTA campanha. A marca "ja pego" do jogo nao serve: num jogo novo+ ela continua ligada para as chaves da campanha anterior.
-- Vale: esta na mochila, ja foi usado numa peca, a marca da historia que liga ao pegar, ou o lugar dele no chao ja vazio
local function obtido(t, chao)
    if t.tem > 0 then t.visto = true end
    if t.visto then return true end
    if t.marcas then return marca_aqui[t.marcas[1]] == true end
    for _, cod in ipairs(t.chao or t.n == PEQUENA and LUGARES or {}) do
        local s = chao and chao:call("ContainsKey", cod) == true and chao:call("get_Item", cod):get_field("_SaveCur")
        if s and (s:get_field("Count") or 0) <= 0 then return true end
    end
    return false
end
local function itens(agora)
    local c, inv = mochila()
    if not c then return end
    local dm = gerente("DropItemManager")
    local chao = dm and dm:get_field("_DropItemContext")
    if chao then
        for _, x in ipairs(LUG) do
            local ctx = chao:call("ContainsKey", x.cod) == true and chao:call("get_Item", x.cod) or nil
            local s = ctx and ctx:get_field("_SaveCur")
            x.existe = s ~= nil
            x.vazio = s ~= nil and (s:get_field("Count") or 0) <= 0
        end
    end
    for _, t in ipairs(IT) do
        t.tem = math.floor(c:call("getItemCountSum(chainsaw.ItemID)", t.id) or 0)
        t.pego = obtido(t, chao)
        t.obt = t.pego
        for _, u in ipairs(t.usos) do if u.p.modo ~= "PORTA" and usado_em(u, t) then t.obt = true end end -- ja usado aqui (por mim ou pelo mod)
        anotar_cap("i" .. t.n, t.obt)
        if t.vende then -- v119: saiu da mochila e o jogo deixava vender: foi vendida, ou ja nao serve
            if t.tem > 0 then t.tinha = true
            elseif t.tinha then t.tinha = nil; if vendavel(t) then anotar_cap("v" .. t.n, true) end end
        end
        t.fora = sem_uso(t)
        t.pedir, t.gasta = false, false
    end
    if not coop_itens_ligado or coop_itens_ligado() ~= true or not op.ligado then return end
    for _, t in ipairs(IT) do
        local pedir, gastar = false, false
        if t.n == PEQUENA then
            for i, x in ipairs(LUG) do
                if x.existe and not x.vazio then
                    for _, V in ipairs(visoes) do
                        if bit(V.v.lug, i - 1) and agora >= (x.prox or 0) then x.prox = agora + 5; if coop_itens_lugar then coop_itens_lugar(string.format("%X", x.cod), t.id) end; break end
                    end
                end
            end
            -- na mochila tem de ficar: as que peguei menos as gavetas abertas
            local g, f = 0, 0
            for _, x in ipairs(LUG) do if x.vazio then g = g + 1 end end
            for _, u in ipairs(t.usos) do if u.p.tem ~= 0 then f = f + 1 end end
            gastar = t.tem > math.max(0, g - f)
        else
            local f, n, falta, gasto, gasta_tudo = contar_usos(t)
            if not t.pego and not t.forma and not t.fora then -- o outro ainda tem, ou ja usou a dele e falta um lugar que ninguem fez
                for _, V in ipairs(visoes) do
                    if bit(V.v.tem, t.i - 1) or bit(V.v.obt, t.i - 1) and (falta or n == 0) and not UM_LUGAR[t.n] then pedir = true; t.de = V.k end
                end
            end
            if t.tem > 0 and gasto then
                gastar = gasta_tudo
                -- usado numa das pecas, e quem usou ja nao tem: a minha copia tambem foi usada (o que ainda pode ser usado de novo volta para os dois)
                for _, V in ipairs(visoes) do if not t.forma and bit(V.v.obt, t.i - 1) and not bit(V.v.tem, t.i - 1) then gastar = true end end
                if vendavel(t) then gastar = false end -- v119: esta se vende
            elseif t.tem > 0 and not t.vende and not t.forma and n > 0 and f >= n then -- v119: tudo feito aqui, e o jogo ja tirou a de alguem
                for _, V in ipairs(visoes) do if bit(V.v.obt, t.i - 1) and not bit(V.v.tem, t.i - 1) then gastar = true end end
            end
            if t.tem > 0 and t.ate and cap >= t.ate then gastar = true end -- v119: ficou presa de uma regiao que ja passou
        end
        -- so depois de 2,5 s seguidos: no instante em que alguem usa, o item sai da mochila um pouco antes de a peca ficar pronta
        t.pedir, t.gasta = pedir, gastar -- v119: coop_itens.lua confere de novo na hora de por ou tirar
        local ch = pedir and "p" or gastar and "g" or nil
        local d = desde_item[t.n]
        if not ch then desde_item[t.n] = nil
        elseif not d or d.ch ~= ch then desde_item[t.n] = { ch = ch, em = agora }
        elseif agora - d.em > 2.5 and agora >= (d.prox or 0) then
            d.prox = agora + 6
            if ch == "p" and coop_itens_pedir then coop_itens_pedir(t.id, t.pt, t.de)
            elseif ch == "g" and coop_itens_gastar then coop_itens_gastar(t.id, true) end
        end
    end
end
-- aviso quando um item termina de servir (por mim ou por outro)
terminou = function()
    for _, t in ipairs(IT) do
        if t.obt and t.n ~= PEQUENA and not t.forma then
            local f, n = contar_usos(t)
            local _, acabou = texto_uso(t)
            if t.f_antes then
                if acabou and not t.acabou then avisar(nome_item(t) .. ": " .. TR("item não mais necessário", "item no longer needed"))
                elseif f > t.f_antes and not acabou and not UM_LUGAR[t.n] then avisar(string.format(TR("%s: usado %d de %d", "%s: used %d of %d"), nome_item(t), f, n)) end
            end
            t.f_antes, t.acabou = f, acabou
        else t.f_antes, t.acabou = nil, nil end
    end
end

-- ===== marcas da historia =====
-- As pecas e os itens ligam as marcas deles sozinhos. Falta quando a peca foi marcada so no registro, e no item que chegou pela mochila
-- (no jogo a marca liga ao pegar do chao; sem ela, a campanha de quem recebeu parava). So liga a marca que o outro ja tem ligada.
local function marcas(agora)
    fm_vez = gerente("ScenarioFlagManager")
    local ok, e = pcall(function()
        for _ = 1, 4 do
            vez_marca = vez_marca % #MARCAS + 1
            marca_aqui[vez_marca] = ver_marca(vez_marca)
        end
    end)
    fm_vez = nil
    if not ok then error(e, 0) end
end
local pedidas = {}
local function completar(lista, pronto, x, agora, nome)
    if not lista then return end
    if not pronto then x.pronto_em = nil; return end
    x.pronto_em = x.pronto_em or agora
    if agora - x.pronto_em < 5 then return end
    for _, m in ipairs(lista) do
        if marca_aqui[m] == false and (not pedidas[m] or agora - pedidas[m] > 30) then
            for _, V in ipairs(visoes) do
                if bit(V.v.marca, m - 1) then
                    pedidas[m] = agora
                    por_marca(m)
                    L("marca " .. MARCAS[m]:sub(1, 8) .. " de " .. nome .. ": liguei (o P" .. V.k .. " ja tem)")
                    break
                end
            end
        end
    end
end

-- ===== o que vai no pacote =====
local meu, atras = nil, nil
local function montar(limite) -- limite = nil: tudo; senao, so o que ficou pronto ate esse capitulo
    local vale = function(ch) return limite == nil or (feito_em[ch] or 99999) <= limite end
    local bits, marca = {}, {}
    for _, p in ipairs(P) do
        for b = 0, p.n - 1 do bits[p.pos + b] = p.tem & (1 << b) ~= 0 and vale(string.format("%X.%d", p.cod, b)) end
        if p.tem ~= 0 and vale(string.format("%X.0", p.cod)) then for _, m in ipairs(p.marcas or {}) do marca[m] = true end end
    end
    for _, t in ipairs(IT) do if t.obt and vale("i" .. t.n) then for _, m in ipairs(t.marcas or {}) do marca[m] = true end end end
    local tr = {}
    if limite == nil then for _, t in ipairs(T) do if t.n > 0 then tr[#tr + 1] = t.i .. "=" .. (t.n * 2 + t.v) end end end
    return table.concat({ VERS, limite or cap, texto(N_BITS, function(k) return bits[k] end), texto(#MARCAS, function(k) return marca[k + 1] and marca_aqui[k + 1] end),
        texto(#IT, function(k) return IT[k + 1].obt and vale("i" .. IT[k + 1].n) end), texto(#IT, function(k) return IT[k + 1].tem > 0 and vale("i" .. IT[k + 1].n) end),
        texto(#LUG, function(k) return LUG[k + 1].vazio and vale("l" .. (k + 1)) end), table.concat(tr, ",") }, ":")
end
local function escrever()
    meu, atras = montar(nil), nil
    local caps = {}
    for _, J in ipairs(outros(3)) do
        local v = type(J.r.hs) == "string" and tonumber(J.r.hs:match("^%d+:(%d+)"))
        if v and v < cap then caps[v] = true end
    end
    for v in pairs(caps) do atras = atras or {}; atras[#atras + 1] = montar(v) end
end
coop_extras = coop_extras or {}
coop_extras.hs = function() return not pausado and op.ligado and meu or nil end
coop_extras.ho = function() return not pausado and op.ligado and meu and atras or nil end

-- ===== o quadro a quadro =====
local em_jogo_desde, vez, volta_cheia, quadro = nil, 0, false, 0
local contei_pecas = nil
local function em_cena()
    local ok, v = pcall(function() return gerente("GuiManager"):call("get_IsPlayingEvent") == true end)
    return ok and v
end
local function ocupado(ctx) -- no meio de uma animacao (abrindo uma porta, usando um item): nada muda em volta agora
    local ok, v = pcall(function() return ((not coop_ctx_inteiro or coop_ctx_inteiro(ctx)) and ctx:call("get_IsEventLocked") == true) or ctx:call("get_IsJacked") == true end)
    return ok and v
end
local function parar() em_jogo_desde, meu, atras, volta_cheia, vez = nil, nil, nil, false, 0 end
local function passo()
    quadro = quadro + 1
    if pausado then return end
    local ctx = jogador()
    if not ctx or (coop_leon_pronto and not coop_leon_pronto(ctx)) then return parar() end
    local agora = os.clock()
    em_jogo_desde = em_jogo_desde or agora
    if agora - em_jogo_desde < 3 then return end
    if quadro % 30 == 1 or not partida then
        local g = ver_capitulo()
        if not cap or not g then return parar() end
        if g ~= partida then carregar_partida(g) end
    end
    if not cap then return end
    tentar("marcas", marcas, agora)
    -- as pecas, um pouco por quadro: a volta inteira leva meio segundo
    gm_vez = nil
    pcall(function()
        local gm = gerente("GimmickManager")
        local col = gm and gm:get_field("_Context")
        if col then gm_vez = { gm, col } end
    end)
    for _ = 1, 8 do
        vez = vez + 1
        if vez > #P then vez = 1; volta_cheia = true end
        local p = P[vez]
        tentar("ver " .. rotulo(p), function()
            local c = contexto(p.cod)
            p.tem = estado(p, c)
            if volta_cheia and p.vi and p.tem & ~p.vi ~= 0 and not (p.fiz_em and agora - p.fiz_em < 30) then L(rotulo(p) .. ": feito por mim") end
            p.vi = p.tem
            for b = 0, p.n - 1 do anotar_cap(string.format("%X.%d", p.cod, b), p.tem & (1 << b) ~= 0) end
        end)
        if p.tem & p.quer == p.quer then p.vezes = nil end
    end
    gm_vez = nil
    if not volta_cheia then return end
    if contei_pecas ~= partida then
        contei_pecas = partida
        tentar("contar pecas", function()
            local achei, feitas = 0, 0
            for _, p in ipairs(P) do if contexto(p.cod) then achei = achei + 1 end; if p.tem ~= 0 then feitas = feitas + 1 end end
            L("capitulo " .. tostring(cap) .. ": " .. achei .. " de " .. #P .. " pecas achadas no jogo, " .. feitas .. " ja feitas")
        end)
    end
    local parte = quadro % 15
    if parte == 0 then tentar("recolher", recolher)
    elseif parte == 5 then
        tentar("itens", itens, agora)
        for i, x in ipairs(LUG) do anotar_cap("l" .. i, x.vazio) end
        tentar("fim dos usos", terminou)
    elseif parte == 8 then tentar("escrever", escrever); gravar() end
    if not op.ligado or em_cena() or ocupado(ctx) then return end
    if parte == 10 then tentar("alavancas", trocas, agora) end
    -- faz o que falta, no maximo uma peca por quadro. O altar da igreja antes das estatuas: assim ele recebe o resultado e nao toca a cena aqui
    if parte % 3 == 1 then
        local a = nil
        for _, p in ipairs(P) do
            if p.quer & ~p.tem ~= 0 and agora >= (p.prox or 0) and p.modo ~= "BARCO" and p.modo ~= "PROPRIA" and (not a or p.modo == "ALTAR") then a = p; if p.modo == "ALTAR" then break end end
        end
        if a then tentar("fazer", fazer, a) end
    end
    if parte == 14 then
        for _, p in ipairs(P) do
            if p.conferir then tentar("conferir " .. rotulo(p), conferir, p, agora) end
            if p.fiz_em and agora - p.fiz_em < 60 and PUZZLE[p.classe] then tentar("soltar " .. rotulo(p), soltar, p, agora) end
        end
    end
    if parte == 12 then
        for _, p in ipairs(P) do if p.modo ~= "BARCO" then tentar("completar", completar, p.marcas, p.quer ~= 0 and p.tem & p.quer == p.quer, p, agora, rotulo(p)) end end
        for _, t in ipairs(IT) do tentar("completar", completar, t.marcas, (t.pego or t.acabou) and not t.forma, t, agora, t.pt) end
    end
end
re.on_pre_application_entry("UpdateBehavior", passo)

-- um aviso antigo (evento) sobre uma peca desta lista: aqui quem manda e o estado
function coop_historia_tem(cod) return MINHA[cod] or op.ligado and not pausado and (POR_COD[cod] ~= nil or T_COD[cod] ~= nil) end
function coop_historia_item(id) local t = POR_N[(id - ID0) // PASSO_ID]; return t ~= nil and (id - ID0) % PASSO_ID == 0 and (t.forma == "ashley" or op.ligado and not pausado) end
-- v119: entre entrar na fila e chegar a vez, a pessoa pode ter pego, usado e vendido a dela
function coop_historia_quer(id) local t = POR_N[(id - ID0) // PASSO_ID]; return t ~= nil and t.pedir == true end
function coop_historia_tenho(n) return POR_N[n] ~= nil and POR_N[n].tem > 0 end -- v121: esta na minha mochila agora
function coop_historia_gasta(id) local t = POR_N[(id - ID0) // PASSO_ID]; return t ~= nil and t.gasta == true end
function coop_historia_recebido(id) local t = POR_N[(id - ID0) // PASSO_ID]; if t then avisar(TR("Recebido: ", "Received: ") .. nome_item(t)) end end

coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function()
    parar()
    contei_pecas = nil
    lidos, visoes, marca_aqui, pedidas, desde_item, avisos, vez_marca = {}, {}, {}, {}, {}, {}, 0
    for _, p in ipairs(P) do p.tem, p.quer, p.vezes, p.prox, p.pronto_em, p.ordem, p.conferir, p.vi, p.fiz_em, p.espero, p.preso = 0, 0, nil, nil, nil, nil, nil, nil, nil, nil, nil end
    for _, t in ipairs(IT) do t.obt, t.pego, t.tem, t.f_antes, t.acabou, t.pronto_em, t.posta, t.visto, t.tinha, t.pedir, t.gasta, t.fora = false, false, 0, nil, nil, nil, nil, nil, nil, nil, nil, nil end
    for _, x in ipairs(LUG) do x.vazio, x.existe, x.prox = false, nil, nil end
    if not coop_reset_manual then for _, t in ipairs(T) do t.v, t.n, t.calma, t.prox = nil, 0, nil, nil end; partida = nil end
    if coop_reset_manual then erros, pausado = 0, false end
end

-- v116: a lista fica numa janelinha por cima do menu: primeiro o que ainda serve
local MENU
local function lista_de_itens()
    local U, ainda, fim = MENU, {}, {}
    for _, t in ipairs(IT) do
        if t.obt then
            local s, acabou = texto_uso(t)
            local l = acabou and fim or ainda
            l[#l + 1] = nome_item(t) .. ": " .. s
        end
    end
    if avisos[1] then
        U.info(TR("Últimos avisos", "Latest notices"), U.TEXTO)
        for _, a in ipairs(avisos) do U.info("- " .. a, U.FRACO) end
    end
    if ainda[1] then U.info(TR("Ainda servem", "Still useful"), U.VERDE) end
    for _, s in ipairs(ainda) do U.info(s, U.TEXTO) end
    if fim[1] then U.info(TR("Já usados", "Already used"), U.VERDE) end
    for _, s in ipairs(fim) do U.info(s, U.FRACO) end
    if U.botoes({ { "hist_ok", TR("Pronto", "Done") } }, 1, 34) then U.popup(nil) end
end
function coop_historia_menu(U)
    MENU = U
    U.cartao("jog_historia", TR("Chaves e portas da história", "Story keys and doors"), function()
        local m, v = U.chave("hist_on", TR("Iguais para todos", "The same for everyone"),
            TR("Chaves, portas, alavancas e enigmas que um resolver valem no jogo dos outros.", "Keys, doors, levers and puzzles one of you solves count in the others' games."), op.ligado)
        if m then op.ligado = v; pcall(json.dump_file, "coop/historia_opcoes.json", op) end
        if pausado then U.info(TR("Parou nesta sessão por causa de um erro. Reinicie o jogo.", "Stopped for this session because of an error. Restart the game."), U.VERMELHO); return end
        local tenho = 0
        for _, t in ipairs(IT) do
            if t.obt then
                tenho = tenho + 1
            end
        end
        if tenho == 0 then U.info(TR("Nenhum item de história ainda.", "No story items yet."), U.FRACO); return end
        if U.botoes({ { "hist_ver", TR("Ver itens da história", "See story items") .. " (" .. tenho .. ")" } }, 1, 32) then U.popup(TR("Itens da história", "Story items"), lista_de_itens) end
    end)
end
function coop_historia_estado() return { P = P, IT = IT, LUG = LUG, T = T, cap = cap, meu = meu, atras = atras, linhas = linhas, erros = erros, pausado = pausado, avisos = avisos, feito_em = feito_em, visoes = visoes, op = op } end
L("script carregado: " .. #P .. " pecas, " .. #IT .. " itens")
