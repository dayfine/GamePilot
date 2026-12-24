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

let known_species w = List.mem_assoc w species_types_table
let species = List.map fst species_types_table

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
