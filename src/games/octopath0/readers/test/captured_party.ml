open Octopath0_readers

let character name pictures : Character.t = { name; pictures }
let bi_wu_si = character "畢烏斯" "bi-wu-si"
let xi_ya_sha = character "席亞莎" "xi-ya-sha"
let kosmos = character "Kosmos" "kosmos"
let hai_de_ni = character "海德妮" "hai-de-ni"
let ou_er_bei_ke = character "歐爾貝克" "ou-er-bei-ke"
let ke_er_sa_si = character "克爾薩斯" "ke-er-sa-si"
let fen_en = character "芬恩" "fen-en"
let dai_li_ti_ya = character "黛麗緹雅" "dai-li-ti-ya"

let cast : Party_cast.t =
  {
    members =
      [
        bi_wu_si;
        xi_ya_sha;
        kosmos;
        hai_de_ni;
        ou_er_bei_ke;
        ke_er_sa_si;
        fen_en;
        dai_li_ti_ya;
      ];
    actors = [ bi_wu_si; kosmos; ou_er_bei_ke; ke_er_sa_si; fen_en ];
    healers = [ bi_wu_si; xi_ya_sha ];
  }
