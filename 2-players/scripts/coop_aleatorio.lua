-- RE4 Coop: inimigos aleatorios num jogo novo (opcao de quem hospeda, desligada de fabrica).
-- O host sorteia UM numero (semente) quando comeca o jogo novo e ele vai no pacote (campo al). Cada inimigo sai de uma
-- conta com a semente + o numero do nascedouro (ContextID), igual nos dois PCs, entao nenhuma lista precisa ser mandada.
-- Trocar = por no mesmo objeto da cena o componente de nascer do outro tipo (ex.: Ch1c0z1SpawnParam), com o MESMO
-- ContextID, antes de o inimigo nascer. O resto do co-op (vida, acoes, mortes) continua achando o mesmo numero.
-- So inimigos comuns e minichefes, nas duas direcoes. Chefes e animais ficam como no jogo. Em cada lugar: 2 tipos de gente,
-- 2 de bicho e 3 minichefes. v89: a campanha inteira entra (lida dos arquivos do jogo, 139 areas): a praca da vila (que usa um
-- CharacterSpawnPointController), quem avisa a historia ao morrer (o aviso vai junto) e os minichefes do proprio jogo. Ficam
-- v106: conta nova (6) nos jogos novos: cerca do dobro de minichefes, sorteados por pedaco do mapa e nao mais por regiao inteira; o Verdugo e o
-- iron maiden entram no sorteio em todo o jogo; mais cachorro e novistador; e o minichefe que saiu no lugar de um comum deixa um premio.
-- normais so os da tabela FICA: quem faz uma cena, anda com uma parasita presa, esta no teto, ou leva um item da historia.
-- A semente fica presa a campanha (CampaignUniqueGuid, que vai no save) em coop/aleatorio.json: saves antigos nao mudam.
--
-- Tabela de nascedouros, aparencias e armas tirada do BioRand for RE4R (github.com/biorand/re4r):
-- MIT License. Copyright (c) 2024 Ted John
-- Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
-- documentation files (the "Software"), to deal in the Software without restriction, including without limitation the
-- rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit
-- persons to whom the Software is furnished to do so, subject to the following conditions: The above copyright notice
-- and this permission notice shall be included in all copies or substantial portions of the Software. THE SOFTWARE IS
-- PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
-- MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
-- HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
-- ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
local VERSAO = 6 -- muda quando a conta do sorteio mudar: os dois precisam ter a mesma. Num jogo ja comecado, quem o save guarda continua do tipo guardado
local ARQ, COPIA = "coop/aleatorio.json", "coop/aleatorio_copia.json"
local function TR(pt, en) return coop_tr and coop_tr(pt, en) or pt end

