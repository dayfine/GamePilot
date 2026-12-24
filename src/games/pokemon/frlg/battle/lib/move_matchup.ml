(* Gen 3 move ranking for Kanto AutoStory battles
   (fork's AutoStory/BattleData/type_chart.json, moves.json, species.json). *)

open Kanto_types

let move_type = function
  | "bubble" | "water-gun" | "water-pulse" | "surf" | "hydro-pump" | "waterfall"
  | "dive" ->
      Water
  | "bite" | "crunch" | "faint-attack" | "thief" -> Dark
  | "ice-beam" | "blizzard" | "ice-punch" | "icy-wind" | "aurora-beam" -> Ice
  | "dig" | "earthquake" | "mud-slap" -> Ground
  | "brick-break" | "rock-smash" | "seismic-toss" | "focus-punch"
  | "karate-chop" ->
      Fighting
  | "flamethrower" | "ember" | "fire-blast" | "fire-punch" -> Fire
  | "thunderbolt" | "shock-wave" | "thunder-shock" | "thunder" -> Electric
  | "vine-whip" | "razor-leaf" | "giga-drain" | "solar-beam" | "bullet-seed" ->
      Grass
  | "psychic" | "confusion" | "psybeam" -> Psychic
  | "wing-attack" | "fly" | "aerial-ace" | "peck" | "drill-peck" | "gust" ->
      Flying
  | "rock-tomb" | "rock-slide" | "rock-throw" -> Rock
  | "shadow-ball" | "lick" -> Ghost
  | "sludge-bomb" | "acid" | "poison-sting" -> Poison
  | "dragon-claw" | "twister" | "outrage" -> Dragon
  | "iron-tail" | "steel-wing" | "metal-claw" -> Steel
  | _ -> Normal

let stab_multiplier = 1.5

let stab_bonus lead_species mtype =
  match lead_species with
  | Some s when List.mem mtype (species_types s) -> stab_multiplier
  | _ -> 1.0

let vs_foe mtype foe =
  if ability_immune mtype foe then 0.0
  else List.fold_left (fun acc d -> acc *. eff mtype d) 1.0 (species_types foe)

let team_effectiveness mtype = function
  | [] -> 1.0
  | foes ->
      let effs = List.map (vs_foe mtype) foes in
      let sum = List.fold_left ( +. ) 0.0 effs in
      let mean = sum /. float_of_int (List.length effs) in
      let worst = List.fold_left Float.min Float.infinity effs in
      (0.5 *. mean) +. (0.5 *. worst)

let acc_70 = 0.70
let acc_75 = 0.75
let acc_80 = 0.80
let acc_85 = 0.85
let acc_90 = 0.90
let acc_95 = 0.95

let move_accuracy = function
  | "mega-kick" | "iron-tail" -> acc_75
  | "blizzard" | "thunder" -> acc_70
  | "hydro-pump" | "rock-tomb" -> acc_80
  | "mega-punch" | "fire-blast" -> acc_85
  | "rock-slide" | "rock-throw" -> acc_90
  | "tackle" | "razor-leaf" | "icy-wind" -> acc_95
  | _ -> 1.0

let is_special = function
  | Water | Grass | Fire | Ice | Electric | Psychic | Dragon | Dark -> true
  | Normal | Fighting | Poison | Ground | Flying | Bug | Rock | Ghost | Steel ->
      false

let stage_multiplier stage =
  if stage <= 0 then 1.0 else (2.0 +. float_of_int stage) /. 2.0

let acc_stage_base = 3.0

let acc_multiplier stage =
  if stage <= 0 then 1.0
  else (acc_stage_base +. float_of_int stage) /. acc_stage_base

let resisted_conservation = 0.8
let low_pp_neutral_conservation = 0.5

let is_low_pp = function
  | "blizzard" | "fire-blast" | "hydro-pump" | "thunder" | "hyper-beam" -> true
  | _ -> false

let conservation slug eff =
  if eff < 1.0 then resisted_conservation
  else if eff <= 1.0 && is_low_pp slug then low_pp_neutral_conservation
  else 1.0

let move_score ~spa_stage ~acc_stage table ~lead_species ~foes slug =
  match Move_powers.find table slug with
  | Some m when Attack_choice.damaging m ->
      let mt = move_type slug in
      let acc =
        Float.min 1.0 (move_accuracy slug *. acc_multiplier acc_stage)
      in
      let spa = if is_special mt then stage_multiplier spa_stage else 1.0 in
      let eff = team_effectiveness mt foes in
      let conserve = conservation slug eff in
      let mult = stab_bonus lead_species mt *. eff *. conserve *. spa in
      Some (float_of_int m.power *. acc *. mult)
  | Some _ | None -> None

let rank_moves ?(spa_stage = 0) ?(acc_stage = 0) table ~lead_species ~foes moves
    =
  List.mapi (fun i slug -> (i, slug)) moves
  |> List.filter_map (fun (i, slug) ->
         Option.map
           (fun score -> (score, i))
           (move_score ~spa_stage ~acc_stage table ~lead_species ~foes slug))
  |> List.stable_sort (fun (a, _) (b, _) -> Float.compare b a)
  |> List.map snd

let hits_all table ~foes slug =
  let listed =
    Option.bind (Move_powers.find table slug) (fun (m : Move_powers.move) ->
        Option.bind m.move_type type_of_name)
  in
  let mtype = Option.value listed ~default:(move_type slug) in
  List.for_all (fun foe -> vs_foe mtype foe > 0.0) foes

let is_word_char c = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c = '-'

let words_of text =
  String.lowercase_ascii text
  |> String.map (fun c -> if is_word_char c then c else ' ')
  |> String.split_on_char ' '
  |> List.filter (fun s -> s <> "")

let foes_from_text text = List.filter known_species (words_of text)
