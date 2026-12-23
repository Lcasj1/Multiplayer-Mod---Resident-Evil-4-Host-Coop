-- coop_corrida.lua: corrida propria do personagem da troca (Ashley, Luis e Ada), so no corpo que aparece.
-- O Leon continua no controle: este script nao toca em animacao, arma nem comando do jogo e nao carrega arquivo nenhum.
-- Ele so olha as pernas do Leon. Quando elas estao no passo do trote ou da corrida, mistura no corpo do personagem o
-- ciclo da corrida dele, no mesmo pe e na mesma hora (o som do passo e a velocidade continuam certos). Em qualquer
-- outra coisa (mirar, faca, chute, porta, escada, cena), as pernas nao batem com o passo e o corpo volta a copiar o Leon.
-- Quem chama e a copiar_pose do coop_troca.lua. O parceiro recebe a pose pronta: nada muda no PC dele.
--
-- De onde vem os ciclos (medidos nos arquivos do jogo): Ashley cha1_general e Luis cha3_general (trote 520 e corrida
-- 720); Ada cha8_general 520/720 e cha8_danger 720 (vida baixa). Cada junta e uma soma de ondas (Fourier) do ciclo medio.
-- Na Ashley e no Luis as pernas misturam trote e corrida deles ate a passada ter o tamanho da do Leon (o pe nao patina).
-- Krauser corre igual ao Leon (so com os bracos mais abertos), HUNK e Wesker usam a corrida do Leon no proprio jogo, e
-- o Salazar humano nao tem corrida nenhuma: esses quatro ficam como estavam.
local CICLOS = {
    ashley_jog =
        "izf1fw_1f2f6gngBf8g-gXgBfuf-f9gBfSgBf_gDgAf3f8f_gDgCf7f_f_gAf_gAf8f_gAgAkUgKf5_pgAhkgYf_gKffgBf-f_f8gAf-gTf-gAf-gkftf7_9gEhRfwgAf_fZf7f_f_f9gAf_gGf_gAgAgUfef1_6gDihfdgCf8e6gBf-gBf8f_f9gEf_gBgCmdgNgC_TgBfrf_f_gBgAf_f_gGgAgBf-gAgAf_f_apgQgE_igAfrgAgAf-gAf_f_gFgAgCgAgAgAgAgAbjgMgl_egDbrfugEgCg2gJf_gdgHf_f7gBgBf8gEYcgJfj98WafbfAd1jkgEeLhOiIgJgFf-hBgUf2g1gWgAgUgegFf-glgMgEf6gCgCgYf4f-gFwKgAgA6Hh5gAgAfVXqgAgAmJcTgAgAjFhVgAgAfpffgAgAgPe9gAgAfxf4gAgAgBf2gAgAgIe2g2e0_hbggggJgBc1hAhAfviMf_fGgDgUfzgKf5fjf6figBhLfyftgKfrfpf-f3fvgDfwgAetgAgA_8gTf_f-gBftgAgAf-f-f_gAgAgkf_f-gCfcgAgAf9ftf_gAf-gTgAf_gBftgAgAf_fsfbhk_4fthzfggEgJetfxf-f6f9gyf7f_gKfXgEcYiINX5OjDiGfTfydIekgQf0gYgrf-f4f9fue6ffgAHkgA0ZgAgZgAgrgAeXgAeIgAe4gAetgAhbgAhuqXgIiB-FglgMgbfvfQfsfzgSf0gWfvgFgef4gCf1Yigggu-ApTfUe0iKcrfkeXe5hygWf-f6hIfif-gxfqgAgXfngDf7glf1gBgNf6gBgUgGgAgDwKgAgA6beSgAgAglnWgAgAascqgAgAixhYgAgAfdgbgAgAf4glgAgAgWf5gAgAf-f_gAgAgFfae5g0_ck8hFgRf2jrgJgdgTiTgVhTf_flgMfuf2gbgLf2f4ezgAf0f4fxgNf7f2fuf4gMgDdTf_gA_1flgAf_f8f5f_f_gBf-f_gAgAgxf_f_gFg3gAf_gFgUgAf_gCgWgAgAgDflf_gAf9gEgIel_5gNh2fwf-f5fEgDgBf-gBfQf8f-fxgugDeWfBzw4rdjjEgifiite7f2gVgpfxf0gDgdgLgufrgA4wgA0CgAg8gAesgAeVgAh_gAgtgAfMgAfNgAhEomh1fq-qgEfzgRf9gTfwgVf9gBfvgegAgYgHf2f5gA97gAgAgBgAgAgEgAgAgrgAgAfmgAgAgAgAgAgBgAgAf-f_gAgAgA",
    ashley_dash =
        "j9fegZ_sgPfrgnf9fzhVgZgCfjf7f5gEfMgIgIgGf_fefmgAgBfve6gAf4gAgHgAfff8gAgEjQgBgP_zfzg8gOgBgNfefZf-fyf9gFgBgcgDf8f9gIgIgA_-f7hLfcf_f-fIf2gAgJgAgAf_gJf-f9gAfbgQgD_5f_idezf-f4ebgQgAgOgBgCf9gCf_f6gDn7gEfs-_gBfyf9f_gDf4gKf_gIgAgAf9gDf-gBf_W1gDfs-pgAfxf6gAgCf3gKgAgHgAgAgCgDf-gAgAcQgKfH_pgWcrgYgEgJglgkgAgjgEgFf_f8fxf_gCY1gSf0-DWffce0d7jkgHeNhNhygMf_f2hPgCf2g3gTgDgKgagGf7gTgOgEf9gBgDgQf8gAgDvxgAgA6ciFgAgAfNX4gAgAlucogAgAiqhIgAgAfzfkgAgAgRfIgAgAf2f2gAgAgDf0gAgAgHenggfG_mbvgogOf_dig4g8fwiVf_fbgDgCf_gLf6ftf2fxgFhBf7f2gIf0f0f_f6f7gAf3gCe1gAgA_9gTf_f-gBfogAgAf-gFf_gAgAgif_f-gCfdgAgBf-fxf_gAf_gQgAf_gBfwgAgAf_f9e3fO_6f9hagZgDgAfJfnf9gHf8gjgAf0gLe6f_e4m6P35ohunVhYe3cPbRfJgOhbgtfRfMgHgwelfugAJpgA1-gAiZgAi7gAangAatgAepgAfAgAg8gAhhqjb9hb91fMf-fbgUfTfngygJghgZfnf4gLf7f8f7ZJgOgy-IpdfTesiDcrfpeTe9hggFf_fyhXfof_g0fpgCgNfpgAf9gSfxgBgGf9gDgNgDf_gBvogAgA60eDgAgAgvnSgAgAbEdDgAgAiVhJgAgAftgggAgAfxgfgAgAgPf6gAgAgBf6gAgAgDfGe5g3_jkhhBgIf9i2gYgmgTh-gMg3f_fIgMfvf5gOgCf9f4e-gBf5f8f2gFf8f7f6f8gFgDdGf_gA_0ftgAf_f9f5f_f_gAf_f_gAgAgmf_f_gEgtgAf_gFgQgAf_gCgSgAgAgCfrf_gAf9f_h5f4_5gAhEf3f7f-fBgAgDgEgBfXgAf3f9hEgAcOcny73_iqofhjgAjLbhf7gLiNgkgJftgne7gsf_gA2vgA2MgAhlgAeGgAdwgAiUgAhTgAergAetgAhfqvirdm9vgThWiQf8hLfKhkf0gbftguf5f6f6gXgAgA-JgAgAgDgAgAgEgAgAghgAgAfhgAgAf_gAgAgBgAgAf-f_gAgBgA",
    luis_jog =
        "kce4gL_mgVfDhOf6f2hOfrgEfsgPgFgCfgf4f6gFf-fuf6gAgCf7f8f_f4gGf_gAf9gAgBgAiLfffj_5fog4fVgCf-f0f4f_gJf3f8f-gHgDf_f_gPfogN_-f8g0fEgBgBfjgNf_gFf9f_f_gJf_gAgAgCfNgJ_7gCiAe9gDgEfEgLf-gHf7gAf9gIf_f_gBncgFfz_GgDgDgJf_gCf_f4f_f_f_gAgAf-f_gBgAXogHf1-3gCgCgIgAgDgAf4gAf_f_gAf_f-f-gBf_hRhYfv_of5esgAgKgIggghfygMf_gAf-f3f3gBgCYaiaf49-WqfzeYd3iZgXfQg4iNfSfnf-hBgdfjgogNgogLgZf0gSgagAf_fsgBgBf_gDf8f8usgBgA7fgtgAgAfyZtf-gAkKbZf_gAi9hRgAgAfifZf_f_gMfcf_f_fjfzf_f_f7f_f_gAgDfFfMgo_fa5gJfsgCdGdigvflibgefpgFfXgOf8f9f8fff8gKhifmgGgKfagHf7f5gDf3f7gHdjgAgA_0g0gAgAgIe5gAgAf1gZgAgAgDhegAgAgNeugAgAf0fugAgAf8grgAgAgHfMgAgAf5f4e_eE_5frgofgf_gRfngEf_gBgAgpgCf4f-fIf8lHhqPm6difjugQfYdfb-f3gmgCgtfjfsfwgZf7gZgAHmgA0dgAg2gAhOgAejgAeVgAe5gAetgAhcgAhwevcOd3_qgCfzf9f-gFf_f7f_fFgNfsf-gAf9gGgAXMefgg9spGgHeYiZdJfjfWe3itgbfzgOgmfggpgpf1gbgQffgAgLgWgBf8gSf9gBf_gHgIf_vVf-f_60fUgAgAf_nWf-gAaya8gAf_jiiPf_f_e_grf_f_f7hBf_f_gdfxgAgAf9gNf_f_gHdvfpfa_jjcfYfigFi4dWfxgViBfbg7gOgPfnfwf7gHf7fpf-ehfegDfwfagJgMf3ftgCgMgDeagAgA_5fagAgAf7hOgAgAgHgMgAgAgBhKgAgAgHhBgAgAgGgcgAgAgCgegAgAgEffgAgAf8gAgMhi_7gXgxfmgBfugUfOgDgDf6fagBf3f7g8f8k0f7wf6ddfjegigHkCcjfgfngZfvgEf_f5f3gKgWgA6tgAxdgAgVgAfWgAfSgAhFgAgogAfBgAe-gAhkjejJf-_ogzfcgRf-f0f-f5gBf6gGgKf_gbf5gAf9gA95gAgAgFgAgAgDgAgAgzgAgAfcgAgAgCgAgAgBgAgAf7gAgAf-gA",
    luis_dash =
        "mkgHf1_KgPfRhvf9f3jLg-gCfPgMgRgOe2gDf7gQgEfwgDf_gAgBfXf_gCf7gCf-gGgEf4f_kHfpgA_sf4f_eagAf7f8f4gAgWf4fxf7grgAf-f7gtf3gP_8f6hEefgBgLfffkgAgUf7gAf-gbgBf_f_gtfmgL_4f6i4eWgDgWfVfXf_gWf1gAf6gYgDf-gAnEgIgE_MgDfwgGf_gKfzf-f9gBf-f9f_gFf_gGf-ZNf-gI_QgBfvgBgAgKfvf9gCgAf-f9gAgGf_gGgBfpgQfz_5gJdJgygBgRfDhIgCgRf6f4f9gFgLgFf8ZWicf_-cXmf9ekeXiDgsfrgoh3fXftf7hHgdfwgdgHgWgJgUfngJgLgAgJfygEgCgCgAf6f8t4gBgB8MgHgAgAgBaof-gAjQbmf_gAihg6gAgAflftf_f_gCgDgAf_fcfqf_f_f7f-f_gAgEf6e3gX_jbGgBfggIdHdwgnfoiXgofZgBe3gYf-f6f8fxgEgMhSfpf9gGfegBf9f5gVgLf8gIdSgAgA_zg5gAgAgIfEgAgAf1gNgAgAgDhTgAgAgMetgAgAf0fygAgAf8gfgAgAgGfTgAgAf6gLgGhC_7fvhafGgBgJfhgDf-gIgYggf9fvf1ewgDjRfROU5Rk9ixhDgOacZRf1gNfrhAhBhQg9fuftg1gAJOgA1ngAiMgAjMgAb-gAcEgAdjgAdjgAiUgAipfubVgK_ig8fMfbf4fCfPhkf5fDgIgZgBfqf-fzgAX5e3gO-Mn8gdeQh2dOgAfyfGibgTf7gMgOfxgZgbf_gJgMfpgIf_gHgGgBgHf7f-gCgAgBf_u7f-f_7TgFf_gAfmmsf-gAbhbXgAf_jEidf_gAergkf_f_gHgkf_f_gef1gAgAf7gPf_f_gGeFgKfj_mjRfafZgDi8dafxgXh5fShKgNf4fbgFf5f8gLfmf9eqfef8fyfZgVgSf5fzf4gIgEeQgAgA_5ffgAgAf7hFgAgAgHgHgAgAgBhFgAgAgHg_gAgAgGgUgAgAgCgYgAgAgDfbgAgAf8gKfUe2_6gOhlfXgBgDe8faf-gJfofsf-fogHhTgEkAgIye5BdGiHgvf9mLbggJe-f5e_fahAgUgshAf4gA2AgA2mgAf7gAfkgAbVgAkWgAg_gAfbgAdkgAiPgrk-f6_ifPe8gGgLfmgIfUf_f9gDgfgBf1fyfxgCgA-qf_gAgBgAgAgGgAgAg2gAgAfMgAgAgBgAgAgAgAgAf7gAgAgAgA",
    ada_jog =
        "jJe1f7_wf6fSgef-gIhhgmgCfDgBgAgHfUgBgAgEgLfsfgf-f2gCfsgBgQf9f_f-f5f7gAgAiyfvgD_2gJgrf9f_f1f4fzgAgef9f5f9gMf8gDf-f3fxgV_-f-gyfegAf9fyfhgAfvgAgCf_gUf-f6f_hUfbgP_7f-hsf1gCf9f0f3gAf9f_gAf-gEf_f_gAhYf1gB_9f8f6fygAf8f6f4gAgMgAgBf_f-gAf_gAgXflgA_-f8fPgAf_f9ftgBf_gMgAgBf_f-gAf_f_cphBft_vf6eAgMgDf3fSgagAgygCgBgDftgAf7f8X4h9gA91WWgKfReDhlfaeegnkCf3gPgbgIgCf1gPgEgRgwgif5gAgdf6fhftgAfygLf9f6gCvVgAgA7MfSgAgAghbjgAgAjTaQgAgAjki5gAgAeVfSgAgAf8f_gAgAfZf8gAgAfwf-gAgAgUeXg1gF_nd4gUgGgEbffog7fuhFf0fYgMiBgKggf7fyfwfyf6gifwf4gOfcgLfzf7gbgHgDgAdxgAgA_3gsgAgAgGe3gAgAf3gGgAgAgAhIgAgAgIfGgAgAf5fogAgAf7gdgAgAgFfzgAgAf_eqhQdU_whNhafVf6fdfkfhf7gTgTg3gDf-f-fHf7iPgYQs7oiljuf3fkehdbgpgdgphDgPf9f6gDgGgSgAK1gA30gAgVgAgZgAefgAeugAergAe8gAhdgAhSh5cTjT_ggQgQfVgFf7frgSf8f5f6f3gAgXf-gTf8Yih4hf9rqwfzfEh6dqe-e4fQkdgIfUgdgJfcgRgXfbgWg0fJgcf1gPgQfdgGf_f1gGgJgEf7uhgAgA7LfZgAgAftmAgAgAbwZZgAgAj-jigAgAeUgngAgAgFgfgAgAgzf_gAgAfrgYgAgAgRd4f5f5_qjNgBgdgGiwfvhmgRhEf7gVgFhKf-fxgBgnfrf9gEemf3ftfzfNf-gBf2f4f6gGgBeWgAgA_7fhgAgAf8g7gAgAgEgVgAgAgBgpgAgAgEgtgAgAgEgKgAgAgBgUgAgAgCfogAgAf-gTfWji_ve0gdfrgEgXf-f3gBgJfufOgEf9gMggf8eOdhwR7BgvknhCf4fUdqg-fMgbfcgIfyfgfzgBgEgAybgA5xgAkNgAc3gAeegAhLgAgqgAfWgAfBgAg1k8iTdp_YfugQfRf9f9gMfof9gDgLgfgBgIf2f_f-gA85f_gAgIgAgAf7f_gAgqf_gAfIf_gAf-gAgAgBgAgAf7f_gAgBgA",
    ada_dash =
        "mNhZf0_GflfviqgDfKkPf0f8gQfsgfgFeegLf8gVgPf0f-f-gDfRe_gCgPgBgCf7fgf8f6gLkhgGgC_ngdgVeAf7gIgDgcf-f9f8fzf9ghf9gDf9hKgBgB_4fthEdrgAfufDfUgBf_gHf3f9hdf9gFf7jrf-f-_qf4jofaf_f-e3gBgAfugSf6f9gQf1f_gCiIfxgK_6f-fvf2gAgJfugsf_gggAf3f-gBgAgBf_akfqgM_hf5f0f9f-gJftgrgBgegAf3gFgBgBgCgAcEfsf-_ggfbGhPf_gkfehigFgWfpgAf4fngCf_f7VdhFfy8LTqe1dSbsjOb4hQiDiWgUfofdiQg8fPh5fzgtgbgTg5gchLg_fkfkfwf8gZf8gLgkwygEgB5SlHgCgCdZXmgAgBmnaegCgBj0gsf-f_g7glgAgAgOdBgCf_gdgBf_f_f8f0f_gAgogCf7eg_LZQfhgegib9dtfcfzjLfLfxfxh9gDf_f8emgQfggEikgDfHgTfoe_fkfxfsfSgCgJewgAgA_0hogAgAgQeQgAgAfxgFgAgAf9iFgAgAgUe0gAgAf1exgAgAfvhVgAgAgQgNgAgAgFf1ggfm_uhvimfpf7d-dcgFf_gDguhlgDguffdRgIi8eIQ36_mNijiHglasbTgLgdfQg4gSgifDf0f1g2gAOSgA51gAgFgAg5gAZugAb-gAePgAfLgAj8gAipkWcXgu_Uezf4fhgMfZfbjyf_fbgggggOgdgJfof-WYd_gO8YtYfnemkUdZc-f8eFhvgefmfGimefhKhtflg-gPftfTgOhKfAfPgNgMgAgfgCgCggv2f7f_55aOgBgBiypBgBgCZfbcf8f9jLgygAf-hBfhgCgCfxiIgDgAgAgTgAf_f0f0gBgAggflfmh3_WlqfWgifokRfWfvgTixfbgqf4hNgbfdgBhVfZgFf2drgMfYf1gQgUf-fvffgOgagFfBgAgA_3eogAgAf0hUgAgAgJf6gAgAf9hugAgAgOg7gAgAgGhJgAgAgLhLgAgAgKgQgAgAgEfqe_gO_ueOigfEgHhjdbgOf9gdfaehgBf1gliugJk3heuo67adizkIeplCayftfvfyfUfeghgsgjfdg5gAyIgA5dgAjdgAcvgAaLgAkEgAh8gAetgAddgAiSiUjmcg_bgifrf5f_eYe-hygbfYf_fRgCfvgWf8f9gB9BgHf3f2gAgNfxf9f9gTf2f-gBf5gAgCgBgHgBgBgAf_gCf_gGf_",
    ada_perigo =
        "jUcJe8_efve4hlf9gQgEglgAgkgVgIf9fngFf8gCf9fqfmf8gEgLfxgAgMf7gBf-f3f7f-gBjYenfy_sf4iMfCgGfvfjfegAftfxf_f-gGgAgAf_gmfQf2_8f6hDfagBfzfpfmf_fxf4f_f_gEgAf_gAivewf3_yf6iVfWgGf0fpfof_fyfzf_f9gFgAf_gAjIg3fZ_zg_fZf_f6fpgCf-gBgJf-gAf-fwgCgEgCdrhSfE_1g6fHgCgGfsgFf-f-gIf-gBgAfwgDgGf_aAiUe__MiNeTf5ghgjgIf9gGgZf-gBgAfggEgLf4Z1jWho-KWDf4e7eQhYgvebgYhjgRgMfigVf3f9gKgPgSglgMfIf_gXf4f3ftf8gBgQgGgAf5tbgCgB8RisgBgAfDcdf_gAiFalgAgAijiKgAgAfMftgBgAgPgngAf_fQfigAf_f7f3gAgAgReVideR_JaPhohTgKc_fSgkfwjkfEe5f_gGgSf-fufyfxfwgWhMf2gcgXftgOf4f0gbf7f3gFdqgAgA_2gxgAgAgHfCgAgAf3gNgAgAgChegAgAgKfAgAgAf4fsgAgAf8gbgAgAgEfogAgAf9fxeGeI_2gBhAfPgBf-f_fnf9f_f_gMf_f_gAfTf9i8YZTJ8EgHepfZfWf4f1gfgMgFgHf4f8f0fygWgHgADWgAuPgAgWgAgtgAgGgAgMgAf-gAf8gAgHgAgOWviFZS9xgof8fZgEf8f8f6f9f2f-gEf9gTf_f3gEZFgggv-KpkgBb2iKfPguepfvg6fXfbfagZgJf-gBf0fygqf1gqgJgNgFftgKf5gAgHgJgJf8tlf8f98ceYgCgBgiiFf_f_eva6f_f_icief_f_e1gggBgAfufOgAgAgsfxf_gAf4gMf_f_gIdge9fm_bkuhTfXgMijeVf2gVi_gIgwgHgHfEfWf7gTgQfFf1eefngyfwfpfygKf0gZf5fpgLefgAgA_6gIgAgAf-gtgAgAgDgTgAgAgAhCgAgAgEhCgAgAgEf-gAgAgAgGgAgAgBflgAgAf-frgpiN_0f3h3eYgDgCfrgWgAf_frfbgAf_gIg7f8kffmup7rdKjegIgii3d1ghfNf9fkf4f-gEgWgNgLgAzCgA5hgAgkgAfcgAdzgAhkgAg4gAfYgAeagAhMgggkgP_6f2fyfDgAgHf6gLf_f5f-gbgAgbf_fsf_gB88gGfzgjgAf6gQgAf_gSf_gAe-f4gBgCgAgAgBgBf_f-gBgAgBf9",
}
-- pernas do Leon em cada passo (coxa e canela dos dois lados), para saber em que ponto do passo ele esta
local REFS = {
    ref_jog =
        "YCiIga98XDgPfFeVhgf0epghkegAgLglf0gEf1gKf6gHgmgjf_f3gSf2frf_gCfygBgEgAgDu7gAgA7Me5gAgAg1bngAgAjSZQgAgAj2jzgAgAd4fmgAgAfoflgAgAfkfmgAgAf4gvgAgAgLYNe0fw92pwgaeMhzd_fxelfMkff3f0glgGgSgHgPfjf2ghfQglgBgVgSfif-f3f0gCgAgAf7vCgAgA6-gigAgAfVlQgAgAb-ZUgAgAkEjygAgAd7glgAgAgQgQgAgAgrf0gAgAfvgrgAgAgM",
    ref_dash =
        "VyhGfs8cUIekdscGjQb7hQh8ifgafjfniHhAfQhufxgygagUg_gWhDg8fnfkfwf-gbf_gMgkwygAgA5XkggAgAdzXfgAgAmoasgAgAjzhBgAgAgkgUgAgAgMdHgAgAgYf_gAgAgBf2gAgAglWqd8gW8os4fbe6j6dWc9f_eKh7gXfqfSifechDhkfmg_gTfrfPgHhDfDfTgMgPgCgif-gDgev2gAgA5-a4gAgAiZpJgAgAZebmgAgAjNg_gAgAgufrgAgAf2iFgAgAgDgTgAgAf2f0gAgAgg",
    ref_perigo =
        "TAlXh97BU4f0erb0gegbe_gukUgiflgohdfYfygzfegBf9grfPf5fzf5gFgGf6fzf8f5f3fuxfgAgA6Lh7gAgAfBfVgAgAgya5gAgAjMiAgAgAengsgAgAfth3gAgAemfZgAgAgBgvgAgAfuSlg5gk7LrKhCazkfgyf0fcf5kXgXflgjhrgpfegRgPf0gAfIhfgDf3gNgGf8f7f6gRgAgIfkwqgAgA6ueAgAgAhCgugAgAfNaogAgAjMhygAgAe3ftgAgAf9d4gAgAhbfTgAgAgBgUgAgAf7",
}
local TEM = { ashley = { "jog", "dash" }, luis = { "jog", "dash" }, ada = { "jog", "dash", "perigo" } }
local HZ = { jog = 60 / 45, dash = 60 / 34, perigo = 60 / 45.4 } -- passos do Leon por segundo
local JUNTAS = { "Hip", "Spine_0", "Spine_1", "Spine_2", "Neck_0", "Neck_1", "Head" }
for _, l in ipairs({ "L", "R" }) do
    for _, n in ipairs({ "Thigh", "Shin", "Foot", "Toe", "Shoulder", "UpperArm", "Forearm", "Hand" }) do JUNTAS[#JUNTAS + 1] = l .. "_" .. n end
end
local PERNAS = { "L_Thigh", "L_Shin", "R_Thigh", "R_Shin" }
local function e_perna(n) n = n:sub(3); return n == "Thigh" or n == "Shin" or n == "Foot" or n == "Toe" end
local function lado_do_braco(n)
    local r = n:sub(3)
    if r == "Shoulder" or r == "UpperArm" or r == "Forearm" or r == "Hand" then return n:sub(1, 1) end
end

local COD = {}
do
    local AB = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
    for i = 1, #AB do COD[AB:byte(i)] = i - 1 end
end
local function leitor(s)
    local i = 1
    return function(n)
        local t = {}
        for k = 1, n do
            t[k] = (COD[s:byte(i)] * 64 + COD[s:byte(i + 1)]) / 4095 * 2 - 1
            i = i + 2
        end
        return t
    end
end
-- uma junta: t[1..] = media, cos1, sen1, cos2, sen2... com "c" numeros cada
local function onda(t, c, fase, saida)
    for k = 1, c do saida[k] = t[k] end
    local n = (#t / c - 1) / 2
    for h = 1, n do
        local a = 2 * math.pi * h * fase
        local co, se = math.cos(a), math.sin(a)
        local b = (2 * h - 1) * c
        for k = 1, c do saida[k] = saida[k] + t[b + k] * co + t[b + c + k] * se end
    end
    return saida
end
local function normal(q)
    local n = math.sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
    if n < 1e-6 then return nil end
    q[1], q[2], q[3], q[4] = q[1] / n, q[2] / n, q[3] / n, q[4] / n
    return q
end

local ciclos, refs, NF = {}, nil, 48
local function preparar(id)
    if not refs then
        refs = {}
        for g, s in pairs({ jog = REFS.ref_jog, dash = REFS.ref_dash, perigo = REFS.ref_perigo }) do
            local le, js = leitor(s), {}
            for j = 1, 4 do js[j] = le(36) end
            local fases = {}
            for f = 0, NF - 1 do
                local x = {}
                for j = 1, 4 do x[j] = normal(onda(js[j], 4, f / NF, {})) end
                fases[f + 1] = x
            end
            refs[g] = fases
        end
    end
    if ciclos[id] then return ciclos[id] end
    local r = {}
    for _, g in ipairs(TEM[id]) do
        local le, c = leitor(CICLOS[id .. "_" .. g]), {}
        for _, n in ipairs(JUNTAS) do c[n] = le((n == "Hip" or e_perna(n)) and 36 or 20) end
        c.pos = le(27)
        -- mesmo lado do quaternion em todos os ciclos, para poder misturar um com o outro
        if r[TEM[id][1]] then
            for _, n in ipairs(JUNTAS) do
                local a, b = r[TEM[id][1]][n], c[n]
                if a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4] < 0 then for k = 1, #b do b[k] = -b[k] end end
            end
        end
        r[g] = c
    end
    ciclos[id] = r
    return r
end

-- em que ponto do passo as pernas do Leon estao: erro medio em graus e fase (0 a 1) no ciclo g
local function comparar(g, q)
    local fases, melhor, mi = refs[g], 1e9, 1
    local e = {}
    for f = 1, NF do
        local x, s = fases[f], 0
        for j = 1, 4 do
            local a, b = x[j], q[j]
            local d = math.abs(a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4])
            s = s + math.acos(d < 1 and d or 1)
        end
        e[f] = s
        if s < melhor then melhor, mi = s, f end
    end
    local a, c = e[(mi - 2) % NF + 1], e[mi % NF + 1]
    local den = a - 2 * melhor + c
    local des = den > 1e-9 and math.max(-0.5, math.min(0.5, 0.5 * (a - c) / den)) or 0
    return math.deg(melhor * 2 / 4), ((mi - 1 + des) / NF) % 1
