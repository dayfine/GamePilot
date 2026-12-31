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

let type_of_name = function
  | "normal" -> Some Normal
  | "fire" -> Some Fire
  | "water" -> Some Water
  | "electric" -> Some Electric
  | "grass" -> Some Grass
  | "ice" -> Some Ice
  | "fighting" -> Some Fighting
  | "poison" -> Some Poison
  | "ground" -> Some Ground
  | "flying" -> Some Flying
  | "psychic" -> Some Psychic
  | "bug" -> Some Bug
  | "rock" -> Some Rock
  | "ghost" -> Some Ghost
  | "dragon" -> Some Dragon
  | "dark" -> Some Dark
  | "steel" -> Some Steel
  | _ -> None

let name_of_type = function
  | Normal -> "normal"
  | Fire -> "fire"
  | Water -> "water"
  | Electric -> "electric"
  | Grass -> "grass"
  | Ice -> "ice"
  | Fighting -> "fighting"
  | Poison -> "poison"
  | Ground -> "ground"
  | Flying -> "flying"
  | Psychic -> "psychic"
  | Bug -> "bug"
  | Rock -> "rock"
  | Ghost -> "ghost"
  | Dragon -> "dragon"
  | Dark -> "dark"
  | Steel -> "steel"

let eff atk def =
  Type_chart.multiplier ~move_type:(name_of_type atk)
    ~defender:[ name_of_type def ]

(* Plan prose sometimes writes "Nidoran M and Nidoran F", which word-splits to
   "nidoran"; both genders are pure Poison. *)
let canonical_slug s =
  match String.lowercase_ascii s with "nidoran" -> "nidoran-m" | slug -> slug

let species_types s =
  match Species_battle.find Species_battle.embedded (canonical_slug s) with
  | None -> []
  | Some sp -> List.filter_map type_of_name sp.types

let known_species w =
  Option.is_some
    (Species_battle.find Species_battle.embedded (canonical_slug w))

let kanto_dex_size = 151

let rec take n = function
  | [] -> []
  | _ when n <= 0 -> []
  | x :: xs -> x :: take (n - 1) xs

let species = take kanto_dex_size (Species_battle.slugs Species_battle.embedded)

let ability_immune mtype foe =
  match (mtype, String.lowercase_ascii foe) with
  | Water, ("lapras" | "vaporeon" | "poliwag" | "poliwhirl" | "poliwrath") ->
      true
  | Ground, ("gastly" | "haunter" | "gengar" | "koffing" | "weezing") -> true
  | Electric, "jolteon" -> true
  | ( Fire,
      ( "vulpix" | "ninetales" | "growlithe" | "arcanine" | "ponyta"
      | "rapidash" | "flareon" ) ) ->
      true
  | _ -> false