-- cada nascedouro da campanha (1335), pelo comeco do guid (6 letras). TABELA: grupo do inimigo que esta la _ classes que podem
-- entrar no lugar. Onde o jogo usa um campo que so gente tem (ver o Leon, subir a escada, acender um aviso), so entra gente;
-- quem avisa a historia ao morrer nao vira A, P nem I; onde ela espera quase todos morrerem, nao vira P nem I. FICA: os que continuam como no jogo, e por que.
local TABELA = {
    V_VWZYXSTUNABHKGJRMDLPI = "ccd952afc353",
    V_VWZYXSTUNBHKGJRMDL = "520610",
    V_VWZYXSTUHKG = "7627dded0cf0444f5d4a59a266c6e4878271f078d7bb8793bb1e5c75a6857a5c62cba7d4cf0a0447a9c93c07560ed74b6bf6781034c363af989cce7cee20a02cac26c50d4bbbd85d57a10b205c1b9ba72067b00877c7bc45a30226f0c04f094028e02b03625e2a93f2363a7030d11b7356b10657cd17544397db2622dbb065ac5aa07fbce39e4ddb0e652a9954c5330bfc80aea0e3c5a9e5cf1f06821b7d1069c59937731e86332eacafe765b9b6d8f161c7ea9214ed470ff687a6a5486b60c62ba7b0b91dd2510d0bc73daef0091b06ad5fc8df8f307dc59f4c03200c3cca1dbedd5e9949c672e6b759",
    M_VWZYXSTUNCBHKGJRMDL = "da7346d47e2d",
    V_VWZYXSTUNCABHKGJRMDLPI = "beeac7e5ca76679fa46d4fd3759ce851aa21650760ab0fb4bbd00fbd7454a1d33fdb7a0407054d34d968110bf09412b23252afac7e38793c6ea2b4980889c6cbd32632bc7840fccfade943859957d7bb3c22dae469c8968cea3d28c14232678ba057440e88e11afe08cb4b8a27e34e8522578e0fb6d2258fb677dad1af3610d148ab2700413304ab1979715a80333f1602f2e177a510ebbf323fed9b3cc1827c30f575bd74755e4e3ddb21ab2eba0979db731331a1e608972300eb2f1cc4f1bc25988ad1e9e4fb4d05fd1fa6e7e9fb6ac6b752ac62c48021590f52ee1bd653f2b896cf4863f13d4df7c721a898cdc2735118b514113f045876def06b",
    V_VWZYXSTUNCABHKGJRMDL = "80f4e60606732f7dddf69555833d5b70d3a74891d4b354bd478db381ca87afe022",
    V_VWZYXSTUABHKGJM = "73cde06bc0ceee0020adbd44a95334587357f04407bf82a9df9106999272886d0ea5316a59d8ade6a9afc06719306e649d93c24c763a980885d1c31248d14208f9d8509e2b1f964821113671208a316ed31b988bff5b7ac66eb399293cd3534afad13057eca6e755e4f498c244628c",
    V_BHKGJMDPI = "9509b3d8624cac4538",
    V_VWZYXSTUNABHKGJRMPI = "ae8d0daf8fb49dde2b409a4a555d55e8eb5d7cb46cc6b59d3b66423ce0d4b6bc9fe2d7c4f8d33d2ff99ffda43c7c90bfd7d53e68a5a9d4f9e18e97821da838f5e193a3261c564630eb0115cd43b2320ce114f66122ce726f275f8cf43f66ae425bb5c48c7ed68838793e3474cbeb154f4f43154a538e132b2ecfbf6bbcca96c264146a549394b5f3cce06290b8d62e75473ede10be62",
    V_VWZYXSTUNCBHKGJRMLPI = "5bc4bdc94c7f5310348dbc679fcd75de16a00840df01edcdacf12c7d099d58cb13bfce4fde0af8175a6a9f1e9d97acda6799ed6a6cff89a4bbca6f52c8e54b768080e0a7e336604e5c1adbb9e089fc4dde6fdfe07508b4699a1b1c51f4a8eb7543e3d8d6a83d4d8b60",
    V_WXT = "7da8fb",
    V_VWZYXSTUNABHKGJRMDPI = "5bf5d610ebbe61636212271c7e3144",
    V_VWZYXSTUNBHKGJRMDPI = "58367a",
    M_BHKGJMDPI = "f00699",
    V_VWZYXSTUNCABHKGJRMLPI = "2863e786343f486bb31012b7",
    C_VWZYXSTUNABHKGJRMDPI = "04da2a749013c63ad606d97dcad3bf5b7245bab5e1a2f5c85d850e85c773",
    C_VWZYXSTUNCABHKGJRMDLPI = "e1df0fe8bcf3",
    V_VWZYXSTUNCBHKGJRMDL = "de81d7f2789ce525aaf64b66ca49a265ff19",
    B_VWZYXSTUNABHKGJRMPI = "467d8c9d6cb9723a0c896032",
    C_CL = "95c858",
    V_VZYSUHK = "c4894ae5cfb55e151d82f2ae4da6ebd2128866e4ac733c2e27865890ac93499f80593a2ef4781e5ef540e539122bf1398cd95944b15c44b0b5b99b5d4f369465542b5283e0d3604806787d79598aef80323f5a6e0f2dc7b09cc673bc72408943b2afc4",
    V_VZYSUBHKJMPI = "3b1ddc7260016d22268f47ef",
    Z_VWZYXSTUNABHKGJRMPI = "c24eb3afef1e642136886d2cd6af52c31986400c9648dbca9c42c6351d7213c20ebf2bb33a209bbc25cb872edd7324c4490965a8df4bf0872664c2af147139c500d003e0fda85a33b090573be5af106571af6b9fe5c0f72084680bfa5e22f63f9cc82a45c6ac56f0f7",
    Z_VWZYXSTUNABHKGJRM = "a92db35ad85f3a5e8d0a4abd4e25c41a8ece931075f14e7d31b683608aa6a959236b461959540fe3e04ff0339e847b3b1cc8e02552b0",
    Z_VWZYXSTUHKG = "02114619574288462554a0660222c366d38c8c67550643ef87ba3c888612badf25faa7095eb597d56d829339dcdb439f14c8b68d7a4a8f4b2db2b7465c241eb8e913771885320e0ec7f91183c642648f1b29cab852676b77e20bdb4631319951d3b7d778e3c3322b94f5e48b9579572dcc9ebc50cd94eaa4529000f00970fe94589db034dcbdcc0ef7a015c9e52df47ec520493c8f30d4a9fd4867bcfe52cf13f1fd13eca99cc8803271da97a38fc9bb17a500dccb249ebe7d892428ad6580e76d6aa47df6da31c69dd51bb150cdba99ff3e582639d8b13967291dc483f2c378307063ab8b36e5dbe8fcfbefb4f81acba05d0a173e434d63e27ebdef4d930a",
    D_CBHKGJD = "1b9bc5",
    Z_VWZYXSTUNBHKGJRM = "c20288693569495c61",
    Z_VWZYXSTUABHKGJM = "e9a4f3de41d7b4613c558fb7c939378f84d29e0688d4e9b9a82a47",
    Z_VWZYXSTUNCABHKGJRMDL = "fb5b19c04638789e4c414bc2ee937a48f2984735eb",
    Z_VWZYXSTUNCABHKGJRMDLPI = "44073454188adaee74c47abe81506a1973e8f7aceccdd46dd0078689afb693ae41f42e3615eb8f4947714f9e489bc0fc03a1a4bbb59f131893c1d4a79c7e8b0a87b3c86077039e58fc72091dadf2dbba0e90c3ce46af1d1198000c79fa65e5dabca5461644504b913d147c4503c47a91e92a624b8e76c7e4f581aa8452219f2d2156e2ceb38a4e3eefa93038fa",
    Z_WXT = "d91ebe4aeea7c9d3022853301932a9c7a376",
    A_VWZYXSTUNCABHKGJRMDLPI = "cdb4ece416c475c444",
    Z_VWZYXSTUNCBHKGJRMDL = "d6765efa19b5a52bec7b7174ff79d7",
    C_VWZYXSTUNABHKGJRMPI = "21ca4dc6f2eab5e886f4bb5e12599b26e7389e3b136a717fb38e108a2825247862c09dc7d6a8654f70972d0b6612ba6354849a04de1c",
    C_VWZYXSTUNBHKGJRM = "09d4ddde1973",
    N_VWZYXSTUNCBHKGJRMDL = "f81038ebba52de806a",
    N_VWZYXSTUNCABHKGJRMDL = "d6e0f87a10d83b839fba2a257be1cfa2e9fd686bd9ff80491eeb27d6e3bcc55da1a354f99b83462de435d714fc0264dc9e1c8f52e5639977cfdcb7988fc42205705f7c16e558b1d2d9bb191e25ece7c75bb4d9eb46cb13daa05f0ada4eb7d14ef4efed82969d8dc991dbc0fe0a086e684e296786202ebb5b4b39264110363ab450ff4364c6bb5e0f1b907621f06102a6b5900e46fc213d243117d9b1e18183f587cfe0ba205d08dd9ff2833c14586924b6d25df17ccc81488080f2cfffff2862",
    N_VWZYXSTUNCABHKGJRMDLPI = "c56a1251d14c991af1bede3d08024c369bd9dd4748164979afb7a68260bc743b20863e97416cedba267cdc32bd711b89af0d083399a70e26ea11b5b78c9f68fdfe185308c2a272bf20d0a921e5856c7d8b28278841e36dd92d16a4e768fd359257f214",
    N_VWZYXSTUNCBHKGJRML = "5851eb",
    N_VWZYXSTUNCBHKGJRMLPI = "b56acb3bdd00290ccf",
    N_VWZYXSTUNCABHKGJRDL = "24fb78",
    N_VWZYXSTUNCABHKGJRDLPI = "d6725f",
    D_BHKGJMDL = "3ead6edc7c61",
    Z_VWZYXSTUNCBHKGJRMLPI = "f961f545a8a1c61f1df004dd38d4cb",
    R_VWZYXSTUNCABHKGJRMDLPI = "e29f0c2792c0f7096d773c619f057ced5422",
    V_VWZYXSTUNCABHKGJRMPI = "90077ed04e9f9ecacd4cbec0af2d691a99784d805222c555f74e4fd4fa44f91055bde92de3599136c639c5a259a5a4817552e4585aa1273d6dc993773e54efd065eb160b77e2ba78a9973c5592d5",
    R_VWZYXSTUNCABHKGJRDLPI = "c945e8a677b772f26e",
    R_VWZYXSTUNABHKGJRMPI = "aab3e78a6f622d8e34386b0f417896e40f96a6ce11ec2d2113ba3dd00bd7841a9e169876913446d17f4318d2a46f9821acdc9e1e05ca",
    R_VWZYXSTUNBHKGJRM = "38dfcf",
    Z_VWZYXSTUNCBHKGJRML = "62988f",
    A_VWZYXSTUNCBHKGJRML = "ac786a",
    A_VWZYXSTUNCBHKGJRMDL = "72c612287502",
    M_VWZYXSTUNCABHKGJRMDL = "138280",
    M_VWZYXSTUABHKGJM = "aa55e6",
    S_VWZYXSTUNABHKGJRMPI = "6d942fb746d18945bb0d5b9e160cdfa7314bc6a3eaaf6f1c1c07eb46b08616db0cbbf07626a5ed928fbced0fa53560fb745fcd8ef2a5215facea34d9b14936f4d4ff651ede08a321eb435fc67d88f687a92bb1ca1c340e30236c18d05ce05ac7cd4d474680cac68878da0e8f",
    S_VWZYXSTUHKG = "e9452ae95ee1e06a534f82b27e8239ddd12c5d6fe6941b0232d58a7acf03baf0172031583f4135d8a5fd1b0b02219f64e2a795936181b532f7487d51360284d38fa6e9a8e7ff5751982c4d043307acf7bb8f15e3fa54f0f0669f45c7402a9bfc9193f77faced40346ceac61d",
    S_VWZYXSTUNCABHKGJRMDLPI = "0a7d7345139046060b12d5c237d619fb8608d0b26940da2a6fd9f6913b50983776940e49816d9513879c3422281a2bed18c9e6162277062081de6271971b0410a70681b16f3a629b786363bf5cd92d1309033f4c5c4a57a748815b74a439ef54ea534998ebdc1f74789995a9fa67324e556ed571651a63b79bcaca881f7d0bd4fa20864e7ad1bf62cff4068b496cc99af56ae9e4fc2181419954fe2f032d10266260dc887dad8249db71da6551bbf5e12a6074a9cffa8ff9db6e88ef7142aa08f272cc390a270a5d5d91bd64a01a92b11dd540e5002038c0e5f2527fb36ec48d317a1ce5021935f83f76b0c8cfcbf37a120e0286c401b0fb073b1ca8231a517788a17b859fe7806d81c0f3389032b2a3c4ab136a7f27cea839bef698af31ed5038246146093549648c30c99ca9e916db8e2625837c88020eb262d1354b05746d6149c1820de4db6a507aaa2bf794fd02008d29206d6c75eed277bb09a26fd51375f1112769886b5dca59b8d107a4f5c8419781eba1475e4458a291cfc82fadca12179ddda5268a8d7f",
    P_VWZYXSTUNCABHKGJRMDLPI = "ec73c269cfa579ca4b16e55d55569d121a662d5ee376bd568ff228f581ddb99b7a5983fb8023c68c5de4290c3ebe2807",
    P_VWZYXSTUNCBHKGJRMDL = "1e97a1",
    S_VWZYXSTUABHKGJM = "d4fe5f882bd2aa27b9dbec6518cd67d449375cbe1a1252b83a986c236aaaaf46367c2e2ef31678fc883ab0d651e0e525",
    S_VWZYXSTUBHKGJM = "a0933d152acd5e9f8f",
    B_VWZYXSTUBHKGJM = "c0a36b",
    A_VWZYXSTUBHKGJM = "6b04d3d3e9eeee18e3f2eab6fc91e6a93533",
    A_VWZYXSTUABHKGJM = "4618878d0f451a1f7f546af4",
    A_VWZYXSTUNABHKGJRMPI = "0bd516ec50b7",
    P_VWZYXSTUNBHKGJRM = "133982",
    S_WXT = "bea865823cf513c55a2d5b7635a6e1049ca1bb54b67b5af1",
    B_VWZYXSTUNCABHKGJRMDLPI = "ef1dcbfcad2728d03186dd7d985cbd",
    N_VWZYXSTUNABHKGJRMPI = "94b8da68ce18a84230d34917bdf121e31d7ab69108ed898712e8fe70966d",
}
local FICA = {
    -- v98: cutscenes que usam o proprio inimigo do mapa como ator (lidas as 124 da campanha). Trocado por outro tipo, a cena
    -- pega o ator errado: e a causa mais provavel do crash no binoculo da vila (10110). Na ordem: 10009 e 10010; 10026 (quatro); 10082; 10110 e
    -- 10111; 10114; 10117 (dois).
    ["ator de uma cutscene"] = "da7346" .. "5e151dc4894ae5cfb582f2ae" .. "20864e" .. "75a685" .. "1b9bc5" .. "e95ee1e9452a",
    ["faz parte de uma cena"] = "c6cfea6f400cef2feca9ba3b86dad917d48b69982bd0b4f431a937174e2d012274a4f658a341fa265cdb1a384e438eab6e9c147709a49c46d0470d9b8f329f0003dd092b7792fe90e2da885f0ddf8d24c2b4374c06f539a3a90471413d4adc14fb9eb2a28e8c93d176c88eeb8933af5cb0ab6a67f87fd8580556d8f93c4ef302fd1c4b25531541bd77f228e7495ebef84410ac74d3be52503a818f4cdb29b6a1b65d40c1f45a10a0af5121c7ce02a483728f2451a086a23f92c270b7c3b7f86014232eaaeee139dea5109fc3699d9d328d3609186f35a9baf130e4a2a5a2113142287ab025c6e2e805ffe968549e0f231c020ac97346c8e80d1b20caf9e7dbbd5a34",
    ["tem um papel so dele"] = "bacf674ab9f0284dedf0862cce5ca847abbd4bae7eedc2927a09125197f7103eb98f1a28442b762076e2da9b1592501d927d6126bd30d23c62938b40d5700b100f2813e5401f86ec493e2b2757ba90fa12858506cd744acc9144f955022722538a2f0744d87df9113b",
    ["carrega um objeto"] = "0c2ca0f44972",
    -- v111: o aldeao que espera dentro do armario da casa atras da cabana, na vila (0018041D). Em 26/12 ele tinha virado um cachorro, preso
    -- la dentro para um jogador e fora da vista do outro
    ["escondido num armario"] = "beeac7",
    ["aciona algo de outro jeito"] = "626b3e8b16602d3bc3cc4b8bb35560",
    ["nasce no teto ou entra voando"] = "a54403bfcc11eb723189a873777e4b7ba64fa5e57dfa67cc6799ac687ee602f390ac671f61a1dcfb8dfddd599ac49dbedcfb1c5b76d3dc4875761d08",
    ["o lugar so aceita este tipo"] = "ef6119aa4358a65288eb148db8572c2a2521f6cfe71fdefa0464cdc85d1c2b90a52b53e791488762f0c0dd78a8d3cff81a6353d103b7e2e0609217e63bbc91266c5c26f2ba6f4a9b4d5cacf8eadaea3155dcd1d0fc84fbcacb60",
    ["ligado a uma parasita"] = "68ad3d0401593012cec291eade21fd7b5816e6d303ad6935cc6c21f58511327c17da4ec6461e5f75dcf426fa70cc55c3e7be9206cc1d5f003a2b564a6fe19be92e57f540aa344aff5e155dfed225e0ef8dbecb2118f87100c720e6bb16ab29426b80021f130365e638dbf9e6be20f4664f32fa6ace6b5ac6bfe0eb3fd1d886506fa919305e0637a95494379e794f5eeb4744a1b5698809e163b3ff3f7a9bc88bdc3940aedc87d95111aa48f1727afe4b87509f47b69cd1eb67bd81e815bceeaf209dadf7f8c2be5b222c0f6b211df1da7e88dc3a8ee870ce2cf117a9a9beb9ce0db79a1ddfcf1d2d2d5cf3b69aa480c3308667b070a900329b3e6f5b92327a9d77581df0411bb91680326271833573728a61cfe6cdfee9a6f9a2",
}
-- v106: onde o Verdugo pode sair: fora das ondas, de onde a historia conta os mortos, dos cantos apertados e do que o BioRand
-- marca como "sem chefe" (412 dos 1335 nascedouros)
local COM_VERDUGO = {}
for g in ("da7346d47e2d9509b35bf5d6d8624c10ebbe616362ac4538f00699590f5253f2b896cf4885225704da2a749013c63ad606d97dd2258fb677dad1af3610d148e1df0fe8bcf3ab2700ab1979715a80333f1602f2e177a510ebbf323fed9b3ddb21ab2eba0979db731331a1e608972300eb2f1cc4f1bc25988ad1e9e4fb4d05fd1fa6e7e9fb6ac6b752ac62c48021de81d7f2789ce525aa3cc1827c30f575bd74755e4ee8eb5d7cb46cc6b59d3b66423ce0d4b6bc9fe2d7c4f8d33d2ff99ffda43c7c90bfd7d53e68a5a9d4f9e18e97821da838f5e193a3261c564630eb0115cd43b2320ce114f66122ce726f275f8cf43f467d8c66ae425bb5c48c7ed68838793e347495c8589d6cb9cbeb154f4f43154a538e132b2ecfbf6bbcca96c264146a549394b5f3cce06290b8d62e75473ede10be62c24eb3afef1e642136886d2cd6af52c31986400c9648dbca9c42c61b9bc5cdb4ec440734d6765efa19b554188adaee74c47abe81506a1973e8f7aceccdd46dd0078689afb6f7096d773c619f057ced5422c945e8a677b772f26e1644504b913d147c4503c47a91e92a624b8e76c7e4f581aa8452219f2d2156e2ceb38a4e3eefa93038faaab3e78a6f622d8e34386b0f21ca4dc6f2eab5e886f4bb5e12599b09d4ddde197326e7389e3b136a717fb38e108a2825247862c09dc7d6a8654f70972d0b6612ba633be5af106571af6b9fe5c0f72084680bfa5e22f63f9cc82a45c6ac56f0f7417896e40f96a6ce11ec2d2113ba3dd00bd7841a9e169876913446d17f4318d2a46f982138dfcfacdc9e1e05cac56a12d6725f51d14c991af1bede3d08024c369bd9dd4748164979afb7a68260bc743b20863e97416cedba267cdc32bd711b897b7174ff79d772c61228750214113f045876def06baf0d083399a70e26ea11b5b78c9f68fdfe185308c2a272bf20d0a921e5856c7d8b28278841e36d90c3ce46af1da52bec1198000c79fa65e5dabca546e29f0c2792c040da2a6fd9f6913b50983776940e49816d9513879c3422281a2bed18c9e6162277062081de6271971b0410a70681b16f3a629b786363bf5cd92d1309033f4c5c4a57a748815b74a439ef5498ebdc1f74789995a9fa67324e556ed571651a63b79bcacaec73c269cfa579ca4b16e55d55569d121a662d5ee376bd568ff228f581ddb99b7a5983fb8023c68c5de4290c3ebe28071e97a17ad1bf62cff4e416c475c444881f7d0bd4fa46b08616db0cbbf07626a5ed928fbced0fa50bd516ec50b713398254849a04de1cf9db6e88ef7142aa08f272cc390a270a5d5d91bd64a01a92b11dd540e5002038c0e5f2527fb36ec48d317a1ce5021935f83f76b0c8cfcbf37a120e0286c401b0fb073b1ca8231a517788a17b859f25837c88020eb262d1354b05746d6149c1820de4db6a507aaa2bf794fd02008d29206d6c75eed277bb09a26fd51375f1ef1dcbfcad27112769886b5dca59b828d03186dd7dd107a4d92d16a4e768fd359257f214985cbdf5c8419781eba1475e4458a291cfc82fadca12179ddda5268a8d7f3560fb745fcd8ef2a5215facea34d9b14936f4d4ff651edef687a92bb1ca1c340e30236c18d05ce05ac7cd4d474680cac68878da0e8f94b8da68ce18a84230d34917bdf121e31d7ab69108896032723a0c08a321eb435fc67d88ed898712e8fe70966d6d942fb746d18945bb0d5b9e160cdfa7314bc6a3eaaf6f1c1c07eb"):gmatch("%x%x%x%x%x%x") do COM_VERDUGO[g] = true end
local M_ALDEAO = { 1017464743, 1480734989, 1973329980, 2240595251, 2253052265, 244681229, 2655811582, 2877752045, 2915949180, 3218068109, 3377551140, 3510933723, 3722087590, 3980194655, 412031697, 720240351, 852951712, 897984333 }
local M_ZELOTE = { 1002902302, 1017464743, 1018592117, 1062154600, 1344021415, 1356451679, 1480734989, 1579850443, 1609598768, 1652389416, 1790819418, 1795353310, 1835549671, 1835752926, 1874208518, 1973329980, 2126434953, 2133529107, 2185290760, 2193359846, 2240595251, 2253052265, 2348057730, 2353979389, 2363529758, 2366387651, 244681229, 2496141582, 2530473261, 2543973566, 2550630687, 2655811582, 2686445109, 272648290, 2847517058, 2877752045, 2915949180, 3013601816, 308095703, 3218068109, 3377551140, 346319577, 3510933723, 3654826922, 3722087590, 381442320, 381516727, 3818312488, 3825917684, 3916455954, 3980194655, 4010527508, 4077528276, 4104682830, 4119352667, 412031697, 4121631600, 4160361988, 4191550041, 711204927, 720240351, 72376362, 784358110, 852951712, 897984333, 904993397 }
local M_SOLDADO = { 1017464743, 1018592117, 1139658603, 1579850443, 1609598768, 1790233674, 1790819418, 1903465655, 2001761790, 2126434953, 2133529107, 2240595251, 2253052265, 2348057730, 2353979389, 2438733595, 244681229, 2491554104, 253025149, 2543973566, 2655811582, 2915949180, 2968040625, 308095703, 3218068109, 3255288962, 3594914692, 3680364053, 3692766905, 3722087590, 3825917684, 3916455954, 3980194655, 4119352667, 412031697, 4191550041, 4264763154, 763052872, 781075099, 897984333 }
local ALDEAO, ZELOTE, SOLDADO = "chainsaw.Ch1c0SpawnParamCommon", "chainsaw.Ch1c0z1SpawnParam", "chainsaw.Ch1c0z2SpawnParam"
local P0, PF = 2180083513, 2180083513 -- "sem papel" (_RolePatternHash e _PreFirstForceMovePatternHash)
-- g = grupo (o que carrega junto), t = componente, m = campo da aparencia, a = aparencias, w = armas { direita, esquerda },
-- c = outros campos, f = campos com virgula. v109: a vida nao esta aqui: cada um nasce com a que o jogo da ao tipo dele
local CLASSE = {
    V = { g = "V", p = 6, t = ALDEAO, m = "_MontageID", a = M_ALDEAO, w = { {}, { 5801 }, { 5802 }, { 5803 }, { 5804 }, { 5805 }, { 5810 }, { 5821 }, { 5816 } } },
    W = { g = "V", p = 1, t = ALDEAO, m = "_MontageID", a = M_ALDEAO, w = { { 5801 }, { 5806 }, { 5814 }, { 5815 } } },
    Z = { g = "Z", p = 4, t = ZELOTE, m = "_Ch1c0z1MontageID", a = M_ZELOTE, w = { {}, { 5807 }, { 5809 }, { 5801 }, { 5805 } } },
    Y = { g = "Z", p = 1, t = ZELOTE, m = "_Ch1c0z1MontageID", a = M_ZELOTE, w = { { 5801, 5808 }, { 5807, 5808 } } },
    X = { g = "Z", p = 1, t = ZELOTE, m = "_Ch1c0z1MontageID", a = M_ZELOTE, w = { { 5815 } } },
    S = { g = "S", p = 4, t = SOLDADO, m = "_Ch1c0z2MontageID", a = M_SOLDADO, w = { {}, { 5822 }, { 5801 }, { 5811 }, { 5823 } } },
    T = { g = "S", p = 1, t = SOLDADO, m = "_Ch1c0z2MontageID", a = M_SOLDADO, w = { { 5806 }, { 5814 }, { 5815 } } },
    U = { g = "S", p = 1, t = SOLDADO, m = "_Ch1c0z2MontageID", a = M_SOLDADO, w = { { 5801, 5813 } } },
    N = { g = "N", p = 3, t = "chainsaw.Ch1d3z0SpawnParam", c = { _RolePatternHash = { 1850100208, P0 }, _PreFirstForceMovePatternHash = { PF }, _InitialMode = { 0, 1 } }, f = { _RoleMoveSpeed = 3, _RoleMoveRate = 1 } },
    C = { g = "C", p = 3, t = "chainsaw.Ch1d2z0SpawnParam", m = "_MontageID", a = { 1106175613 }, c = { _RolePatternHash = { 2676630377 }, _PreFirstForceMovePatternHash = { PF }, _FormRestriction = { 0, 1, 2 } } },
    A = { g = "A", p = 2, t = "chainsaw.Ch1e0z0SpawnParam", m = "_MontageID", a = { 1106175613 }, c = { _PreFirstForceMovePatternHash = { PF }, _EnableGannardParent = { 0 } } },
    -- minichefes
    B = { g = "B", mini = true, p = 2, t = "chainsaw.Ch1c8z0SpawnParam", m = "_MontageID", a = { 1225801474, 4017450965 }, c = { _RolePatternHash = { 3727710285 }, _PreFirstForceMovePatternHash = { PF } } },
    H = { g = "B", mini = true, p = 2, t = ALDEAO, m = "_MontageID", a = { 2366387651 }, w = { { 5810 } } },
    K = { g = "B", mini = true, p = 2, t = ALDEAO, m = "_MontageID", a = { 2366387651 }, w = { { 5801 }, { 5803 }, { 5804 }, { 5821 }, { 5816 } } },
    G = { g = "B", mini = true, p = 1, t = SOLDADO, m = "_Ch1c0z2MontageID", a = { 2366387651 }, w = { { 5806 }, { 5814 }, { 5815 } } },
    J = { g = "B", mini = true, p = 1, de = 3, t = "chainsaw.Ch1c8z0SpawnParam", m = "_MontageID", a = { 1106175613 }, c = { _RolePatternHash = { 3727710285 }, _PreFirstForceMovePatternHash = { PF } } },
    R = { g = "R", mini = true, p = 2, t = "chainsaw.Ch1d6z0SpawnParam", m = "_MontageID", a = { 1106175613, 2950129067, 4155224435, 3367147326 }, c = { _WeakPointType = { 0, 1 }, _RolePatternHash = { P0 }, _PreFirstForceMovePatternHash = { PF } } },
    M = { g = "M", mini = true, p = 2, t = "chainsaw.Ch1d1z1SpawnParam", m = "_MontageID", a = { 1106175613, 3313117636, 2693883502, 148554940 }, c = { _RolePatternHash = { P0 }, _PreFirstForceMovePatternHash = { PF } } },
    D = { g = "D", mini = true, p = 2, t = "chainsaw.Ch1d0z0SpawnParam", c = { _IdentifyType = { 0, 1 }, _RolePatternHash = { P0 }, _PreFirstForceMovePatternHash = { PF } } },
    L = { g = "L", mini = true, p = 2, t = "chainsaw.Ch1d2z0SpawnParam", m = "_MontageID", a = { 842441658 }, c = { _RolePatternHash = { 2676630377 }, _PreFirstForceMovePatternHash = { PF } } },
    P = { g = "P", mini = true, p = 2, t = "chainsaw.Ch1d4z0SpawnParam", m = "_MontageID", a = { 1948795948 }, c = { _TransformType = { 2 }, _RolePatternHash = { P0 }, _PreFirstForceMovePatternHash = { PF } } },
    -- v91: o regenerador (P) sai em todo o jogo: quebrar cada parasita tira uma parte da vida, e com a vida no zero ele morre de
    -- vez. O que se transforma (I) fica na ilha: ao se transformar ganha a vida cheia do jogo
    I = { g = "P", mini = true, p = 1, de = 3, t = "chainsaw.Ch1d4z0SpawnParam", m = "_MontageID", a = { 1948795948 }, c = { _TransformType = { 0 }, _RolePatternHash = { P0 }, _PreFirstForceMovePatternHash = { PF } } },
    -- v106: o Verdugo (F). Sozinho ele e o chefe do capitulo 10, com emboscada e elevador; o modo 0 e o de luta comum, o mesmo que o BioRand usa.
    F = { g = "F", mini = true, p = 1, t = "chainsaw.Ch1f2z0SpawnParam", c = { _ActionMode = { 0 }, _RolePatternHash = { P0 }, _PreFirstForceMovePatternHash = { PF } } },
}
-- so estes sao trocados (os outros componentes sao de chefe, animal ou personagem). g = grupo do sorteio, k = numero do tipo
-- no jogo (CharacterKindID), f = familia
local ORIGINAL = {
    ["chainsaw.Ch1c0SpawnParamCommon"] = { g = "V", k = 200000, f = "Ch1c0" }, ["chainsaw.Ch1c0z0SpawnParam"] = { g = "V", k = 200000, f = "Ch1c0" },
    ["chainsaw.Ch1c0z1SpawnParam"] = { g = "Z", k = 200001, f = "Ch1c0" }, ["chainsaw.Ch1c0z2SpawnParam"] = { g = "S", k = 200002, f = "Ch1c0" },
    ["chainsaw.Ch1d1z1SpawnParam"] = { g = "M", k = 200003 }, ["chainsaw.Ch1d2z0SpawnParam"] = { g = "C", k = 200004 },
    ["chainsaw.Ch1d3z0SpawnParam"] = { g = "N", k = 200005 }, ["chainsaw.Ch1d0z0SpawnParam"] = { g = "D", k = 200008 },
    ["chainsaw.Ch1e0z0SpawnParam"] = { g = "A", k = 200009 }, ["chainsaw.Ch1c8z0SpawnParam"] = { g = "B", k = 200010 },
    ["chainsaw.Ch1d4z0SpawnParam"] = { g = "P", k = 200012 }, ["chainsaw.Ch1d6z0SpawnParam"] = { g = "R", k = 200016 },
    -- v106: so para reconhecer um Verdugo que ja e nosso. O do jogo (capitulo 10) nao esta na TABELA e nunca e trocado
    ["chainsaw.Ch1f2z0SpawnParam"] = { g = "F", k = 200015 },
}
local KIND = {}
for _, o in pairs(ORIGINAL) do KIND[o.g] = o.k end
local function familia(tipo) return ORIGINAL[tipo] and ORIGINAL[tipo].f end

