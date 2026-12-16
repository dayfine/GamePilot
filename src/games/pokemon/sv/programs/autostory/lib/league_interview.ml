let ( let* ) = Result.bind

(* Prompt waits match [mash_until_prompt]'s defaults (2 s settle, 60 s limit). *)
let settle_ms = 2_000
let limit_ms = 60_000

(* Row offsets from the default cursor row in PokemonSV_AutoStory_Segment_33.cpp. *)
let walked_here_row = 0
let scarlet_academy_row = 1
let violet_academy_row = 2
let champion_row = 1
let stronger_row = 0
let alfornada_row = -1
let tulip_row = -1
let psychic_row = -2
let grass_row = 0
let fire_row = 1
let water_row = 2

let academy_row : Sv_actions.Game_choice.t -> int = function
  | Scarlet -> scarlet_academy_row
  | Violet -> violet_academy_row

let starter_type_row : Sv_actions.Starter_choice.t -> int = function
  | Sprigatito -> grass_row
  | Fuecoco -> fire_row
  | Quaxly -> water_row

let answers ~game ~starter =
  [
    walked_here_row;
    academy_row game;
    champion_row;
    stronger_row;
    alfornada_row;
    tulip_row;
    psychic_row;
    starter_type_row starter;
  ]

let of_options options =
  let* game = Sv_actions.Game_choice.of_options options in
  let* starter = Sv_actions.Starter_choice.of_options options in
  Ok (answers ~game ~starter)

let run ~options ~name steps =
  match of_options options with
  | Error e -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" e)
  | Ok answers ->
      Sv_walk.Walk_and_talk.mash_until_prompt steps ~name ~answers ~settle_ms
        ~limit_ms
