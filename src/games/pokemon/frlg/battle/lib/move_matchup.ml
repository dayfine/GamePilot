(* Gen 3 type chart and species/move types for Kanto AutoStory battles
   (fork's AutoStory/BattleData/type_chart.json, moves.json, species.json). *)

type poke_type =
  | Normal
  | Fire
  | Water
  | Electric
  | Grass
  | Ice
  | Fighting
  | Poison
  | Ground
  | Flying
  | Psychic
  | Bug
  | Rock
  | Ghost
  | Dragon
  | Dark
  | Steel

let eff atk def =
  match (atk, def) with
  | Normal, (Rock | Steel) -> 0.5
  | Normal, Ghost -> 0.0
  | Fire, (Fire | Water | Rock | Dragon) -> 0.5
  | Fire, (Grass | Ice | Bug | Steel) -> 2.0
  | Water, (Fire | Ground | Rock) -> 2.0
  | Water, (Water | Grass | Dragon) -> 0.5
  | Electric, (Water | Flying) -> 2.0
  | Electric, (Electric | Grass | Dragon) -> 0.5
  | Electric, Ground -> 0.0
  | Grass, (Fire | Grass | Poison | Flying | Bug | Dragon | Steel) -> 0.5
  | Grass, (Water | Ground | Rock) -> 2.0
  | Ice, (Fire | Water | Ice | Steel) -> 0.5
  | Ice, (Grass | Ground | Flying | Dragon) -> 2.0
  | Fighting, (Normal | Ice | Rock | Dark | Steel) -> 2.0
  | Fighting, (Poison | Flying | Psychic | Bug) -> 0.5
  | Fighting, Ghost -> 0.0
  | Poison, Grass -> 2.0
  | Poison, (Poison | Ground | Rock | Ghost) -> 0.5
  | Poison, Steel -> 0.0
  | Ground, (Fire | Electric | Poison | Rock | Steel) -> 2.0
  | Ground, (Grass | Bug) -> 0.5
  | Ground, Flying -> 0.0
  | Flying, (Grass | Fighting | Bug) -> 2.0
  | Flying, (Electric | Rock | Steel) -> 0.5
  | Psychic, (Fighting | Poison) -> 2.0
  | Psychic, (Psychic | Steel) -> 0.5
  | Psychic, Dark -> 0.0
  | Bug, (Grass | Psychic | Dark) -> 2.0
  | Bug, (Fire | Fighting | Poison | Flying | Ghost | Steel) -> 0.5
  | Rock, (Fire | Ice | Flying | Bug) -> 2.0
  | Rock, (Fighting | Ground | Steel) -> 0.5
  | Ghost, (Psychic | Ghost) -> 2.0
  | Ghost, (Dark | Steel) -> 0.5
  | Ghost, Normal -> 0.0
  | Dragon, Dragon -> 2.0
  | Dragon, Steel -> 0.5
  | Dark, (Psychic | Ghost) -> 2.0
  | Dark, (Fighting | Dark | Steel) -> 0.5
  | Steel, (Ice | Rock) -> 2.0
  | Steel, (Fire | Water | Electric | Steel) -> 0.5
  | _ -> 1.0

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

let species_types_table =
  [
    ("bulbasaur", [ Grass; Poison ]);
    ("ivysaur", [ Grass; Poison ]);
    ("venusaur", [ Grass; Poison ]);
    ("charmander", [ Fire ]);
    ("charmeleon", [ Fire ]);
    ("charizard", [ Fire; Flying ]);
    ("squirtle", [ Water ]);
    ("wartortle", [ Water ]);
    ("blastoise", [ Water ]);
    ("caterpie", [ Bug ]);
    ("metapod", [ Bug ]);
    ("butterfree", [ Bug; Flying ]);
    ("weedle", [ Bug; Poison ]);
    ("kakuna", [ Bug; Poison ]);
    ("beedrill", [ Bug; Poison ]);
    ("pidgey", [ Normal; Flying ]);
    ("pidgeotto", [ Normal; Flying ]);
    ("pidgeot", [ Normal; Flying ]);
    ("rattata", [ Normal ]);
    ("raticate", [ Normal ]);
    ("spearow", [ Normal; Flying ]);
    ("fearow", [ Normal; Flying ]);
    ("ekans", [ Poison ]);
    ("arbok", [ Poison ]);
    ("pikachu", [ Electric ]);
    ("raichu", [ Electric ]);
    ("sandshrew", [ Ground ]);
    ("sandslash", [ Ground ]);
    ("nidoran", [ Poison ]);
    ("nidorina", [ Poison ]);
    ("nidoqueen", [ Poison; Ground ]);
    ("nidorino", [ Poison ]);
    ("nidoking", [ Poison; Ground ]);
    ("clefairy", [ Normal ]);
    ("vulpix", [ Fire ]);
    ("ninetales", [ Fire ]);
    ("jigglypuff", [ Normal ]);
    ("zubat", [ Poison; Flying ]);
    ("golbat", [ Poison; Flying ]);
    ("oddish", [ Grass; Poison ]);
    ("gloom", [ Grass; Poison ]);
    ("vileplume", [ Grass; Poison ]);
    ("paras", [ Bug; Grass ]);
    ("venonat", [ Bug; Poison ]);
    ("venomoth", [ Bug; Poison ]);
    ("diglett", [ Ground ]);
    ("dugtrio", [ Ground ]);
    ("meowth", [ Normal ]);
    ("persian", [ Normal ]);
    ("psyduck", [ Water ]);
    ("golduck", [ Water ]);
    ("mankey", [ Fighting ]);
    ("primeape", [ Fighting ]);
    ("growlithe", [ Fire ]);
    ("arcanine", [ Fire ]);
    ("poliwag", [ Water ]);
    ("poliwhirl", [ Water ]);
    ("poliwrath", [ Water; Fighting ]);
    ("abra", [ Psychic ]);
    ("kadabra", [ Psychic ]);
    ("alakazam", [ Psychic ]);
    ("machop", [ Fighting ]);
    ("machoke", [ Fighting ]);
    ("machamp", [ Fighting ]);
    ("bellsprout", [ Grass; Poison ]);
    ("weepinbell", [ Grass; Poison ]);
    ("victreebel", [ Grass; Poison ]);
    ("tentacool", [ Water; Poison ]);
    ("tentacruel", [ Water; Poison ]);
    ("geodude", [ Rock; Ground ]);
    ("graveler", [ Rock; Ground ]);
    ("golem", [ Rock; Ground ]);
    ("ponyta", [ Fire ]);
    ("rapidash", [ Fire ]);
    ("slowpoke", [ Water; Psychic ]);
    ("slowbro", [ Water; Psychic ]);
    ("magnemite", [ Electric; Steel ]);
    ("magneton", [ Electric; Steel ]);
    ("doduo", [ Normal; Flying ]);
    ("dodrio", [ Normal; Flying ]);
    ("seel", [ Water ]);
    ("dewgong", [ Water; Ice ]);
    ("grimer", [ Poison ]);
    ("muk", [ Poison ]);
    ("shellder", [ Water ]);
    ("cloyster", [ Water; Ice ]);
    ("gastly", [ Ghost; Poison ]);
    ("haunter", [ Ghost; Poison ]);
    ("gengar", [ Ghost; Poison ]);
    ("onix", [ Rock; Ground ]);
    ("drowzee", [ Psychic ]);
    ("hypno", [ Psychic ]);
    ("krabby", [ Water ]);
    ("kingler", [ Water ]);
    ("voltorb", [ Electric ]);
    ("electrode", [ Electric ]);
    ("exeggcute", [ Grass; Psychic ]);
    ("exeggutor", [ Grass; Psychic ]);
    ("cubone", [ Ground ]);
    ("marowak", [ Ground ]);
    ("hitmonlee", [ Fighting ]);
    ("hitmonchan", [ Fighting ]);
    ("koffing", [ Poison ]);
    ("weezing", [ Poison ]);
    ("rhyhorn", [ Ground; Rock ]);
    ("rhydon", [ Ground; Rock ]);
    ("tangela", [ Grass ]);
    ("kangaskhan", [ Normal ]);
    ("horsea", [ Water ]);
    ("seadra", [ Water ]);
    ("goldeen", [ Water ]);
    ("seaking", [ Water ]);
    ("staryu", [ Water ]);
    ("starmie", [ Water; Psychic ]);
    ("mr-mime", [ Psychic ]);
    ("scyther", [ Bug; Flying ]);
    ("jynx", [ Ice; Psychic ]);
    ("electabuzz", [ Electric ]);
    ("magmar", [ Fire ]);
    ("pinsir", [ Bug ]);
    ("gyarados", [ Water; Flying ]);
    ("lapras", [ Water; Ice ]);
    ("eevee", [ Normal ]);
    ("vaporeon", [ Water ]);
    ("jolteon", [ Electric ]);
    ("flareon", [ Fire ]);
    ("omanyte", [ Rock; Water ]);
    ("omastar", [ Rock; Water ]);
    ("kabuto", [ Rock; Water ]);
    ("kabutops", [ Rock; Water ]);
    ("aerodactyl", [ Rock; Flying ]);
    ("snorlax", [ Normal ]);
    ("dratini", [ Dragon ]);
    ("dragonair", [ Dragon ]);
    ("dragonite", [ Dragon; Flying ]);
  ]

let species_types s =
  Option.value
    (List.assoc_opt (String.lowercase_ascii s) species_types_table)
    ~default:[]

let stab_multiplier = 1.5
let acc_70 = 0.70
let acc_75 = 0.75
let acc_80 = 0.80
let acc_85 = 0.85
let acc_90 = 0.90
let acc_95 = 0.95

let stab_bonus lead_species mtype =
  match lead_species with
  | Some s when List.mem mtype (species_types s) -> stab_multiplier
  | _ -> 1.0

let vs_foe mtype foe =
  List.fold_left (fun acc d -> acc *. eff mtype d) 1.0 (species_types foe)

let team_effectiveness mtype = function
  | [] -> 1.0
  | foes ->
      let effs = List.map (vs_foe mtype) foes in
      let sum = List.fold_left ( +. ) 0.0 effs in
      let mean = sum /. float_of_int (List.length effs) in
      let worst = List.fold_left Float.min Float.infinity effs in
      (0.5 *. mean) +. (0.5 *. worst)

let move_accuracy = function
  | "mega-kick" | "iron-tail" -> acc_75
  | "blizzard" | "thunder" -> acc_70
  | "hydro-pump" | "rock-tomb" -> acc_80
  | "mega-punch" | "fire-blast" -> acc_85
  | "rock-slide" | "rock-throw" -> acc_90
  | "tackle" | "razor-leaf" | "icy-wind" -> acc_95
  | _ -> 1.0

let move_score table ~lead_species ~foes slug =
  match Move_powers.find table slug with
  | Some m when Attack_choice.damaging m ->
      let mt = move_type slug in
      let acc = move_accuracy slug in
      let mult = stab_bonus lead_species mt *. team_effectiveness mt foes in
      Some (float_of_int m.power *. acc *. acc *. mult)
  | Some _ | None -> None

let rank_moves table ~lead_species ~foes moves =
  List.mapi (fun i slug -> (i, slug)) moves
  |> List.filter_map (fun (i, slug) ->
         Option.map
           (fun score -> (score, i))
           (move_score table ~lead_species ~foes slug))
  |> List.stable_sort (fun (a, _) (b, _) -> Float.compare b a)
  |> List.map snd

let is_word_char c = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c = '-'

let words_of text =
  String.lowercase_ascii text
  |> String.map (fun c -> if is_word_char c then c else ' ')
  |> String.split_on_char ' '
  |> List.filter (fun s -> s <> "")

let foes_from_text text =
  List.filter (fun w -> List.mem_assoc w species_types_table) (words_of text)
