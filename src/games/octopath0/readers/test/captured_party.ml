open Octopath0_readers

let character name : Character.t = { name }
let bi_wu_si = character "畢烏斯"
let xi_ya_sha = character "席亞莎"
let kosmos = character "Kosmos"
let hai_de_ni = character "海德妮"
let ou_er_bei_ke = character "歐爾貝克"
let ke_er_sa_si = character "克爾薩斯"
let fen_en = character "芬恩"
let dai_li_ti_ya = character "黛麗緹雅"

let party =
  [
    bi_wu_si;
    xi_ya_sha;
    kosmos;
    hai_de_ni;
    ou_er_bei_ke;
    ke_er_sa_si;
    fen_en;
    dai_li_ti_ya;
  ]