-- chefes proibidos pelo numero (CharacterKindID) e pelo componente: nunca sao sorteados e nunca sao trocados. Para o jogo
-- eles sao EnemySpawnParam como qualquer inimigo comum, entao a lista e explicita (conferida no jogo em 22/12/2026).
local CHEFE = {
    [200019] = "Ch1b5z1", [200020] = "Ch1f4z1", [200021] = "Ch1f5z1", -- Mendez: perseguindo, 1a forma e 2a forma
    [200029] = "Ch4fbz0", [200022] = "Ch4d7z0",                       -- U3 e o Martinico (Separate Ways)
    [200007] = "Ch1f1z0",                                             -- Del Lago
    [200006] = "Ch1f0z0", [200023] = "Ch4f9z0",                       -- El Gigante, e o do Separate Ways
    -- v106: o Verdugo (200015, Ch1f2z0) saiu desta lista: agora entra no sorteio
    [200011] = "Ch1b7z0", [200013] = "Ch1f7z0",                       -- Krauser humano e transformado
    [200017] = "Ch1f6z0",                                             -- Salazar
    [200018] = "Ch1f8z0", [200026] = "Ch1fcz0", [200027] = "Ch1fdz0", [200028] = "Ch4fez0", -- Saddler: as 3 da campanha e o humano
    [200024] = "Ch4faz0", [200025] = "Ch4faz1",                       -- Pesanta: os vultos e ele
    [81109] = "Ch7k0z0",                                              -- motosserra louco dos Mercenarios
}
local PROIBIDO = {}
for _, n in pairs(CHEFE) do PROIBIDO["chainsaw." .. n .. "SpawnParam"] = true end
for c, k in pairs(CLASSE) do if PROIBIDO[k.t] then CLASSE[c] = nil end end

-- ===== a conta do sorteio (nada do jogo aqui dentro: da o mesmo resultado nos dois PCs) =====
local function numero(s)
    local h = 2166136261
    for i = 1, #s do h = ((h ~ s:byte(i)) * 16777619) & 0xFFFFFFFF end
    h = ((h ~ (h >> 15)) * 2246822519) & 0xFFFFFFFF
    h = ((h ~ (h >> 13)) * 3266489917) & 0xFFFFFFFF
    return h ~ (h >> 16)
end
local function dado(n, ...) return numero(table.concat({ ... }, "|")) % n + 1 end
local function com_peso(lista, ...)
    local total = 0
    for _, c in ipairs(lista) do total = total + CLASSE[c].p end
    local x = dado(total, ...)
    for _, c in ipairs(lista) do x = x - CLASSE[c].p; if x <= 0 then return c end end
end
local function regiao(estagio) return estagio < 50000 and 1 or estagio < 60000 and 2 or 3 end
local GRUPO = { V = { "V", "W" }, Z = { "Z", "Y", "X" }, S = { "S", "T", "U" }, N = { "N" }, C = { "C" }, A = { "A" },
    B = { "B", "H", "K", "G", "J" }, R = { "R" }, M = { "M" }, D = { "D" }, L = { "L" }, P = { "P", "I" }, F = { "F" } }