end
local function volta(d) return (d + 0.5) % 1 - 0.5 end

local E = nil -- andamento: fase, gesto (jog/dash/perigo), peso, etc.
local function zerar(id) E = { id = id, peso = 0, fase = 0, g = nil, mix = {}, bom = 0, troca = 0, vel = 0, vy = 0, braco = { L = 0, R = 0 }, ocupada = {} } end
local ERRO_BOM, ERRO_FORA = 9.5, 13 -- graus. Medido: trote e corrida do Leon ate 9; faca, chute, pulo e portas de 12 para cima

-- mao com alguma coisa a vista (arma, lanterna, faca): esse braco continua com o Leon, senao a peca sai da mao
local function maos_ocupadas(tr)
    local r = {}
    local f = tr:call("get_Child")
    while f do
        local go = f:call("get_GameObject")
        if go and go:call("get_DrawSelf") and not f:call("get_SameJointsConstraint") then
            local j = f:call("get_ParentJoint")
            local l = type(j) == "string" and j:match("^([LR])_")
            if l and (j:find("Hand", 1, true) or j:find("Wep", 1, true) or j:find("Palm", 1, true)) then r[l] = true end
        end
        f = f:call("get_Next")
    end
    return r
end

local function andar(cn, tr, dt)
    local pn = cn.por_nome
    E.n = (E.n or 0) + 1
    if E.n % 10 == 1 then E.ocupada = maos_ocupadas(tr) end
    -- velocidade do corpo (m/s), alisada
    local p = tr:call("get_Position")
    if E.x then
        local vx, vy, vz = (p.x - E.x) / dt, (p.y - E.y) / dt, (p.z - E.z) / dt
        local v = math.sqrt(vx * vx + vz * vz)
        local k = 1 - math.exp(-dt * 12)
        if v < 12 then E.vel, E.vy = E.vel + (v - E.vel) * k, E.vy + (vy - E.vy) * k else E.vel, E.vy = 0, 0 end -- teleporte
    end
    E.x, E.y, E.z = p.x, p.y, p.z
    local alvo = 0
    if E.vel > 1.8 or E.peso > 0 then
        local q = {}
        for j, n in ipairs(PERNAS) do local v = pn[n][1]:call("get_LocalRotation"); q[j] = { v.x, v.y, v.z, v.w } end
        local mg, me, mf = nil, 1e9, 0
        local eg, fg = nil, nil
        for _, g in ipairs({ "jog", "dash", "perigo" }) do
            local e, f = comparar(g, q)
            if e < me then mg, me, mf = g, e, f end
            if g == E.g then eg, fg = e, f end
        end
        -- so troca de passo quando o outro ganha por um tempinho (o trote e a corrida se parecem em alguns pontos)
        if not E.g or E.peso <= 0 then E.g, eg, fg = mg, me, mf; E.troca = 0
        elseif mg ~= E.g and me < eg - 1 then
            E.troca = E.troca + dt
            if E.troca > 0.12 then E.g, eg, fg, E.troca = mg, me, mf, 0 end
        else E.troca = math.max(0, E.troca - dt) end
        -- a fase anda sozinha no ritmo do passo e e puxada para a que as pernas mostram
        E.fase = (E.fase + dt * HZ[E.g]) % 1
        local dif = volta(fg - E.fase)
        if E.bom <= 0 then E.fase = fg else E.fase = (E.fase + dif * (1 - math.exp(-dt * 18))) % 1 end
        local ok = eg < ERRO_FORA and math.abs(dif) < 0.2
        E.bom = ok and math.min(E.bom + dt, 0.3) or math.max(E.bom - dt * 3, 0)
        E.erro = eg
        local plano = math.abs(E.vy) < 0.22 * math.max(E.vel, 0.1) -- escada e ladeira forte: o pe do Leon ja esta no degrau certo
        if E.bom > 0.1 and E.vel > 2.2 and plano and ciclos[E.id][E.g] then
            alvo = math.max(0, math.min(1, (ERRO_FORA - eg) / (ERRO_FORA - ERRO_BOM)))
        end
    else
        E.bom = 0
    end
    if coop_caido and coop_caido() then alvo = 0 end
    -- entra em 0,25 s e sai em 0,12 s
    if alvo > E.peso then E.peso = math.min(alvo, E.peso + dt / 0.25) else E.peso = math.max(alvo, E.peso - dt / 0.12) end
    for _, g in ipairs(TEM[E.id]) do
        local m, t = E.mix[g] or 0, (g == E.g) and 1 or 0
        if E.peso <= 0 or E.peso < 0.05 then m = t else m = m + math.max(-dt / 0.2, math.min(dt / 0.2, t - m)) end
        E.mix[g] = m
    end
    -- bracos: o de mao ocupada fica com o Leon; com as duas maos juntas (arma longa), os dois
    local a, b = pn.L_Hand[1]:call("get_Position"), pn.R_Hand[1]:call("get_Position")
    local dist = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
    -- na arma longa as maos ficam sempre perto; na pistola elas balancam e se afastam mais de 0,5 m a cada passo
    E.longe = math.max(dist, (E.longe or dist) - dt * 0.3)
    local k = 1 - math.exp(-dt * 8)
    for _, l in ipairs({ "L", "R" }) do
        local t = E.ocupada[l] and 0 or 1
        if (E.ocupada.L or E.ocupada.R) and E.longe < 0.48 then t = 0 end
        E.braco[l] = E.braco[l] + (t - E.braco[l]) * k
    end
