(* Rival trainer parties per player starter and story encounter.
   Source: pokefirered src/data/trainer_parties.h (sParty_Rival... and
   sParty_ChampionFirst...). *)

type starter = Bulbasaur | Charmander | Squirtle

type encounter =
  | Oaks_lab
  | Route22_early
  | Cerulean
  | Ss_anne
  | Pokemon_tower
  | Silph
  | Route22_late
  | Champion

let unknown_starter raw =
  Error
    (Printf.sprintf
       "unknown FRLG starter %S (expected bulbasaur, charmander, or squirtle)"
       raw)

let starter_of_string raw =
  match String.lowercase_ascii (String.trim raw) with
  | "bulbasaur" -> Ok Bulbasaur
  | "charmander" -> Ok Charmander
  | "squirtle" -> Ok Squirtle
  | _ -> unknown_starter raw

let encounter_of_string raw =
  match String.lowercase_ascii (String.trim raw) with
  | "oaks_lab" -> Ok Oaks_lab
  | "route22_early" -> Ok Route22_early
  | "cerulean" -> Ok Cerulean
  | "ss_anne" -> Ok Ss_anne
  | "pokemon_tower" -> Ok Pokemon_tower
  | "silph" -> Ok Silph
  | "route22_late" -> Ok Route22_late
  | "champion" -> Ok Champion
  | _ -> Error (Printf.sprintf "unknown FRLG rival encounter %S" raw)

(* Rival picks the starter strong against the player's:
   Squirtle -> Bulbasaur, Charmander -> Squirtle, Bulbasaur -> Charmander. *)
let foes_oaks_lab = function
  | Squirtle -> [ "bulbasaur" ]
  | Charmander -> [ "squirtle" ]
  | Bulbasaur -> [ "charmander" ]

let foes_route22_early = function
  | Squirtle -> [ "pidgey"; "bulbasaur" ]
  | Charmander -> [ "pidgey"; "squirtle" ]
  | Bulbasaur -> [ "pidgey"; "charmander" ]

let foes_cerulean = function
  | Squirtle -> [ "pidgeotto"; "abra"; "rattata"; "bulbasaur" ]
  | Charmander -> [ "pidgeotto"; "abra"; "rattata"; "squirtle" ]
  | Bulbasaur -> [ "pidgeotto"; "abra"; "rattata"; "charmander" ]

let foes_ss_anne = function
  | Squirtle -> [ "pidgeotto"; "raticate"; "kadabra"; "ivysaur" ]
  | Charmander -> [ "pidgeotto"; "raticate"; "kadabra"; "wartortle" ]
  | Bulbasaur -> [ "pidgeotto"; "raticate"; "kadabra"; "charmeleon" ]

let foes_pokemon_tower = function
  | Squirtle -> [ "pidgeotto"; "gyarados"; "growlithe"; "kadabra"; "ivysaur" ]
  | Charmander ->
      [ "pidgeotto"; "growlithe"; "exeggcute"; "kadabra"; "wartortle" ]
  | Bulbasaur ->
      [ "pidgeotto"; "exeggcute"; "gyarados"; "kadabra"; "charmeleon" ]

let foes_silph = function
  | Squirtle -> [ "pidgeot"; "gyarados"; "growlithe"; "alakazam"; "venusaur" ]
  | Charmander ->
      [ "pidgeot"; "growlithe"; "exeggcute"; "alakazam"; "blastoise" ]
  | Bulbasaur -> [ "pidgeot"; "exeggcute"; "gyarados"; "alakazam"; "charizard" ]

let foes_route22_late = function
  | Squirtle ->
      [ "pidgeot"; "rhyhorn"; "gyarados"; "growlithe"; "alakazam"; "venusaur" ]
  | Charmander ->
      [
        "pidgeot"; "rhyhorn"; "growlithe"; "exeggcute"; "alakazam"; "blastoise";
      ]
  | Bulbasaur ->
      [ "pidgeot"; "rhyhorn"; "exeggcute"; "gyarados"; "alakazam"; "charizard" ]

let foes_champion = function
  | Squirtle ->
      [ "pidgeot"; "alakazam"; "rhydon"; "gyarados"; "arcanine"; "venusaur" ]
  | Charmander ->
      [ "pidgeot"; "alakazam"; "rhydon"; "arcanine"; "exeggutor"; "blastoise" ]
  | Bulbasaur ->
      [ "pidgeot"; "alakazam"; "rhydon"; "exeggutor"; "gyarados"; "charizard" ]

let foes ~starter ~encounter =
  match encounter with
  | Oaks_lab -> foes_oaks_lab starter
  | Route22_early -> foes_route22_early starter
  | Cerulean -> foes_cerulean starter
  | Ss_anne -> foes_ss_anne starter
  | Pokemon_tower -> foes_pokemon_tower starter
  | Silph -> foes_silph starter
  | Route22_late -> foes_route22_late starter
  | Champion -> foes_champion starter

let foes_for ~starter ~encounter =
  match (starter_of_string starter, encounter_of_string encounter) with
  | Ok s, Ok e -> Ok (foes ~starter:s ~encounter:e)
  | Error msg, _ | _, Error msg -> Error msg