local CHANCE3, CHANCE3_ONDA = 8, 4 -- minichefe por inimigo, em cada cem (jogos comecados ate a v90)
-- v91: vila, castelo, ilha. Nos primeiros inimigos do jogo (4050 a 4059: quase sem bala) continua 8
local CHANCE5, CHANCE5_ONDA = { 14, 16, 18 }, { 7, 8, 9 }
-- v106: cerca do dobro. No comeco do jogo sobe pouco: ainda quase sem bala
local CHANCE6, CHANCE6_ONDA, CHANCE6_COMECO = { 38, 40, 42 }, { 18, 20, 22 }, 14
local function comeco(estagio) return estagio // 100 == 405 end
local ORDEM = "VWZYXSTUNCABHKGJRMDLPIF"
local ROUPAS = 5                   -- aparencias diferentes de cada tipo em um lugar: menos modelos para carregar no meio do jogo
local function tirar3(de, n, ...) -- n grupos diferentes, igual nos dois PCs
    local l = { table.unpack(de) }
    local r = {}
    for i = 1, math.min(n, #l) do r[i] = table.remove(l, dado(#l, i, ...)) end
    return r
end
local paletas3 = {}
-- v106: os comuns continuam por lugar (2 de gente, 2 de bicho); os minichefes mudam a cada pedaco do lugar (estagio // 100): um do
-- lugar inteiro e dois so do pedaco. Assim cada area tem os seus, com quase o mesmo numero de tipos por pedaco (media 4,3; antes 3,8).
local function paleta6(semente, estagio)
    local lugar, parte, reg = estagio // 1000, estagio // 100, regiao(estagio)
    local ch = semente .. ":" .. parte .. ":6"
    if paletas3[ch] then return paletas3[ch] end
    local nativo = ({ "V", "Z", "S" })[reg]
    local gente = {}
    for _, g in ipairs({ "V", "Z", "S" }) do for _ = 1, g == nativo and 1 or 3 do gente[#gente + 1] = g end end
    local g1 = gente[dado(#gente, semente, lugar, "gente6")]
    local outra = {}
    for _, g in ipairs(gente) do if g ~= g1 then outra[#outra + 1] = g end end
    local g2 = outra[dado(#outra, semente, lugar, "gente6b")]
    local d = dado(10, semente, parte, "bicho6") -- cachorro e novistador juntos em 7 de cada 10; a aranha entra nos outros
    local b = d <= 7 and { "N", "C" } or d == 8 and { "N", "A" } or d == 9 and { "C", "A" } or { "N", "C" }
    if dado(2, semente, parte, "bicho6 ordem") == 2 then b[1], b[2] = b[2], b[1] end
    -- estes saem mais: regenerador e iron maiden (P), garrador (D), armadura (R), cachorro grande (L), Verdugo (F)
    local PESO = { P = 4, D = 3, R = 3, L = 3, F = 3, M = 2, B = 1 }
    local minis = {}
    for i, quem in ipairs({ lugar, parte, parte }) do
        local l = {}
        for _, g in ipairs({ "B", "R", "M", "D", "L", "P", "F" }) do
            if g ~= minis[1] and g ~= minis[2] and not (i == 1 and g == "F") then for _ = 1, PESO[g] do l[#l + 1] = g end end -- o do lugar inteiro nunca e o Verdugo
        end
        minis[i] = l[dado(#l, semente, quem, "mini6", i)]
    end
    paletas3[ch] = { comuns = { { g1, 4 }, { g2, 4 }, { b[1], 5 }, { b[2], 5 } }, minis = minis }
    return paletas3[ch]
end
local function paleta3(semente, estagio, conta)
    if conta >= 6 then return paleta6(semente, estagio) end
    local lugar, reg = estagio // 1000, regiao(estagio)
    local ch = semente .. ":" .. lugar .. ":" .. (conta < 5 and 4 or 5)
    if paletas3[ch] then return paletas3[ch] end
    -- gente: o tipo que ja e do lugar (aldeao na vila, zelote no castelo, soldado na ilha) sai menos
    local nativo = ({ "V", "Z", "S" })[reg]
    local gente = {}
    for _, g in ipairs({ "V", "Z", "S" }) do for _ = 1, g == nativo and 1 or 3 do gente[#gente + 1] = g end end
    local g1 = gente[dado(#gente, semente, lugar, "gente1")]
    local outra = {}
    for _, g in ipairs(gente) do if g ~= g1 then outra[#outra + 1] = g end end
    local g2 = outra[dado(#outra, semente, lugar, "gente2")]
    local b = tirar3({ "N", "C", "A" }, 2, semente, lugar, "bicho")
    local pool = reg == 3 and { "B", "R", "M", "D", "L", "P" } or { "B", "R", "M", "D", "L" }
    local minis = nil
    if conta < 5 then minis = tirar3(pool, 3, semente, lugar, "mini3")
    else -- v91: novistador e cachorro em 4 de cada 5 lugares, a aranha em 2; o regenerador em 13 de cada 20, em todo o jogo
        local d = dado(5, semente, lugar, "bicho5")
        b = d <= 3 and { "N", "C" } or d == 4 and { "N", "A" } or { "C", "A" }
        if dado(2, semente, lugar, "bicho5 ordem") == 2 then b[1], b[2] = b[2], b[1] end
        local outros = { "B", "R", "M", "D", "L" }
        if dado(100, semente, lugar, "regenerador") <= 65 then minis = tirar3(outros, 2, semente, lugar, "mini5"); minis[3] = "P"
        else minis = tirar3(outros, 3, semente, lugar, "mini5") end
    end
    paletas3[ch] = { comuns = { { g1, 5 }, { g2, 5 }, { b[1], 5 }, { b[2], 4 } }, minis = minis }
    return paletas3[ch]
end
-- ondas: a parasita que anda sozinha pode sumir sem "morrer", e o garrador e a armadura podem ficar parados longe: a onda nunca acabaria
local FORA_DA_ONDA = { A = true, R = true, D = true, P = true, I = true, F = true }
-- quem tem o corpo e os movimentos de gente (onde o jogo pede isso, a TABELA ja so permite estes)
local SO_GENTE = { V = true, W = true, Z = true, Y = true, X = true, S = true, T = true, U = true, H = true, K = true, G = true }
local COMUNS3 = { "V", "Z", "S", "N", "C", "A" }
local MINIS3 = { "B", "R", "M", "D", "L", "P" } -- o Verdugo (F) so sai pela paleta do pedaco
-- v106: o que o minichefe deixa ao morrer, para a municao acompanhar: { item, quantidade, peso }
local PREMIO = {
    { 112800000, 20, 14 }, { 112803200, 6, 14 }, { 112804800, 6, 12 }, { 112806400, 50, 10 }, { 112801600, 3, 10 }, -- pistola, escopeta, rifle, submetralhadora, magnum
    { 277075456, 1, 8 }, { 277077056, 1, 9 }, { 277078656, 1, 5 }, { 114416000, 1, 12 }, { 114403200, 1, 3 },       -- granadas, spray, erva misturada
    { 120840000, 1, 4 }, { 120830400, 1, 5 }, { 120835200, 1, 3 }, { 120838400, 1, 2 },                              -- barra de ouro pequena e pedras
}
local PREMIO_TOTAL = 0
for _, x in ipairs(PREMIO) do PREMIO_TOTAL = PREMIO_TOTAL + x[3] end
local function ficha3(c, semente, id, estagio, conta) -- a classe escolhida vira { c = letra, t = componente, u32 =, f32 = }
    local k, reg, lugar = CLASSE[c], regiao(estagio), estagio // 1000
    local r = { c = c, t = k.t, mini = k.mini, u32 = {}, f32 = {} }
    if (conta or 0) >= 6 and k.mini then
        local x = dado(PREMIO_TOTAL, semente, id, "premio6")
        for _, q in ipairs(PREMIO) do x = x - q[3]; if x <= 0 then r.premio = { q[1], q[2] }; break end end
    end
    if k.m then r.u32[k.m] = k.a[dado(#k.a, semente, lugar, k.g, k.t, "roupa", dado((conta or 0) >= 6 and 4 or ROUPAS, semente, id, "aparencia"))] end
    if k.w then
        local w = k.w[dado(#k.w, semente, id, "arma")]
        r.u32._EquipWeapon, r.u32._SubWeapon = w[1] or 0, w[2] or 0
    end
    for campo, v in pairs(k.c or {}) do r.u32[campo] = v[dado(#v, semente, id, campo)] end
    for campo, v in pairs(k.f or {}) do r.f32[campo] = v end
    return r
end
-- original = grupo do inimigo que esta la; onda = regra acima ("grupo" = o que so vai repondo gente, como a praca da vila: la o
-- regenerador pode, porque nada espera todos morrerem); conta = a versao em que esta campanha comecou. Volta nil se nenhum outro tipo serve (fica como no jogo)
local function sortear3(semente, id, estagio, permitidas, original, onda, conta, sem) -- sem = letras que o host tirou deste jogo
    semente, estagio = math.floor(semente), math.floor(estagio)
    local pal, reg = paleta3(semente, estagio, conta), regiao(estagio)
    local nova = conta >= 5
    local function classes(g) -- as classes do grupo que podem aqui
        local l = {}
        for _, c in ipairs(GRUPO[g]) do
            local k = CLASSE[c]
            local pode = k and permitidas:find(c, 1, true) and reg >= (k.de or 1) and not (onda and FORA_DA_ONDA[c])
            if c == "F" and conta < 6 then pode = false
            elseif (c == "P" or c == "I") and conta >= 6 and reg < 3 then pode = nova and permitidas:find("P", 1, true) and not comeco(estagio) and (not onda or onda == "grupo" and reg == 1)
                if c == "I" and onda then pode = false end
            elseif c == "P" and reg < 3 then pode = nova and permitidas:find("P", 1, true) and not comeco(estagio) and (not onda or onda == "grupo" and reg == 1) end
            if pode then l[#l + 1] = c end
        end
        return #l > 0 and l or nil
    end
    local function dos(grupos, sem) -- as classes de cada um destes grupos, fora o grupo que ja esta ali
        local l = {}
        for _, g in ipairs(grupos) do local x = g ~= sem and classes(g); if x then l[#l + 1] = x end end
        return l
    end
    local era_mini = false
    for _, g in ipairs(MINIS3) do if g == original then era_mini = true end end
    local l, cs = nil, nil
    -- um minichefe do jogo da lugar a outro minichefe; um inimigo comum vira minichefe de vez em quando
    local chance = onda and CHANCE3_ONDA or CHANCE3
    if conta >= 6 then chance = comeco(estagio) and CHANCE6_COMECO or (onda and CHANCE6_ONDA or CHANCE6)[reg]
    elseif nova and not comeco(estagio) then chance = (onda and CHANCE5_ONDA or CHANCE5)[reg] end
    if era_mini or dado(100, semente, id, "mini3") <= chance then
        l = dos(pal.minis, era_mini and original or nil)
        -- v106: um Verdugo de cada vez: so um em cada tres dos que poderiam ser ele fica com a vaga
        if conta >= 6 and #l > 1 and dado(3, semente, id, "verdugo6") ~= 1 then
            for i = #l, 1, -1 do if l[i][1] == "F" then table.remove(l, i) end end
        end
        if #l == 0 and era_mini then l = dos(MINIS3, original) end
        -- v106: numa onda so servem bruto, motosserra e cachorro grande: se nenhum dos tres e deste pedaco, vale um deles
        if #l == 0 and conta >= 6 and onda then l = dos({ ({ "M", "L", "B" })[dado(3, semente, estagio // 100, "onda6")] }) end
        -- e onde so cabe gente (escada, janela), o unico minichefe que serve e o grandalhao: metade das vezes
        if #l == 0 and conta >= 6 and dado(2, semente, id, "gente grande6") == 1 then l = dos({ "B" }) end
        if #l > 0 then cs = l[dado(#l, semente, id, "qual mini")] end
        if cs and sem and sem:find(cs[1], 1, true) then -- o host tirou este: sai outro minichefe daqui, e os demais inimigos nao mudam
            local r = {}
            for _, x in ipairs(l) do if x[1] ~= cs[1] then r[#r + 1] = x end end
            cs = r[1] and r[dado(#r, semente, id, "qual mini sem")]
        end
    end
    if not cs then
        local total = 0
        l = {}
        for _, g in ipairs(pal.comuns) do
            local x = classes(g[1])
            if x then l[#l + 1] = { g[1], g[2], x }; total = total + g[2] end
        end
        if #l == 0 or (#l == 1 and l[1][1] == original) then -- nenhum outro tipo deste lugar serve neste ponto: vale qualquer comum permitido
            l, total = {}, 0
            for _, g in ipairs(COMUNS3) do local x = g ~= original and classes(g); if x then l[#l + 1] = { g, 1, x }; total = total + 1 end end
        end
        if #l > 0 then
            for vez = 1, 2 do -- saiu o mesmo tipo que ja estava ali: sorteia mais uma vez
                local x = dado(total, semente, id, "grupo", vez)
                for _, g in ipairs(l) do x = x - g[2]; if x <= 0 then cs = g; break end end
                if cs[1] ~= original then break end
            end
            cs = cs[3]
        else
            l = dos(MINIS3, original)
            if #l == 0 then return nil end
            cs = l[dado(#l, semente, id, "qual mini")]
        end
    end
    return ficha3(com_peso(cs, semente, id, "classe3"), semente, id, estagio, conta)
end
-- o save guarda este inimigo como outro tipo (ex.: "Ch1d3z0"): ele continua sendo esse tipo, mesmo que a conta tenha mudado
local function do_save(semente, id, estagio, tipo, conta)
    semente, estagio = math.floor(semente), math.floor(estagio)
    for vez = 1, 2 do
        local l = {}
        for c in ORDEM:gmatch(".") do
            local k = CLASSE[c]
            if k and (k.mini == true) == (vez == 2) and regiao(estagio) >= (k.de or 1) and (k.t == ALDEAO and "Ch1c0z0" or k.t:match("chainsaw%.(Ch%w-)SpawnParam")) == tipo then l[#l + 1] = c end
        end
        if #l > 0 then return ficha3(com_peso(l, semente, id, "classe3"), semente, id, estagio, conta) end
    end
end
local ficha_de = nil
-- { grupo do original, letras permitidas } ou nil e o motivo de ficar como no jogo
local function permitidas(guid)
    if not ficha_de then
        ficha_de = {}
        for ch, l in pairs(TABELA) do
            local o, cs = ch:match("^(%a)_(%a+)$")
            local f, v = { o, cs }, { o, cs .. "F" }
            for g in l:gmatch("%x%x%x%x%x%x") do ficha_de[g] = COM_VERDUGO[g] and v or f end
        end
        for motivo, l in pairs(FICA) do for g in l:gmatch("%x%x%x%x%x%x") do ficha_de[g] = motivo end end
    end
    local f = ficha_de[guid:lower():gsub("-", ""):sub(1, 6)]
    if type(f) == "table" then return f end
    return nil, f or "fora da tabela"
end

-- ===== o que esta ligado, e a semente de cada campanha =====
local dados = { ligado = false, saves = {}, novos = {} } -- novos: jogos que nasceram com o mod aberto e nunca foram carregados de um save
pcall(function()
    local d = json.load_file(ARQ) or json.load_file(COPIA)
    if d then
        dados.ligado = d.ligado == true
        dados.sem_verdugo = d.sem_verdugo == true or nil
        for g, q in pairs(d.novos or {}) do if type(q) == "string" then dados.novos[g] = q end end
        for g, s in pairs(d.saves or {}) do if type(s) == "table" and type(s.s) == "number" then dados.saves[g] = s end end
    end
end)
local function salvar() pcall(json.dump_file, ARQ, dados); pcall(json.dump_file, COPIA, dados) end
local linhas = {}
pcall(function() local v = json.load_file("coop/aleatorio_log.json"); if type(v) == "table" and #v > 3 then json.dump_file("coop/aleatorio_log_antes.json", v) end end) -- v97: o da sessao passada
local function L(m)
    linhas[#linhas + 1] = os.date("%H:%M:%S ") .. m
    if #linhas > 240 then table.remove(linhas, 41) end -- v97: as 40 primeiras ficam (dizem quando e como a semente chegou)
    if coop_log_gravar then coop_log_gravar("coop/aleatorio_log.json", linhas) end
end

local quadro = 0
local pausado = false       -- o jogo recusou as trocas: nada mais e trocado nesta sessao
local ativo = nil           -- semente da campanha aberta, ou nil (inimigos normais)
local conta_v = VERSAO      -- conta do sorteio desta campanha (a versao em que ela comecou; 4 = ate a v90)
local campanha = nil        -- guid da campanha aberta
-- v85: como o jogo funciona (lido no re4.exe): todo jogo novo passa por CampaignManager.initializeForStartingCampaign, que
-- cria um CampaignUniqueGuid novo. Carregar um save tambem passa por ela, mas de DENTRO do onApplyLoadedGameSaveData, e em
-- seguida o guid guardado volta. Entao: nasceu fora dele = jogo novo. O get_IsNewGame nao serve sozinho (o jogo desliga logo)
-- e o beginNewGameSection divide o endereco com outras funcoes (o gancho nele disparava no meio do jogo).
local recem = nil           -- { k = chave da campanha, em = os.clock(), s = semente } do jogo novo que acabou de nascer
local origem = nil          -- "novo", "save" ou nil (o mod foi aberto com o jogo ja andando)
local dentro_do_save = false
local esperando = nil       -- guid do jogo novo que ainda espera a semente do host
local avisado = {}          -- guid -> true: ja avisei que este jogo ficou de fora
local aviso, aviso_ate, aviso_cor, aviso_seg = nil, 0, 0xFF66DD66, nil
local conta = { trocados = 0, minis = 0, normais = 0, falhas = 0 }
local fila, segura, n_segura, nossos, novo_de = {}, {}, 0, {}, {}
-- v88: uma troca por inimigo, sem volta. Na v87 o componente novo se cadastrava DENTRO do createComponent, antes de o script
-- anotar que ele era nosso: entrava na fila como se fosse mais um inimigo do jogo e era trocado de novo, sem parar (14501
-- trocas em 2 minutos, ate o jogo recusar). Agora sao tres travas, e cada uma sozinha ja para o laco:
local criando = false       -- 1) o que se cadastra enquanto o script cria um componente e nosso
local criados = {}          -- 1) endereco -> true de todo componente que o script criou (ele fica preso com add_ref: o endereco nao se repete)
local feito = {}            -- 2) numero do inimigo -> ficha que ja saiu do sorteio (so vale outra vez se a area foi embora e voltou)
local vezes = {}            -- 3) objeto do nascedouro -> { inicio, trocas }: no maximo 3 em 30 s (area recarregada = objeto novo)
local ritmo, LIMITE = { em = -100, n = 0 }, 1200 -- 3) no maximo 1200 componentes criados por minuto, somando todos (a area mais cheia tem uns 100)
local difere_desde, difere_avisado = nil, false
coop_aleatorio_difere = false -- true: os dois estao com sorteios diferentes (o coop_inimigos nao copia as acoes)

-- o tempo do aviso so conta com o Leon na tela (senao ele passava durante o carregamento)
local function avisar(t, seg, cor) aviso, aviso_ate, aviso_cor, aviso_seg = t, 0, cor or 0xFF66DD66, seg or 10 end
local function no_jogo()
    local ok, r = pcall(function() return sdk.get_managed_singleton("chainsaw.CharacterManager"):call("getPlayerContextRef") ~= nil end)
    return ok and r
end
local modo, modo_em = "parado", -10
local function sessao()
    if os.clock() - modo_em > 2 then
        modo_em = os.clock()
        pcall(function() modo = (json.load_file("coop/status.json") or {}).modo or "parado" end)
    end
    return modo
end
-- { v = versao, l = opcao ligada, s = semente } do parceiro; false = ele esta numa versao sem isto; nil = sem sinal
local function dele()
    local r = coop_ler_remoto and coop_ler_remoto()
    -- o primeiro pacote depois de abrir o mod e o que ficou no disco da ultima sessao: so vale a partir do segundo
    if not r or not coop_remoto_chegou or (coop_remoto_seq or 2) < 2 or os.clock() - coop_remoto_chegou > 3 then return nil end
    if type(r.al) ~= "table" then return false end
    return { v = r.al[1], l = r.al[2] == 1, s = math.floor(tonumber(r.al[3]) or 0), f = r.al[4] == 1, k = type(r.al[5]) == "table" and r.al[5] or nil, c = tonumber(r.al[6]), n = type(r.al[7]) == "table" and r.al[7] or nil, x = type(r.al[8]) == "string" and r.al[8] or "" }
end
coop_extras = coop_extras or {}
-- v106: letras que o host tirou do sorteio deste jogo (hoje so "F", o Verdugo). Vai no save do mod e no pacote; o convidado segue o host
local function sem_letras() local s = campanha and dados.saves[campanha]; return s and type(s.x) == "string" and s.x or "" end
local function minha() return not pausado and ativo or 0 end
local parados = {}
local mantidos, trocou = {}, {}  -- mantidos: lista de numeros que ficaram normais aqui; trocou: numero -> true, nasceu de outro tipo
local tipos_diferem = false
coop_extras.al = function() return { VERSAO, dados.ligado and 1 or 0, minha(), tipos_diferem and 1 or 0, #mantidos > 0 and minha() > 0 and mantidos or {}, conta_v, { conta.trocados, conta.normais, conta.falhas }, sem_letras() } end -- v97: o setimo diz se a troca aconteceu mesmo

local function gerente(n) return sdk.get_managed_singleton("chainsaw." .. n) end
local varrer, por_ganchos
-- v111: endereco -> true de quem ja passou pelo sorteio; remexer = a seed mudou: quem ja foi trocado e ainda nao nasceu e sorteado de novo
local julgado, remexer = {}, false
local function vincular(guid, semente, motivo, conta_h)
    conta_v = conta_h and conta_h > 0 and conta_h or VERSAO
    dados.saves[guid] = { s = semente, v = conta_v, em = os.date("%Y-%m-%d %H:%M"), x = sessao() == "entrar" and (dele() or {}).x or dados.sem_verdugo and "F" or "" }
    if ativo and ativo ~= semente then -- v111: a seed deste jogo mudou para a de quem hospeda
        mantidos, trocou, parados, feito, julgado, remexer = {}, {}, {}, {}, {}, true
        conta = { trocados = 0, minis = 0, normais = 0, falhas = 0 }
    end
    esperando, ativo = nil, semente
    if recem then recem.s = semente end
    salvar()
    por_ganchos()
    L("campanha " .. guid:sub(1, 8) .. " com a semente " .. semente .. ": " .. motivo)
    avisar(TR("Inimigos aleatórios ligados neste jogo", "Random enemies are on in this game"))
    varrer()
end
local function semente_nova()
    local s = (os.time() * 1103515245 + math.floor(os.clock() * 1000003) + 12345) & 0x7FFFFFFF
    return s == 0 and 1 or s
end
-- v111: a seed do proximo jogo novo ja fica combinada antes (coop_0_semente.lua)
coop_semente_fontes = coop_semente_fontes or {}
coop_semente_fontes.al = { ligado = function() return dados.ligado and not pausado end, nova = semente_nova }
-- campanha do Leon ainda no comeco: ate o fim do capitulo 1 e sem nenhum save na maquina de escrever
local COMECO = { [20100] = true, [21000] = true, [21100] = true }
local function no_comeco()
    local ok, r = pcall(function()
        local c = gerente("CampaignManager")
        return c:call("get_SaveCount") == 0 and COMECO[c:call("get_CurrentChapter")] == true
    end)
    return ok and r
end
-- jogo novo desta sessao (ou de antes de reabrir o mod, se nenhum save foi carregado depois)
-- v97: quem entra e morreu no comeco, antes de a semente do host chegar, ainda espera por ela (o decidir confere o capitulo)
local function nasceu_aqui(guid) return dados.novos[guid] ~= nil and (origem ~= "save" or sessao() == "entrar") end
-- da para ligar no jogo aberto pelo botao do menu? volta a semente (0 = sortear aqui) ou nil
local function pode_aqui()
    if ativo or pausado or not campanha or campanha:find("^0+%-") or not no_comeco() or not no_jogo() then return nil end
    if sessao() ~= "entrar" then return dados.ligado and 0 or nil end
    local d = dele()
    return d and d.v == VERSAO and d.s > 0 and d.s or nil
end
local function decidir(guid)
    -- nos dois primeiros minutos o jogo ainda pode mostrar o capitulo da partida anterior
    if not (recem and os.clock() - recem.em < 120) and not no_comeco() then esperando = nil; return end
    if sessao() == "entrar" then
        local d = dele()
        local s = nil
        if coop_semente_do_novo then s = coop_semente_do_novo("al", d and d.v == VERSAO and d.s or 0)
        elseif d and d.s > 0 and d.v == VERSAO then s = d.s end
        if s then vincular(guid, s, "semente do host", d and d.s == s and d.c or nil); return end
        local espera = d and d.l and guid or nil
        if espera and not esperando then L("jogo novo sem a semente do host ainda") end
        esperando = espera
        return
    end
    if dados.ligado then
        vincular(guid, recem and recem.s or coop_semente_proxima and coop_semente_proxima("al") or semente_nova(), "sorteada aqui")
        if coop_semente_gasta then coop_semente_gasta("al") end
    end
end
-- v111: este jogo tem o sorteio ligado, mas com outra seed: passa para a de quem hospeda. Quem ja nasceu (ou esta no save) fica como esta
local function acertar_seed()
    if not campanha or not ativo or pausado or sessao() ~= "entrar" or not coop_semente_trocar_agora then return end
    local d = dele()
    if not d or d.v ~= VERSAO or d.s <= 0 then return end
    if d.s == ativo then coop_semente_iguais(campanha); return end
    if not coop_semente_trocar_agora("al", campanha, ativo, d.s) then return end
    L("seed diferente da de quem hospeda (" .. ativo .. "): passei para " .. d.s)
    vincular(campanha, d.s, "semente do host, trocada", d.c)
    if #fila == 0 then remexer = false end
    coop_semente_pedir_reset("a seed dos inimigos mudou")
end
local visto_em = -1
local function conferir_campanha()
    if visto_em == quadro then return end
    visto_em = quadro
    local ok, g = pcall(function() return gerente("CampaignManager"):call("get_CampaignUniqueGuid"):call("ToString()") end)
    if not ok or type(g) ~= "string" then return end
    if g ~= campanha then
        campanha, esperando = g, nil
        local s = dados.saves[g]
        ativo = s and s.s > 0 and s.s or nil
        conta_v = ativo and (tonumber(s.v) or 1) or VERSAO
        mantidos, trocou, tipos_diferem, parados, feito = {}, {}, false, {}, {}
        pausado = false -- a pausa vale para a campanha em que deu erro, nao para o resto da sessao
        conta = { trocados = 0, minis = 0, normais = 0, falhas = 0 }
        if ativo then por_ganchos(); L("campanha " .. g:sub(1, 8) .. " aberta, semente " .. ativo); varrer() end
    end
    if g:find("^0+%-") then return end
    if origem == "novo" and recem then
        -- chaves 1 a 21 = campanha do Leon (22 em diante: Separate Ways e Mercenarios, que nao entram no sorteio)
        if recem.k >= 1 and recem.k <= 21 and not dados.novos[g] then
            dados.novos[g] = os.date("%Y-%m-%d %H:%M"); salvar()
            L("jogo novo: " .. g:sub(1, 8))
        end
    elseif origem == "save" and dados.novos[g] and not (sessao() == "entrar" and (no_comeco() or not no_jogo())) then dados.novos[g] = nil; salvar() end
    if not ativo and nasceu_aqui(g) then decidir(g) end
end

-- ===== trocar um inimigo antes de ele nascer =====
-- campos que sao do momento (nao se copia) ou que cada tipo tem os seus
local PULA = {}
for _, n in ipairs({ "<StatusFlag>k__BackingField", "_HitPoint", "<Awaked>k__BackingField", "<IsUpdateDisabled>k__BackingField", "<IsInvalidateOnUpdateDisabled>k__BackingField",
    "StatusMutex", "ReferenceCounted", "RequestedReady", "CreateHeadRequestID", "CreateBodyRequestID", "RequestedSpawn", "_IsUseNoDamageCtrlFlag", "_NoDamageCtrlFlag",
    "_RandamizeMontageID", "_RandomMontageID", "_MontageID", "_FixedVoiceID", "_UniqueVoiceSettings", "_EquipWeapon", "_SubWeapon", "_isHaveItem", "_BelongingsItemSetting",
    "_ParasiteSetting", "_ParasiteAppearanceGuid", "_ParasiteAIsFixTentacleNumber", "_ParasiteAFixTentacleNumber", "_ParasiteAIsSetRandomPerf", "_ParasiteATentacleRandomTable",
    "_ParasiteTypeCSpawnParamObj", "_ParasiteTypeCSpawnParamObjArray", "_ForceParasiteAppearance", "_ParasiteAppearanceProbability" }) do PULA[n] = true end
local planos = {}
local function plano(tipo)
    if planos[tipo] then return planos[tipo] end
    local l = {}
    for _, f in ipairs(sdk.find_type_definition(tipo):get_fields()) do
        local n, ft = f:get_name(), f:get_type()
        if not f:is_static() and not PULA[n] and ft:get_full_name() ~= "via.GameObjectRef" then
            l[#l + 1] = ft:is_value_type() and { n = n, o = f:get_offset_from_base(), b = ft:get_valuetype_size() } or { n = n }
        end
    end
    planos[tipo] = l
    return l
end
local function copiar(de, para, tipo)
    for _, f in ipairs(plano(tipo)) do
        if f.b then
            local i = 0
            while i + 4 <= f.b do para:write_dword(f.o + i, de:read_dword(f.o + i)); i = i + 4 end
            while i < f.b do para:write_byte(f.o + i, de:read_byte(f.o + i)); i = i + 1 end
        else
            local v = de:get_field(f.n)
            if v ~= nil then para:set_field(f.n, v) end
        end
    end
end
-- v86: o jogo, ao abrir a area, preenche TODA lista e todo ajuste da ficha, mesmo que seja com uma lista vazia, e depois le
-- sem conferir. O componente criado aqui nasce com alguns em branco (ex.: _EjectAreaSetting_Add do colmillos): completa todos.
local refs_de = {}
local function refs(td) -- campos que apontam para outro objeto, do tipo ate os de cima (os via.* sao do motor e podem ficar vazios)
    local n = td:get_full_name()
    if refs_de[n] then return refs_de[n] end
    local l, t = {}, td
    while t and not t:get_full_name():find("^via%.") and t:get_full_name() ~= "System.Object" do
        for _, f in ipairs(t:get_fields()) do
            local ft = f:get_type()
            local fn = ft:get_full_name()
            if not f:is_static() and not ft:is_value_type() and (not fn:find("^via%.") or fn:find("%[%]$")) then l[#l + 1] = { n = f:get_name(), t = fn } end
        end
        t = t:get_parent_type()
    end
    refs_de[n] = l
    return l
end
-- v107: os ajustes que o proprio construtor cria (nao nulos) tambem podem ter uma lista nula la dentro: no Regenerador e na Iron
-- Maiden, _HomeCommingSettings nasce pronto mas sem a lista Points, e o jogo a le sem conferir quando eles voltam para o lugar
-- deles (fechava o jogo; v91 a v106). Agora desce em todo ajuste do jogo, menos componente do motor e numero de contexto.
local desce_em = {}
local function desce(o)
    local td = o:get_type_definition()
    local n = td:get_full_name()
    if desce_em[n] == nil then
        local ok = n:find("^chainsaw%.") ~= nil and not n:find("%[%]$") and n ~= "chainsaw.ContextID"
        local t = td
        while ok and t do
            if t:get_full_name():find("^via%.") then ok = false end
            t = t:get_parent_type()
        end
        desce_em[n] = ok
    end
    return desce_em[n]
end
local completar
completar = function(o, de, fundo)
    for _, f in ipairs(refs(o:get_type_definition())) do
        local ja = o:get_field(f.n)
        if ja ~= nil then
            if fundo > 0 and f.t:find("^chainsaw%.FlagCondition") then completar(ja, nil, 0)
            elseif fundo > 0 and f.t:find("^chainsaw%.") and not f.t:find("%[%]$") and desce(ja) then completar(ja, nil, fundo - 1) end
        else
            local v = de and de:get_field(f.n) or nil
            if v == nil then
                local item = f.t:match("^(.*)%[%]$")
                if item then v = sdk.create_managed_array(item, 0)
                elseif f.t == "System.String" then v = sdk.create_managed_string("")
                else
                    v = sdk.create_instance(f.t)
                    if v then pcall(v.call, v, ".ctor()") end
                end
                if not v then error("ficha sem " .. f.n) end
                v = v:add_ref()
                if not item and f.t ~= "System.String" and f.t ~= "chainsaw.ContextID" and fundo > 0 then completar(v, nil, fundo - 1) end
            end
            o:set_field(f.n, v)
            if o:get_field(f.n) == nil then error("ficha recusou " .. f.n) end
        end
    end
end
local onde = {}
local function campo_de(p, nome) -- { deslocamento, bytes } do campo, procurando nos tipos de cima
    local td = p:get_type_definition()
    local ch = td:get_full_name() .. "." .. nome
    if onde[ch] == nil then
        onde[ch] = false
        while td and onde[ch] == false do
            for _, f in ipairs(td:get_fields()) do
                if f:get_name() == nome and not f:is_static() then onde[ch] = { f:get_offset_from_base(), f:get_type():get_valuetype_size() }; break end
            end
            td = td:get_parent_type()
        end
    end
    return onde[ch] or nil
end
local function escrever(p, nome, v, fracao)
    local c = campo_de(p, nome)
    if not c then return end
    if fracao then p:write_float(c[1], v) elseif c[2] == 1 then p:write_byte(c[1], v) else p:write_dword(c[1], v) end
end
local function aplicar(p, r, veio_de_fora)
    for campo, v in pairs(r.u32) do escrever(p, campo, v) end
    for campo, v in pairs(r.f32) do escrever(p, campo, v, true) end
    for _, campo in ipairs({ "_RandamizeMontageID", "_RandomMontageID", "_FixedVoiceID", "_ParasiteSetting", "_ForceParasiteAppearance", "_ParasiteAppearanceProbability", "_IsUseNoDamageCtrlFlag" }) do escrever(p, campo, 0) end
    if familia(r.t) == "Ch1c0" then
        local papel = campo_de(p, "_RolePatternHash")
        -- papel de outro bicho nao serve para gente; e o 3243946825 deixava o zelote invencivel (visto no BioRand)
        if veio_de_fora then
            p:write_dword(papel[1], 3152132219)
            local pre = campo_de(p, "_PreFirstForceMovePatternHash") -- a entrada de outro bicho tambem nao serve
            if pre then p:write_dword(pre[1], PF) end
        elseif p:read_dword(papel[1]) == 3243946825 then p:write_dword(papel[1], 1615772969) end
    end
    -- v109: a vida original. O campo e um Nullable (1 byte "tem valor", 4 bytes depois o valor): sem valor, o jogo usa a vida dele para
    -- este tipo, neste capitulo e nesta dificuldade (se nao bater entre os dois PCs, o coop_inimigos iguala). O segundo e a do iron maiden depois de se transformar
    for _, campo in ipairs({ "_HitPoint", "_TransformedHitPoint" }) do
        local h = campo_de(p, campo)
        if h then p:write_byte(h[1], 0); p:write_dword(h[1] + 4, 0) end
    end
    -- v106: so quando o jogo ia sortear o que cai (nada marcado para este inimigo)
    if r.premio and campo_de(p, "_DropItemID") and p:read_dword(campo_de(p, "_DropItemID")[1]) & 0xFFFFFFFF == 0xFFFFFFFF then
        escrever(p, "_ShouldDropItem", 1); escrever(p, "_ShouldDropItemAtRandom", 0)
        escrever(p, "_DropItemID", r.premio[1]); escrever(p, "_DropItemCount", r.premio[2])
    end
end

local function nascedouro(go) -- o controlador que manda este inimigo nascer
    local tipo = sdk.typeof("chainsaw.CharacterSpawnController")
    local t = go:call("get_Transform")
    for _ = 1, 8 do
        if not t then return nil end
        local c = t:call("get_GameObject"):call("getComponent(System.Type)", tipo)
        if c then return c end
        t = t:call("get_Parent")
    end
end
-- v87: enquanto o antigo e o novo estao no mesmo objeto, o jogo pode listar os dois. Numa onda isso nao pode ficar: ela so
-- acaba quando o numero de nascidos bate com o tamanho da lista. O novo entra uma vez so.
local function por_nos_alvos(ctl)
    local arr = ctl:call("get_SpawnTargets")
    if arr then
        local l, visto, repetiu = {}, {}, false
        for i = 0, arr:get_size() - 1 do
            local e = arr:get_element(i)
            local n = e and novo_de[e:get_address()]
            if n then arr[i] = n; e = n end
            if e then
                local a = e:get_address()
                if visto[a] then repetiu = true else visto[a] = true; l[#l + 1] = e end
            end
        end
        if repetiu then
            local novo = sdk.create_managed_array("chainsaw.CharacterSpawnParam", #l):add_ref()
            for i, e in ipairs(l) do novo[i - 1] = e end
            ctl:set_field("<SpawnTargets>k__BackingField", novo)
        end
    end
    if ctl:get_type_definition():get_full_name() ~= "chainsaw.CharacterSpawnWaveController" then return end
    local lista = ctl:get_field("<CharacterSpawnParamList>k__BackingField")
    if not lista then return end
    local visto, i = {}, 0
    while i < lista:call("get_Count") do
        local e = lista:call("get_Item", i)
        local n = e and novo_de[e:get_address()]
        if n then lista:call("set_Item", i, n); e = n end
        local a = e and e:get_address()
        if a and visto[a] then lista:call("RemoveAt", i) else if a then visto[a] = true end; i = i + 1 end
    end
end
-- tipo do inimigo no save ("Ch1c0z2"), ou nil se ele ainda nao tem nada guardado
local function prefixo(t) return t == ALDEAO and "Ch1c0z0" or t:match("chainsaw%.(Ch%w-)SpawnParam") end
local function guardado(p)
    local db = gerente("CharacterManager"):get_field("<CharacterBackupDB>k__BackingField")
    local ctx = p:call("get_ContextID")
    if not db or not ctx or db:call("ContainsKey", ctx:call("get_Code")) ~= true then return nil end
    return db:call("get_Item", ctx:call("get_Code")):get_type_definition():get_name():match("^(Ch%w-)Backup") or "?"
end
-- v98: um ator de cutscene que um save de antes guardou como outro tipo: apaga o que o save guardou so dele, e ele nasce de
-- novo como no jogo. Morto ou fora do jogo continua como esta (senao voltaria a viver). true = apagou
local function esquecer_guardado(p)
    local ok, r = pcall(function()
        local db = gerente("CharacterManager"):get_field("<CharacterBackupDB>k__BackingField")
        local cod = p:call("get_ContextID"):call("get_Code")
        local b = db:call("get_Item", cod)
        if (tonumber(b:get_field("_HP")) or 0) <= 0 or b:get_field("_IsEliminated") == true then return false end
        for _, m in ipairs(db:get_type_definition():get_methods()) do
            if m:get_name():match("Remove$") then
                local okp, ps = pcall(function() return m:get_param_types() end)
                if okp and #ps == 1 and ps[1]:get_full_name() == "System.UInt32" then
                    pcall(function() m:call(db, cod) end)
                    if db:call("ContainsKey", cod) ~= true then return true end
                end
            end
        end
        return false
    end)
    return ok and r == true
end
-- v86: a ficha que o jogo entrega quando pedem o numero deste inimigo
local function cadastrado(ctx) return gerente("CharacterManager"):call("getSpawnParamRef", ctx) end
local function mesma(a, b) return a ~= nil and b ~= nil and a:get_address() == b:get_address() end
local function existe(o) return o:read_qword(0x10) ~= 0 end -- falso quando a area foi embora e levou o componente
-- pode trocar este? volta o sorteio, ou nil e o motivo. As regras de quem pode virar o que sao da TABELA e da FICA
local function avaliar(p)
    -- sobra de uma area que ja foi embora (ficha ainda no cadastro, componente morto): qualquer leitura nele da erro
    if not existe(p) then return nil, "ja foi embora" end
    local go = p:call("get_GameObject")
    if not go then return nil, "sumiu" end
    local tn = p:get_type_definition():get_full_name()
    local eu = ORIGINAL[tn]
    if not eu then return nil, "tipo" end
    if PROIBIDO[tn] or CHEFE[p:call("get_CharacterKindID")] then return nil, "chefe" end
    -- so o "pronto" (RequestedReady) nao conta: ele so diz que a area esta perto, e nada foi criado ainda
    if p:get_field("RequestedSpawn") or p:get_field("CreateBodyRequestID") ~= -1 or p:get_field("CreateHeadRequestID") ~= -1 then
        -- v113: o script abriu de novo (Reset scripts) com ele ja em jogo: se o componente nao e o do mapa, ele E um trocado nosso. Antes
        -- entrava na lista dos que "ficaram como no jogo": os outros achavam que ele era de outro tipo, e um minichefe trocado contava
        -- como chefe de verdade
        local okj, ja = pcall(function()
            local ctx = p:call("get_ContextID")
            if not ctx or not mesma(cadastrado(ctx), p) then return false end
            local f = permitidas(tostring(go:call("ToString()")):match("@([%x%-]+)%]") or "")
            if not f or f[1] == eu.g then return false end
            local id = ctx:call("ToString()")
            if not trocou[id] then
                local ctl = nascedouro(go)
                local tc = ctl and ctl:get_type_definition():get_full_name()
                local onda = ctl ~= nil and tc ~= "chainsaw.CharacterSpawnController" and (tc == "chainsaw.CharacterSpawnPointController" and "grupo" or true)
                local r = sortear3(ativo, id, p:get_field("_StageID"), f[2], f[1], onda, conta_v, sem_letras())
                if not (r and prefixo(r.t) == prefixo(tn)) then r = do_save(ativo, id, p:get_field("_StageID"), prefixo(tn), conta_v) end
                feito[id] = p
                trocou[id] = { c = r and r.c or eu.g, onda = onda, k = KIND[f[1]] }
            end
            return true
        end)
        return nil, okj and ja and "ja trocado" or "ja nasceu"
    end
    local ctx = p:call("get_ContextID")
    if not ctx then return nil, "sem numero" end
    if not mesma(cadastrado(ctx), p) then return nil, "numero repetido" end
    local id = ctx:call("ToString()")
    local ja = feito[id]
    if not remexer and criados[p:get_address()] or (ja and existe(ja)) then return nil, "ja sorteado" end
    local ctl = nascedouro(go)
    local tc = ctl and ctl:get_type_definition():get_full_name()
    -- na onda e no grupo que vai repondo gente (CharacterSpawnPointController), o proximo so vem quando um destes morre
    local onda = ctl ~= nil and tc ~= "chainsaw.CharacterSpawnController" and (tc == "chainsaw.CharacterSpawnPointController" and "grupo" or true)
    local f, motivo = permitidas(tostring(go:call("ToString()")):match("@([%x%-]+)%]") or "")
    -- o script foi recarregado com o jogo aberto: este aqui ja e o trocado
    local de_novo = remexer and f and f[1] ~= eu.g and guardado(p) == nil -- v111: outra seed, e este ainda nao nasceu: sorteia de novo
    if f and f[1] ~= eu.g and not de_novo then
        feito[id] = p
        local okc, ec = pcall(completar, p, nil, 3) -- v107: trocado por uma versao de antes, sem as listas de dentro
        if not okc then L("completar " .. id .. ": " .. tostring(ec):sub(1, 120)) end
        if not trocou[id] then
            local r = sortear3(ativo, id, p:get_field("_StageID"), f[2], f[1], onda, conta_v, sem_letras())
            if not (r and prefixo(r.t) == prefixo(tn)) then r = do_save(ativo, id, p:get_field("_StageID"), prefixo(tn), conta_v) end
            trocou[id] = { c = r and r.c or eu.g, onda = onda, k = KIND[f[1]] }
        end
        return nil, "ja trocado"
    end
    local r = f and sortear3(ativo, id, p:get_field("_StageID"), f[2], f[1], onda, conta_v, sem_letras())
    -- o save guarda a vida de cada inimigo num formato do tipo dele: quem ja esta guardado continua do tipo guardado
    local nb, pm = guardado(p), prefixo(tn)
    if nb and not (r and prefixo(r.t) == nb) then
        if nb == pm then return nil, "guardado como o original" end
        if nb == "Ch1f2z0" and r and sem_letras():find("F", 1, true) then
            local limpo = esquecer_guardado(p)
            L(id .. " era um Verdugo no save e o Verdugo foi desligado" .. (limpo and ": sorteado de novo" or ": continua"))
            if limpo then nb = nil end
        end
        if not nb then
        elseif motivo == "ator de uma cutscene" then
            local limpo = esquecer_guardado(p)
            L(id .. " e ator de uma cutscene e o save guardava como " .. nb .. (limpo and ": voltou a ser o do jogo" or ": continua trocado"))
            if limpo then return nil, motivo end
        end
        if nb then
            r = do_save(ativo, id, p:get_field("_StageID"), nb, conta_v)
            if not r then return nil, "guardado como outro tipo" end
        end
    elseif not nb then
        if not f then return nil, motivo end
        if p:call("checkDropKeyItem()") == true then return nil, "item da historia" end
        if not ctl then return nil, "sem controlador" end
        if not r then return nil, "nada combina" end
    end
    r.onda, r.ctl, r.go, r.fam, r.id, r.k = onda, ctl, go, eu.f, id, de_novo and KIND[f[1]] or eu.k
    r.de_novo = de_novo and f[1] ~= r.c or nil
    return r
end
local function soltar(a) if segura[a] then segura[a] = nil; n_segura = n_segura - 1 end end
local function prender(a) if not segura[a] then segura[a] = true; n_segura = n_segura + 1 end end
local seguidas = 0
-- (julgado, v97: trocado, normal ou recusado: a repescagem nao olha de novo)
-- fica como no jogo. Mas se o save guarda este inimigo como OUTRO tipo (ja tinha sido trocado), nascer como o original
-- travaria o jogo: ele fica sem nascer.
local function largar(x)
    x.fim = true
    if not existe(x.p) then soltar(x.a); return end
    local ok, nb = pcall(guardado, x.p)
    if ok and nb and nb ~= prefixo(x.p:get_type_definition():get_full_name()) then L("sem nascer: guardado como " .. nb); return end
    soltar(x.a)
end
-- v88: as duas contas que param qualquer laco, mesmo que apareca outra causa. true = pode criar mais um componente
local function pode_criar(id, go)
    local agora = os.clock()
    local a = go:get_address()
    local v = vezes[a]
    if not v or agora - v.em > 30 then v = { em = agora, n = 0 }; vezes[a] = v end
    if v.n >= 3 then
        if v.n == 3 then v.n = 4; L("limite: " .. id .. " ja foi trocado 3 vezes em 30 s, fica como esta") end
        return false
    end
    if agora - ritmo.em > 60 then ritmo.em, ritmo.n = agora, 0 end
    if ritmo.n >= LIMITE then
        if not pausado then
            pausado = true
            L("limite: " .. ritmo.n .. " trocas em um minuto, parei de trocar nesta sessao")
            avisar(TR("Inimigos aleatórios pausados: trocas demais ao mesmo tempo", "Random enemies paused: too many swaps at once"), 10, 0xFF5A5AE6)
        end
        return false
    end
    v.n, ritmo.n = v.n + 1, ritmo.n + 1
    return true
end
local function contar(r) seguidas = 0; conta.trocados = conta.trocados + 1; if r.mini then conta.minis = conta.minis + 1 end end

local motivos = {} -- por que ficaram como no jogo (vai no registro)
local function comecar(x)
    local r, motivo
    julgado[x.a] = true
    if pausado then motivo = "pausado" else r, motivo = avaliar(x.p) end
    local meu = r and x.p:get_type_definition():get_full_name()
    local mesmo = r and (meu == r.t or (r.t == ALDEAO and meu == "chainsaw.Ch1c0z0SpawnParam"))
    if r and not mesmo and not r.ctl then r, motivo = nil, "sem controlador" end
    if r and not mesmo and not pode_criar(r.id, r.go) then r, motivo = nil, "limite" end
    if not r then
        conta.normais = conta.normais + 1
        local okc, tc = pcall(function() local c = nascedouro(x.p:call("get_GameObject")); return c and c:get_type_definition():get_name() end)
        local ch = motivo .. " [" .. (okc and tc or "sem controlador") .. "]"
        motivos[ch] = (motivos[ch] or 0) + 1
        if (motivo == "ja nasceu" or motivo == "guardado como o original") and #mantidos < 80 then
            local okm, id = pcall(function() return x.p:call("get_ContextID"):call("ToString()") end)
            if okm and type(id) == "string" then mantidos[#mantidos + 1] = id end
        end
        largar(x)
        return
    end
    if mesmo then
        feito[r.id] = x.p
        aplicar(x.p, r, false)
        if r.de_novo then trocou[r.id] = { c = r.c, onda = r.onda, k = r.k } end
        contar(r); x.fim = true; soltar(x.a)
        if r.onda then conta.ondas = (conta.ondas or 0) + 1 end
        return
    end
    if PROIBIDO[r.t] then error("chefe sorteado: " .. r.t) end -- nao acontece; garantia
    criando = true
    local okc, n = pcall(function() return r.go:call("createComponent(System.Type)", sdk.typeof(r.t)) end)
    criando = false
    if not okc or not n then -- o jogo as vezes nao tem um componente livre desse tipo na hora: tenta de novo daqui a pouco
        x.vezes = (x.vezes or 0) + 1
        vezes[r.go:get_address()].n = vezes[r.go:get_address()].n - 1
        if x.vezes < 4 then x.espera = os.clock() + 1.5; return end
        if #mantidos < 80 then mantidos[#mantidos + 1] = r.id end
        error("createComponent " .. r.t .. ", 4 tentativas")
    end
    n = n:add_ref()
    criados[n:get_address()] = true
    x.n, x.r, x.q = n, r, quadro
    nossos[n:get_address()] = true
    if n:get_field("StatusMutex") == nil then n:call(".ctor()") end
    copiar(x.p, n, "chainsaw.CharacterSpawnParam")
    copiar(x.p, n, "chainsaw.EnemySpawnParam")
    local gente = r.fam == "Ch1c0" and familia(r.t) == "Ch1c0"
    if gente then copiar(x.p, n, ALDEAO) end
    completar(n, gente and x.p or nil, 3)
    aplicar(n, r, r.fam ~= "Ch1c0")
    -- v86: o cadastro do jogo recusa uma segunda ficha com o mesmo numero (Dictionary.Add), e o personagem nasce com a que
    -- estiver la. Na v85 ficava a do original: o colmillos nascia com a ficha de um aldeao e o jogo travava.
    gerente("CharacterManager"):call("unregisterSpawnParam", x.p)
    prender(n:get_address()) -- o novo so nasce depois de conferido no cadastro
    novo_de[x.a] = n
    por_nos_alvos(r.ctl)
end
local function terminar(x)
    local p, n = x.p, x.n
    if not existe(p) or not existe(n) then -- a area foi embora no meio da troca: nada a fazer, ela volta como o jogo guardou
        novo_de[x.a] = nil
        nossos[n:get_address()] = nil
        soltar(n:get_address()); soltar(x.a); x.fim = true
        return
    end
    if x.passo == nil then
        if n:get_field("<Awaked>k__BackingField") ~= true then
            if quadro - x.q > 600 then error("o novo nao acordou") end
            return
        end
        por_nos_alvos(x.r.ctl)
        local cm, ctx = gerente("CharacterManager"), n:call("get_ContextID")
        if not mesma(cadastrado(ctx), n) then
            cm:call("unregisterSpawnParam", n) -- tira o que estiver com este numero
            nossos[n:get_address()] = true
            cm:call("registerSpawnParam", n)
            nossos[n:get_address()] = nil
            if not mesma(cadastrado(ctx), n) then error("o cadastro nao aceitou a ficha nova") end
        end
        -- v111: 8 = cancelado. O jogo liga isto quando a area esta pausada (onUpdateDisabled) e so desliga (onUpdateEnabled) se foi ele
        -- quem anotou, em outro campo. Copiado para a ficha nova sem a anotacao, o inimigo nunca mais nascia: em 26/12 os 13 primeiros
        -- trocados do jogo do convidado (001803DA, 001800C9, 001800C7...) nao apareceram nele, e apareceram no de quem hospedava.
        -- Entao: espera a area voltar (ate 3 s) e nunca copia o cancelado que era so da pausa.
        local da_pausa = p:get_field("<IsUpdateDisabled>k__BackingField") == true and p:get_field("<IsInvalidateOnUpdateDisabled>k__BackingField") == true
        if da_pausa and quadro - x.q < 180 then return end
        soltar(n:get_address())
        local fl = p:call("get_StatusFlag")
        if da_pausa then fl = fl & ~8 end
        if p:get_field("ReferenceCounted") == true then p:call("delRef()") end
        p:call("set_RoleType", 0)
        p:call("set_StatusFlag", 0)
        p:set_field("_ContextID", nil) -- senao, ao sumir, ele tiraria o novo do cadastro
        n:call("set_StatusFlag", n:call("get_StatusFlag") | fl)
        contar(x.r)
        feito[x.r.id] = n
        trocou[x.r.id] = { c = x.r.c, onda = x.r.onda, k = x.r.k }
        if x.r.onda then conta.ondas = (conta.ondas or 0) + 1 end
        L(x.r.id .. " " .. p:get_type_definition():get_name() .. " > " .. x.r.t:match("chainsaw%.(.*)") .. " (" .. x.r.c .. ")" .. (x.r.onda and " onda" or ""))
        x.passo = quadro
    elseif quadro - x.passo >= 3 then
        por_nos_alvos(x.r.ctl)
        p:call("destroy(via.Component)", p) -- o objeto fica so com o componente novo
        novo_de[x.a] = nil
        x.fim = true; soltar(x.a)
    end
end
local function desistir(x, e)
    conta.falhas, seguidas = conta.falhas + 1, seguidas + 1
    L("falhou: " .. tostring(e):sub(1, 200))
    pcall(function() if x.n then x.n:call("set_RoleType", 0); x.n:call("set_StatusFlag", 0) end end)
    if x.n then
        nossos[x.n:get_address()] = nil
        soltar(x.n:get_address())
        local ok, e2 = pcall(function() -- devolve o cadastro ao original
            local cm, ctx = gerente("CharacterManager"), x.p:call("get_ContextID")
            local atual = ctx and cadastrado(ctx)
            if ctx and existe(x.p) and (atual == nil or mesma(atual, x.n)) then
                if atual then cm:call("unregisterSpawnParam", x.p) end
                nossos[x.a] = true
                cm:call("registerSpawnParam", x.p)
                nossos[x.a] = nil
            end
            x.n:set_field("_ContextID", nil) -- senao, ao sumir, ele tiraria o original do cadastro
        end)
        if not ok then L("devolver: " .. tostring(e2):sub(1, 120)) end
    end
    novo_de[x.a] = nil
    largar(x)
    if seguidas >= 5 and not pausado then
        pausado = true
        L("5 falhas seguidas: parei de trocar nesta sessao")
        avisar(TR("Inimigos aleatórios pausados: o jogo recusou as trocas", "Random enemies paused: the game refused the swaps"), 10, 0xFF5A5AE6)
    end
end
local conferido, vivos_em = {}, 0
-- para os outros arquivos do mod: a classe (letra) de um inimigo trocado, pelo numero do nascedouro; nil = como no jogo
function coop_aleatorio_classe(id) local t = trocou[id]; return t and t.c or nil end
local function pausa()
    local ok, v = pcall(function() return sdk.get_managed_singleton("share.PauseManager"):call("isPaused()") == true or gerente("GuiManager"):call("get_IsPlayingEvent") == true end)
    return ok and v
end
-- v87: um trocado que nao sai do lugar. Perto do Leon, por 30 s: vai para o registro (com o lugar, para achar a causa).
-- Bicho ou minichefe de uma onda, longe do Leon, parado e sem levar dano por 75 s: ele nao tem como chegar (muro, escada), e a
-- onda nunca acabaria: morre. So no jogo de quem hospeda; no do parceiro ele morre pelo mesmo caminho de sempre.
-- Quem o parceiro comanda (coop_inimigos v87, coop_estado) nao e tirado por aqui: parado neste PC pode ser so o que chega dele.
-- Depois dos 30 s a conta para enquanto ele comanda e continua de onde estava quando voltar para ca (sem zerar: com a
-- internet ruim o comando vai e volta, e a onda ficaria presa).
local function do_parceiro(id)
    if type(coop_estado) ~= "function" then return false end
    local ok, S = pcall(coop_estado)
    local s = ok and type(S) == "table" and S[id]
    return type(s) == "table" and s.dono == "ele"
end
local function olhar_parado(c, id, t, dt)
    local go, hp = c:call("get_BodyGameObject"), c:call("get_HitPoint")
    if not go or not hp or hp:call("get_IsLive") ~= true then parados[id] = nil; return end
    local p, v = go:call("get_Transform"):call("get_Position"), hp:call("get_CurrentHitPoint")
    local s = parados[id]
    if not s or s.v ~= v or (p.x - s.x) ^ 2 + (p.y - s.y) ^ 2 + (p.z - s.z) ^ 2 > 0.5 then parados[id] = { x = p.x, y = p.y, z = p.z, v = v, n = 0 }; return end
    local antes = s.n
    s.n = s.n + dt
    if s.n > 30 and do_parceiro(id) then s.n = math.max(antes, 30) end
    local trinta, preso = antes < 30 and s.n >= 30, antes < 75 and s.n >= 75
    if not trinta and not preso then return end
    local eu = gerente("CharacterManager"):call("getPlayerContextRef"):call("get_BodyGameObject"):call("get_Transform"):call("get_Position")
    local dist = math.sqrt((p.x - eu.x) ^ 2 + (p.y - eu.y) ^ 2 + (p.z - eu.z) ^ 2)
    if trinta then
        if dist < 40 then L(string.format("parado ha 30 s: %s (%s) em %.1f %.1f %.1f, a %.0f m%s", id, t.c, p.x, p.y, p.z, dist, t.onda and ", onda" or "")) end
    elseif t.onda and not SO_GENTE[t.c] and dist > 12 and sessao() ~= "entrar" then
        if coop_corpo_estado and coop_corpo_estado(go, true) == "cru" then s.n = antes; return end -- v117: o corpo dele ainda nem comecou: espera
        L(string.format("preso longe da luta: %s (%s) a %.0f m, tirado para a onda andar", id, t.c, dist))
        hp:call("set_CurrentHitPoint", 0)
        pcall(function() go:call("getComponent(System.Type)", sdk.typeof("chainsaw.HitController")):call("checkKill", 0) end)
    end
end
local function conferir_vivos()
    if not next(trocou) then return end
    local l = gerente("CharacterManager"):call("get_EnemyContextList")
    local em_pausa, dt = pausa(), math.min(2, os.clock() - vivos_em)
    vivos_em = os.clock()
    for i = 0, l:call("get_Count") - 1 do
        local c = l:call("get_Item", i)
        local id = c and c:call("get_SpawnerID"):call("ToString()")
        if id and trocou[id] and not em_pausa then pcall(olhar_parado, c, id, trocou[id], dt) end
        if id and trocou[id] and not conferido[campanha .. id] then
            local tipo, f = c:get_type_definition():get_name():match("^(Ch%w-)Context"), c:call("get_CharacterSpawnParam")
            local ficha = f and prefixo(f:get_type_definition():get_full_name()) or "nenhuma"
            conferido[campanha .. id] = true
            local ok, vida = pcall(function() return c:call("get_HitPoint"):call("get_DefaultHitPoint") end)
            L("nasceu " .. id .. " " .. tostring(tipo) .. " com a ficha " .. ficha .. ", vida " .. tostring(ok and vida or "?"))
            if ficha ~= tipo and not pausado then
                pausado = true
                L("ficha errada: parei de trocar nesta sessao")
                avisar(TR("Inimigos aleatórios pausados: um inimigo nasceu errado", "Random enemies paused: an enemy spawned wrong"), 10, 0xFF5A5AE6)
            end
        end
    end
end
-- v111: um trocado cancelado que nunca nasceu neste jogo (sem personagem e sem nada guardado) volta a poder nascer. Serve tambem para
-- quem ja estava assim quando o script abriu (Reset scripts no meio do jogo): antes nada tirava ele disso.
local curados = {}
function coop_descancelar(p) -- true = estava cancelado sem motivo, e agora pode nascer
    if not existe(p) or p:call("get_StatusFlag") & 8 == 0 then return false end
    if p:get_field("<IsUpdateDisabled>k__BackingField") == true then return false end -- a area esta pausada: o jogo mesmo tira depois
    if p:get_field("RequestedSpawn") == true then return false end
    local cm, ctx = gerente("CharacterManager"), p:call("get_ContextID")
    if not ctx or not mesma(cadastrado(ctx), p) or cm:call("getContextRef", ctx) ~= nil or guardado(p) then return false end
    p:call("invalidateSpawn", false)
    return p:call("get_StatusFlag") & 8 == 0
end
local curar_i = nil
local function curar() -- no maximo 12 por vez, duas vezes por segundo
    if #fila > 0 or not no_jogo() then return end
    for _ = 1, 12 do
        local id, p = next(feito, curar_i ~= nil and feito[curar_i] ~= nil and curar_i or nil)
        curar_i = id
        if not id then return end
        if (curados[campanha .. id] or 0) < 3 and trocou[id] and not conferido[campanha .. id] then
            local ok, v = pcall(coop_descancelar, p)
            if ok and v then
                curados[campanha .. id] = (curados[campanha .. id] or 0) + 1
                L("estava cancelado sem nunca ter nascido, liberado: " .. id)
            end
        end
    end
end
-- v87: com o Leon na tela, no maximo 1,5 ms de trocas por quadro (o resto espera o quadro seguinte, e quem espera nao nasce);
-- na tela de carregamento pode ir mais rapido. Uma area que abre com o jogo andando nao da mais um tranco.
local function trabalhar()
    if #fila == 0 then return end
    pcall(conferir_campanha) -- a campanha pode ter mudado no mesmo quadro
    local novas, resta = 0, {}
    local t0, limite = os.clock(), no_jogo() and 0.0015 or 0.008
    for _, x in ipairs(fila) do
        if not x.fim then
            local feito, e = true, nil
            if x.n then feito, e = pcall(terminar, x)
            elseif not ativo then x.fim = true; soltar(x.a)
            elseif x.espera and os.clock() < x.espera then -- ainda nao
            elseif novas == 0 or (novas < 12 and os.clock() - t0 < limite) then novas = novas + 1; feito, e = pcall(comecar, x) end
            if not feito then pcall(desistir, x, e) end
        end
        if not x.fim then resta[#resta + 1] = x end
    end
    fila = resta
    if #fila == 0 then
        remexer = false
        local m = {}
        for k, v in pairs(motivos) do m[#m + 1] = k .. " " .. v end
        table.sort(m)
        motivos = {}
        L(string.format("area pronta: %d trocados ate agora (%d minichefes, %d de ondas), %d normais, %d falhas. Agora ficaram normais: %s", conta.trocados, conta.minis, conta.ondas or 0, conta.normais, conta.falhas, table.concat(m, ", ")))
    end
end
local function enfileirar(p, a)
    local tn = p:get_type_definition():get_full_name()
    if criando or (criados[a] and not remexer) or nossos[a] or PROIBIDO[tn] or not ORIGINAL[tn] or not existe(p) then return end
    prender(a)
    fila[#fila + 1] = { p = p:add_ref(), a = a }
end
-- inimigos que a area ja tinha quando a semente chegou (so os que ainda nao nasceram).
-- v97: duas buscas, o cadastro do jogo e, se ele falhar ou vier vazio, a cena. Quem entra num jogo ja comecado depende so
-- disto: os ganchos so pegam quem se cadastra depois. E ela se repete (repescagem) enquanto o jogo anda, entao ninguem fica
-- de fora por causa do momento em que a semente chegou.
local erro_busca = {}
local function do_cadastro()
    local l = {}
    for _, it in ipairs(gerente("CharacterManager"):call("get_CharacterSpawnParamDB"):get_field("_entries"):get_elements()) do
        local p = it:get_field("value")
        if p then l[#l + 1] = p end
    end
    return l
end
local function da_cena()
    local cena = sdk.call_native_func(sdk.get_native_singleton("via.SceneManager"), sdk.find_type_definition("via.SceneManager"), "get_CurrentScene()")
    local c = cena and cena:call("findComponents(System.Type)", sdk.typeof("chainsaw.EnemySpawnParam"))
    return c and c:get_elements() or {}
end
local function buscar(nome, f)
    local ok, l = pcall(f)
    if ok then return l end
    if not erro_busca[nome] then erro_busca[nome] = true; L("busca pelo " .. nome .. ": " .. tostring(l):sub(1, 160)) end
    return {}
end
varrer = function(repescagem)
    local na_fila, novos, achou, de = {}, 0, 0, "cadastro"
    for _, x in ipairs(fila) do na_fila[x.a] = true end
    local l = buscar(de, do_cadastro)
    if #l == 0 and (not repescagem or no_jogo()) then de = "cena"; l = buscar(de, da_cena) end
    for _, p in ipairs(l) do
        pcall(function()
            local a = p:get_address()
            achou = achou + 1
            if na_fila[a] or (repescagem and julgado[a]) then return end
            local antes = #fila
            enfileirar(p, a)
            novos = novos + #fila - antes
        end)
    end
    if not repescagem or novos > 0 then L((repescagem and "repescagem" or "busca") .. " pelo " .. de .. ": " .. achou .. " fichas, " .. novos .. " para o sorteio") end
end
-- 2, 5 e 10 s depois de a semente chegar, e depois a cada 15 s (custa 1 ms)
local repesca, repesca_n, repesca_c = 0, 0, nil
local function repescar()
    if repesca_c ~= campanha .. ativo then repesca_c, repesca_n, repesca = campanha .. ativo, 0, os.clock() + 2; return end
    if pausado or #fila > 0 or os.clock() < repesca or not no_jogo() then return end
    repesca_n = repesca_n + 1
    repesca = os.clock() + (repesca_n == 1 and 3 or repesca_n == 2 and 5 or 15)
    varrer(true)
end

-- os ganchos so entram quando existe algum jogo com sorteio (ou a opcao esta ligada): sem isso, custo zero
local ganchos = false
local erro_conta = false
local function numero_de(v) -- um enum pode vir como numero ou embrulhado
    if type(v) == "number" then return v end
    for _, n in ipairs({ "value__", "m_value", "mValue" }) do
        local ok, x = pcall(v.get_field, v, n)
        if ok and type(x) == "number" then return x end
    end
end
local function conta_tipo(contador, tipo) -- o contador de mortos conta este tipo?
    local l = contador:get_field("_CountTargetIDs")
    if not l then return false end
    local arr = l:get_type_definition():get_full_name():find("%[%]$") ~= nil
    tipo = numero_de(tipo)
    for i = 0, (arr and l:get_size() or l:call("get_Count")) - 1 do
        local v = numero_de(arr and l:get_element(i) or l:call("get_Item", i))
        if v == nil then error("tipo do contador ilegivel") end
        if v == tipo then return true end
    end
    return false
end
por_ganchos = function()
    if ganchos then return end
    ganchos = true
    local ok, e = pcall(function()
        local tp = sdk.find_type_definition("chainsaw.CharacterSpawnParam")
        sdk.hook(sdk.find_type_definition("chainsaw.CharacterManager"):get_method("registerSpawnParam"), function(args)
            local a = sdk.to_int64(args[3])
            if criando or criados[a] then nossos[a] = nil; return end -- v88: um componente nosso, em qualquer momento
            if segura[a] and not nossos[a] then soltar(a) end
            julgado[a] = nil
            pcall(conferir_campanha)
            if nossos[a] then nossos[a] = nil; return end -- o componente novo se cadastrando
            if not ativo then return end
            pcall(function() enfileirar(sdk.to_managed_object(args[3]), a) end)
        end, function(r) return r end)
        -- enquanto a troca nao termina, o original espera (o jogo tenta de novo no quadro seguinte)
        for _, m in ipairs({ "updateSpawn", "updateReady" }) do
            sdk.hook(tp:get_method(m), function(args)
                if n_segura > 0 and segura[sdk.to_int64(args[2])] then return sdk.PreHookResult.SKIP_ORIGINAL end
            end, function(r) return r end)
        end
        -- v89: varios lugares (a praca, a cabana, a ilha) contam os mortos pelo TIPO: "15 aldeoes". Um zelote no lugar de um
        -- aldeao nao contava, e o reforco ou a porta nao vinha. O trocado conta como o inimigo que estava ali, e so como ele.
        local soltou = nil
        sdk.hook(sdk.find_type_definition("chainsaw.DeadEnemyCounter"):get_method("notifyDead"), function(args)
            soltou = nil
            if not next(trocou) then return end
            local ok2, pula = pcall(function()
                local c = sdk.to_managed_object(args[3])
                local tr = trocou[c:call("get_SpawnerID"):call("ToString()")]
                if not tr or not tr.k then return end
                local este = sdk.to_managed_object(args[2])
                if este:get_field("_HasCountTargetIDs") ~= true then return end
                local era, agora = conta_tipo(este, tr.k), conta_tipo(este, c:call("get_KindID"))
                if era == agora then return end
                if not era then return true end
                este:set_field("_HasCountTargetIDs", false)
                soltou = este
            end)
            if not ok2 and not erro_conta then erro_conta = true; L("conta de mortos: " .. tostring(pula):sub(1, 200)) end
            if ok2 and pula then return sdk.PreHookResult.SKIP_ORIGINAL end
        end, function(r)
            if soltou then local e = soltou; soltou = nil; pcall(e.set_field, e, "_HasCountTargetIDs", true) end
            return r
        end)
        local dono = nil
        sdk.hook(sdk.find_type_definition("chainsaw.CharacterSpawnController"):get_method("updateSpawnTargets"), function(args)
            dono = next(novo_de) and args[2] or nil
        end, function(r)
            if dono then local d = dono; dono = nil; pcall(function() por_nos_alvos(sdk.to_managed_object(d)) end) end
            return r
        end)
    end)
    L("ganchos: " .. (ok and "ok" or tostring(e)))
end
do
    local ok, e = pcall(function()
        local t = sdk.find_type_definition("chainsaw.CampaignManager")
        sdk.hook(t:get_method("onApplyLoadedGameSaveData"), function(args) dentro_do_save, origem, recem = true, "save", nil end,
            function(r) dentro_do_save = false; return r end)
        sdk.hook(t:get_method("initializeForStartingCampaign"), function(args)
            if dentro_do_save then return end
            recem, origem = { k = sdk.to_int64(args[3]) & 0xFFFFFFFF, em = os.clock() }, "novo"
            por_ganchos()
        end, function(r)
            -- o guid novo ja existe aqui, antes de qualquer inimigo se cadastrar
            if origem == "novo" and recem then visto_em = -1; pcall(conferir_campanha) end
            return r
        end)
    end)
    if not ok then L("ganchos de jogo novo: " .. tostring(e)) end
end
if dados.ligado or next(dados.saves) then por_ganchos() end
re.on_pre_application_entry("UpdateBehavior", function() if #fila > 0 then trabalhar() end end)

-- v97: o registro daqui mostra o jogo dele: quantos trocou, e cada inimigo que la e de outro tipo
local dele_txt, dele_em, dele_dito, tipo_dito = nil, 0, nil, {}
local function anotar_parceiro(d)
    local t = d and "semente " .. tostring(d.s) .. (d.n and ", " .. tostring(d.n[1]) .. " trocados, " .. tostring(d.n[2]) .. " normais, " .. tostring(d.n[3]) .. " falhas" or "") .. (d.k and ", " .. #d.k .. " ja tinham aparecido" or "") or d == false and "versao sem sorteio" or "sem sinal"
    if t ~= dele_txt then dele_txt, dele_em = t, os.clock() end
    if dele_txt ~= dele_dito and os.clock() - dele_em > 3 then dele_dito = dele_txt; L("no jogo do parceiro: " .. dele_txt) end
    if not ativo or not d or type(coop_estado) ~= "function" then return end
    for id, e in pairs((coop_estado())) do
        local ch = campanha .. id
        if e.k and e.k_dele and e.k ~= e.k_dele and tipo_dito[ch] ~= e.k_dele then
            tipo_dito[ch] = e.k_dele
            L("tipo diferente: " .. id .. " aqui " .. tostring(e.k) .. ", no parceiro " .. tostring(e.k_dele))
        end
    end
end
re.on_frame(function()
    quadro = quadro + 1
    dentro_do_save = false -- garantia: o jogo nunca desenha um quadro no meio dela
    if quadro % 30 == 0 then
        pcall(conferir_campanha)
        pcall(acertar_seed)
        if ativo then pcall(repescar); pcall(conferir_vivos); pcall(curar) end
        -- ligou a opcao com o jogo ja comecado e o mod nao viu ele nascer: diz onde ligar
        if campanha and not avisado[campanha] and quadro > 300 and origem ~= "save" and pode_aqui() then
            avisado[campanha] = true
            avisar(TR("Este jogo já tinha começado. Para sortear os inimigos nele: F10 > Inimigos", "This game had already started. To shuffle its enemies: F10 > Enemies"), 12, 0xFF66CCEE)
        end
        local d = dele()
        if ativo or dados.ligado then pcall(anotar_parceiro, d) end
        local sementes = d ~= nil and ((d and d.s or 0) ~= minha() or (minha() > 0 and d and (d.v ~= VERSAO or math.max(4, d.c or 0) ~= math.max(4, conta_v)))) and campanha ~= nil
        tipos_diferem = false
        if d and d.k and ativo then
            local alvo = nil
            for _, id in ipairs(d.k) do if trocou[id] then alvo = alvo or {}; alvo[id] = true end end
            if alvo then
                pcall(function()
                    local l = gerente("CharacterManager"):call("get_EnemyContextList")
                    for i = 0, l:call("get_Count") - 1 do
                        if alvo[l:call("get_Item", i):call("get_SpawnerID"):call("ToString()")] then tipos_diferem = true; break end
                    end
                end)
            end
        end
        -- v106: o host ligou ou desligou o Verdugo no meio do jogo
        if ativo and d and d.v == VERSAO and sessao() == "entrar" and not sementes and d.x ~= sem_letras() then dados.saves[campanha].x = d.x; salvar() end
        coop_aleatorio_difere = sementes or tipos_diferem or (d and d.f) or false
        -- um demora meio segundo para receber a semente do outro: so avisa se continuar diferente
        if not sementes then difere_desde, difere_avisado = nil, false
        else
            difere_desde = difere_desde or os.clock()
            if not difere_avisado and os.clock() - difere_desde > 5 then
                difere_avisado = true
                L("sorteios diferentes: meu " .. tostring(ativo) .. " (v" .. VERSAO .. "), dele " .. tostring(d and d.s) .. " (v" .. tostring(d and d.v) .. ")")
                avisar(TR("Vocês estão com inimigos diferentes. Veja F10 > Inimigos.", "You two have different enemies. See F10 > Enemies."), 8, 0xFF66CCEE)
            end
        end
    end
    if aviso_seg and quadro % 10 == 0 and no_jogo() then aviso_ate, aviso_seg = os.clock() + aviso_seg, nil end
    if aviso and os.clock() < aviso_ate then draw.text(aviso, 20, 436, aviso_cor) end
end)

-- ===== menu (F10 > Inimigos) =====
function coop_aleatorio_menu(U)
    U.cartao("ini_aleat", TR("Inimigos aleatórios", "Random enemies"), function()
        local d = dele()
        local convidado = sessao() == "entrar"
        if convidado then
            U.info(d and d.l and TR("Quem hospeda ligou. Vale quando os dois começam um jogo novo.", "The host turned this on. It applies when you both start a new game.")
                or TR("Só quem hospeda liga esta opção.", "Only the host can turn this on."))
        else
            local m, v = U.chave("aleat", TR("Sortear no próximo jogo novo", "Shuffle on the next new game"),
                TR("Troca os inimigos comuns por outros, com muitos minichefes. Os chefes ficam iguais.", "Swaps regular enemies for others, with lots of mini-bosses. Bosses stay the same."), dados.ligado)
            if m then
                dados.ligado = v; salvar()
                if v then
                    por_ganchos()
                    if coop_dificuldade_janela then coop_dificuldade_janela(U) end -- v117: pergunta quanto mais dificil fica
                    visto_em = -1; pcall(conferir_campanha) -- jogo novo que mal comecou: ja vale agora, para quem ainda nao nasceu
                    if not ativo and no_jogo() and not no_comeco() then
                        avisar(TR("O sorteio só vale no próximo jogo novo. Este continua com os inimigos normais.", "The shuffle only applies to your next new game. This one keeps its regular enemies."), 10, 0xFF66CCEE)
                    end
                end
            end
            if v or dados.ligado or ativo then
                local s = campanha and dados.saves[campanha]
                local tem = s and ativo and s.x ~= "F" or not (s and ativo) and not dados.sem_verdugo
                local mv, vv = U.chave("aleat_verdugo", TR("Verdugo no sorteio", "Verdugo in the shuffle"),
                    TR("Aparece pouco. Se ele travar o jogo de alguém, desligue: os próximos viram outro minichefe.", "He is rare. If he freezes someone's game, turn this off and the next ones become another mini-boss."), tem)
                if mv then
                    dados.sem_verdugo = not vv or nil
                    if s and ativo then s.x = vv and "" or "F" end
                    salvar()
                end
            end
            if v or dados.ligado then
                U.info(TR("Comece o jogo novo primeiro, e depois o seu parceiro. Os saves que vocês já têm não mudam.", "Start the new game first, then your partner. Your existing saves don't change."))
            end
        end
        if ativo then
            U.info(TR("Este jogo está com inimigos aleatórios.", "This game has random enemies."), U.VERDE)
            if conta_v < 6 then U.info(TR("Este jogo começou numa versão antiga do mod. A mistura nova vale no próximo jogo novo.", "This game started on an older version of the mod. The new mix applies to your next new game."), U.AMARELO) end
            if #mantidos > 0 then U.info(TR("Quem já apareceu fica como estava. A troca começa nos próximos.", "Anyone already on the map stays the same. The swaps start with the next ones.")) end
            U.info(TR("Abra este save sempre com o mod ligado.", "Always open this save with the mod on."), U.AMARELO)
        elseif esperando then
            U.info(TR("Esperando quem hospeda começar o jogo novo.", "Waiting for the host to start the new game."), U.AMARELO)
        else
            local aqui = pode_aqui()
            if aqui then
                U.info(TR("Este jogo já tinha começado, mas ainda dá para sortear nele.", "This game had already started, but you can still shuffle it."), U.AMARELO)
                if U.botoes and U.botoes({ { "aleat_aqui", TR("Sortear também neste jogo", "Shuffle this game too"), "cheio" } }) then
                    por_ganchos()
                    vincular(campanha, aqui > 0 and aqui or semente_nova(), "ligado pelo menu com o jogo ja comecado", aqui > 0 and d and d.c or nil)
                end
            elseif (dados.ligado or (d and d.l)) and no_jogo() then
                U.info(TR("Este jogo continua com os inimigos normais. O sorteio vale no próximo jogo novo.", "This game keeps its regular enemies. The shuffle applies to your next new game."), U.AMARELO)
            end
        end
        if (d == false or (d and d.v ~= VERSAO)) and (ativo or dados.ligado or (d and d.l)) then
            U.info(TR("Seu parceiro está numa versão antiga do mod e não recebe o sorteio.", "Your partner has an older version of the mod and can't get the shuffle."), U.VERMELHO)
        elseif difere_avisado then
            U.info(TR("Vocês estão em jogos com inimigos diferentes. Comecem um jogo novo juntos.", "You're in games with different enemies. Start a new game together."), U.VERMELHO)
        elseif d and ativo and d.n and (tonumber(d.n[1]) or 0) == 0 and conta.trocados > 0 then
            U.info(TR("O jogo do seu parceiro recebeu o sorteio, mas ainda não trocou nenhum inimigo.", "Your partner's game got the shuffle but hasn't swapped any enemies yet."), U.AMARELO)
        elseif d and ativo and not coop_aleatorio_difere then
            U.info(TR("Seu parceiro está com os mesmos inimigos.", "Your partner has the same enemies."), U.VERDE)
        end
    end)
end

-- textos nos outros idiomas (o coop_idiomas.lua carrega depois deste)
local IDI = {
    ["Random enemies are on in this game"] = { "Los enemigos aleatorios están activados en esta partida", "Les ennemis aléatoires sont activés dans cette partie", "Zufällige Gegner sind in diesem Spiel aktiv", "I nemici casuali sono attivi in questa partita", "Случайные враги включены в этой игре" },
    ["This game had already started. To shuffle its enemies: F10 > Enemies"] = { "Esta partida ya había empezado. Para sortear sus enemigos: F10 > Enemigos", "Cette partie avait déjà commencé. Pour mélanger ses ennemis : F10 > Ennemis", "Dieses Spiel lief schon. Zum Mischen der Gegner: F10 > Gegner", "Questa partita era già iniziata. Per mescolare i nemici: F10 > Nemici", "Эта игра уже началась. Чтобы перемешать врагов: F10 > Враги" },
    ["The shuffle only applies to your next new game. This one keeps its regular enemies."] = { "El sorteo solo vale en la próxima partida nueva. Esta sigue con los enemigos normales.", "Le mélange ne vaut que pour la prochaine nouvelle partie. Celle-ci garde ses ennemis normaux.", "Das Mischen gilt erst im nächsten neuen Spiel. Dieses behält die normalen Gegner.", "Il mix vale solo nella prossima nuova partita. Questa mantiene i nemici normali.", "Перемешивание действует только в следующей новой игре. В этой враги обычные." },
    ["Anyone already on the map stays the same. The swaps start with the next ones."] = { "Los que ya aparecieron no cambian. El sorteo empieza con los próximos.", "Ceux déjà apparus ne changent pas. Le mélange commence avec les prochains.", "Wer schon da ist, bleibt gleich. Der Tausch beginnt bei den nächsten.", "Chi è già apparso resta uguale. Il mix inizia dai prossimi.", "Уже появившиеся не меняются. Замена начнётся со следующих." },
    ["This game had already started, but you can still shuffle it."] = { "Esta partida ya había empezado, pero aún se puede sortear.", "Cette partie avait déjà commencé, mais on peut encore la mélanger.", "Dieses Spiel lief schon, kann aber noch gemischt werden.", "Questa partita era già iniziata, ma si può ancora mescolare.", "Эта игра уже началась, но её ещё можно перемешать." },
    ["Shuffle this game too"] = { "Sortear también en esta partida", "Mélanger aussi cette partie", "Auch dieses Spiel mischen", "Mescola anche questa partita", "Перемешать и эту игру" },
    ["This game keeps its regular enemies. The shuffle applies to your next new game."] = { "Esta partida sigue con los enemigos normales. El sorteo vale en la próxima partida nueva.", "Cette partie garde ses ennemis normaux. Le mélange vaudra pour la prochaine nouvelle partie.", "Dieses Spiel behält die normalen Gegner. Gemischt wird im nächsten neuen Spiel.", "Questa partita mantiene i nemici normali. Il mix vale nella prossima nuova partita.", "В этой игре враги обычные. Перемешивание сработает в следующей новой игре." },
    ["Random enemies paused: too many swaps at once"] = { "Enemigos aleatorios en pausa: demasiados cambios a la vez", "Ennemis aléatoires en pause : trop d'échanges à la fois", "Zufällige Gegner pausiert: zu viele Wechsel auf einmal", "Nemici casuali in pausa: troppi scambi insieme", "Случайные враги на паузе: слишком много замен сразу" },
    ["Random enemies paused: the game refused the swaps"] = { "Enemigos aleatorios en pausa: el juego rechazó los cambios", "Ennemis aléatoires en pause : le jeu a refusé les échanges", "Zufällige Gegner pausiert: Das Spiel hat den Tausch abgelehnt", "Nemici casuali in pausa: il gioco ha rifiutato gli scambi", "Случайные враги на паузе: игра отклонила замены" },
    ["You two have different enemies. See F10 > Enemies."] = { "Ustedes tienen enemigos diferentes. Mira F10 > Enemigos.", "Vous avez des ennemis différents. Voir F10 > Ennemis.", "Ihr habt unterschiedliche Gegner. Siehe F10 > Gegner.", "Avete nemici diversi. Vedi F10 > Nemici.", "У вас разные враги. Смотрите F10 > Враги." },
    ["Random enemies"] = { "Enemigos aleatorios", "Ennemis aléatoires", "Zufällige Gegner", "Nemici casuali", "Случайные враги" },
    ["The host turned this on. It applies when you both start a new game."] = { "El anfitrión lo activó. Vale cuando los dos empiezan una partida nueva.", "L'hôte l'a activé. Cela s'applique quand vous commencez tous les deux une nouvelle partie.", "Der Host hat es aktiviert. Es gilt, wenn ihr beide ein neues Spiel startet.", "L'host l'ha attivato. Vale quando iniziate entrambi una nuova partita.", "Хост включил это. Действует, когда вы оба начинаете новую игру." },
    ["Only the host can turn this on."] = { "Solo el anfitrión puede activarlo.", "Seul l'hôte peut l'activer.", "Nur der Host kann das aktivieren.", "Solo l'host può attivarlo.", "Включить это может только хост." },
    ["Shuffle on the next new game"] = { "Sortear en la próxima partida nueva", "Mélanger à la prochaine nouvelle partie", "Beim nächsten neuen Spiel mischen", "Mescola alla prossima nuova partita", "Перемешать в следующей новой игре" },
    ["Swaps regular enemies for others, with lots of mini-bosses. Bosses stay the same."] = { "Cambia los enemigos comunes por otros, con muchos minijefes. Los jefes no cambian.", "Remplace les ennemis ordinaires par d'autres, avec beaucoup de mini-boss. Les boss ne changent pas.", "Tauscht normale Gegner gegen andere, mit vielen Minibossen. Die Bosse bleiben gleich.", "Scambia i nemici comuni con altri, con molti mini-boss. I boss non cambiano.", "Меняет обычных врагов на других, со множеством мини-боссов. Боссы не меняются." },
    ["Verdugo in the shuffle"] = { "Verdugo en el sorteo", "Verdugo dans le mélange", "Verdugo in der Mischung", "Verdugo nel sorteggio", "Вердуго в перемешивании" },
    ["He is rare. If he freezes someone's game, turn this off and the next ones become another mini-boss."] = { "Aparece poco. Si le congela el juego a alguien, desactívalo: los próximos serán otro minijefe.", "Il est rare. S'il fige le jeu de quelqu'un, désactivez-le : les prochains deviendront un autre mini-boss.", "Er ist selten. Friert er bei jemandem das Spiel ein, schalte das aus: Die nächsten werden ein anderer Miniboss.", "Compare di rado. Se blocca il gioco a qualcuno, disattivalo: i prossimi diventano un altro mini-boss.", "Встречается редко. Если из-за него у кого-то зависает игра, выключите: следующие станут другим мини-боссом." },
    ["Start the new game first, then your partner. Your existing saves don't change."] = { "Empieza tú la partida nueva primero y luego tu compañero. Las partidas guardadas no cambian.", "Commence la nouvelle partie en premier, puis ton partenaire. Tes sauvegardes ne changent pas.", "Starte zuerst das neue Spiel, danach dein Partner. Vorhandene Spielstände ändern sich nicht.", "Inizia tu la nuova partita, poi il tuo compagno. I salvataggi esistenti non cambiano.", "Сначала начните новую игру вы, потом напарник. Старые сохранения не меняются." },
    ["This game started on an older version of the mod. The new mix applies to your next new game."] = { "Esta partida empezó en una versión antigua del mod. La mezcla nueva vale en la próxima partida nueva.", "Cette partie a commencé avec une ancienne version du mod. Le nouveau mélange vaut pour la prochaine nouvelle partie.", "Dieses Spiel begann mit einer älteren Mod-Version. Die neue Mischung gilt im nächsten neuen Spiel.", "Questa partita è iniziata con una versione vecchia della mod. Il nuovo mix vale nella prossima nuova partita.", "Эта игра начата в старой версии мода. Новая смесь действует в следующей новой игре." },
    ["This game has random enemies."] = { "Esta partida tiene enemigos aleatorios.", "Cette partie a des ennemis aléatoires.", "Dieses Spiel hat zufällige Gegner.", "Questa partita ha nemici casuali.", "В этой игре случайные враги." },
    ["Always open this save with the mod on."] = { "Abre esta partida guardada siempre con el mod activado.", "Ouvre toujours cette sauvegarde avec le mod activé.", "Öffne diesen Spielstand immer mit aktivem Mod.", "Apri sempre questo salvataggio con la mod attiva.", "Всегда открывайте это сохранение с включённым модом." },
    ["Waiting for the host to start the new game."] = { "Esperando a que el anfitrión empiece la partida nueva.", "En attente que l'hôte commence la nouvelle partie.", "Warten, bis der Host das neue Spiel startet.", "In attesa che l'host inizi la nuova partita.", "Ожидание, пока хост начнёт новую игру." },
    ["Your partner has an older version of the mod and can't get the shuffle."] = { "Tu compañero tiene una versión antigua del mod y no recibe el sorteo.", "Ton partenaire a une ancienne version du mod et ne reçoit pas le mélange.", "Dein Partner hat eine ältere Mod-Version und bekommt die Mischung nicht.", "Il tuo compagno ha una versione vecchia della mod e non riceve il mix.", "У напарника старая версия мода, и он не получит перемешивание." },
    ["You're in games with different enemies. Start a new game together."] = { "Están en partidas con enemigos diferentes. Empiecen juntos una partida nueva.", "Vos parties ont des ennemis différents. Commencez ensemble une nouvelle partie.", "Eure Spiele haben unterschiedliche Gegner. Startet zusammen ein neues Spiel.", "Le vostre partite hanno nemici diversi. Iniziate insieme una nuova partita.", "У вас игры с разными врагами. Начните новую игру вместе." },
    ["Your partner's game got the shuffle but hasn't swapped any enemies yet."] = { "La partida de tu compañero recibió el sorteo, pero aún no cambió ningún enemigo.", "La partie de ton partenaire a reçu le mélange, mais n'a encore échangé aucun ennemi.", "Das Spiel deines Partners hat die Mischung bekommen, aber noch keinen Gegner getauscht.", "La partita del tuo compagno ha ricevuto il mix, ma non ha ancora cambiato nessun nemico.", "Игра напарника получила перемешивание, но пока не заменила ни одного врага." },
    ["Your partner has the same enemies."] = { "Tu compañero tiene los mismos enemigos.", "Ton partenaire a les mêmes ennemis.", "Dein Partner hat dieselben Gegner.", "Il tuo compagno ha gli stessi nemici.", "У напарника те же враги." },
}
local idi_feito = false
re.on_frame(function()
    if idi_feito or type(coop_idiomas_txt) ~= "table" then return end
    idi_feito = true
    for k, v in pairs(IDI) do if not coop_idiomas_txt[k] then coop_idiomas_txt[k] = v end end
end)
if coop_aleatorio_teste then coop_aleatorio_teste.sortear3, coop_aleatorio_teste.FICA, coop_aleatorio_teste.TABELA, coop_aleatorio_teste.CLASSE, coop_aleatorio_teste.CHEFE, coop_aleatorio_teste.estado = sortear3, FICA, TABELA, CLASSE, CHEFE, function() return { ativo = ativo, trocou = trocou, conta_v = conta_v, parados = parados, esperando = esperando, conta = conta, fila = #fila, segura = n_segura, campanha = campanha, dados = dados } end end