end

-- limpa o que este script deixou nas juntas (p[13] = giro, p[14] = lugar do quadril; o pacote do parceiro usa os dois)
local function limpar(cn)
    if cn.corrida_suja then
        for _, p in ipairs(cn.pares) do p[13], p[14] = nil, nil end
        cn.corrida_suja = false
    end
end
local tmp, erro_visto = {}, false
local function aplicar(cn, id, corpo, quadro)
    if coop_corrida_ligada == false or not TEM[id] then E = nil; limpar(cn); return 0 end
    local pn = cn.por_nome
    for _, n in ipairs(JUNTAS) do if not pn[n] then limpar(cn); return 0 end end
    local cic = preparar(id)
    if not E or E.id ~= id or E.cn ~= cn then zerar(id); E.cn = cn end
    if E.quadro ~= quadro then
        local agora = os.clock()
        local dt = agora - (E.relogio or agora)
        E.quadro, E.relogio = quadro, agora
        if dt > 0.5 then zerar(id); E.cn, E.quadro, E.relogio = cn, quadro, agora
        elseif dt > 0 then andar(cn, corpo:call("get_Transform"), math.min(dt, 0.1)) end
    end
    if E.peso <= 0.001 then limpar(cn); return 0 end
    local soma = 0
    for _, g in ipairs(TEM[id]) do soma = soma + (E.mix[g] or 0) end
    if soma <= 0.001 then limpar(cn); return 0 end
    cn.corrida_suja = true
    local function valor(n, c)
        local r = { 0, 0, 0, 0 }
        for _, g in ipairs(TEM[id]) do
            local m = (E.mix[g] or 0) / soma
            if m > 0 then
                onda(cic[g][n], c, E.fase, tmp)
                for k = 1, c do r[k] = r[k] + tmp[k] * m end
            end
        end
        return r
    end
    for _, n in ipairs(JUNTAS) do
        local p, lado = pn[n], lado_do_braco(n)
        local w = E.peso * (lado and E.braco[lado] or 1)
        if w > 0.001 then
            local c = normal(valor(n, 4))
            local q = p[2]:call("get_LocalRotation") -- a copiar_pose acabou de por aqui a pose do Leon convertida
            if c then
                local s = (q.x * c[1] + q.y * c[2] + q.z * c[3] + q.w * c[4]) < 0 and -1 or 1
                local r = normal({ q.x + (s * c[1] - q.x) * w, q.y + (s * c[2] - q.y) * w, q.z + (s * c[3] - q.z) * w, q.w + (s * c[4] - q.w) * w })
                if r then
                    q.x, q.y, q.z, q.w = r[1], r[2], r[3], r[4]
                    p[2]:call("set_LocalRotation", q)
                    p[13] = r
                end
            end
        else
            p[13] = nil
        end
    end
    local h = pn.Hip
    local c, v = valor("pos", 3), h[2]:call("get_LocalPosition")
    v.x, v.y, v.z = v.x + (c[1] - v.x) * E.peso, v.y + (c[2] - v.y) * E.peso, v.z + (c[3] - v.z) * E.peso
    h[2]:call("set_LocalPosition", v)
    h[14] = { v.x, v.y, v.z }
    return E.peso
end

-- cn = corpo_novo do coop_troca (por_nome[junta] = { junta do Leon, junta do personagem, ... }). Volta o peso (0 = so o Leon).
function coop_corrida_aplicar(cn, id, corpo, quadro)
    local ok, r = pcall(aplicar, cn, id, corpo, quadro)
    if ok then return r end
    if not erro_visto then erro_visto = true; pcall(function() log.info("[coop_corrida] erro, volta a copiar o Leon: " .. tostring(r)) end) end
    TEM[id] = nil -- deu erro uma vez: este personagem fica com a corrida do Leon ate reiniciar os scripts
    pcall(limpar, cn)
    return 0
end
-- para a maos_na_arma do coop_troca: a mao direita esta armada (fica virada igual a do Leon) e quanto o braco esquerdo e dele
function coop_corrida_mao() return E ~= nil and E.peso > 0.001 and E.ocupada.R == true end
function coop_corrida_solto() return E and E.peso * E.braco.L or 0 end
function coop_corrida_tem(id) return TEM[id] ~= nil end
function coop_corrida_estado() return E end -- para teste

coop_ao_carregar = coop_ao_carregar or {}
coop_ao_carregar[#coop_ao_carregar + 1] = function() E = nil end
