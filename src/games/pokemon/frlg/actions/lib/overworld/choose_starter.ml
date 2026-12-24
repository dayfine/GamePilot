(* Oak's Lab starter selection: walks to the chosen ball or picks it and steps
   south off row 5 past the rival; after Gift RNG took the ball, only the step
   south. Source: pokefirered
   data/maps/PalletTown_ProfessorOaksLab/map.json (Bulbasaur 8,4; Squirtle 9,4;
   Charmander 10,4). *)

module Failure = Pokemon_engine.Failure
module R = Frlg_battle.Rival_teams

let ( let* ) = Result.bind
let lab_map = "PalletTown_ProfessorOaksLab"
let table_row = 5
let bulbasaur_x = 8
let squirtle_x = 9
let charmander_x = 10

let ball_tile : R.starter -> Grid_geometry.Tile_pos.t = function
  | R.Bulbasaur -> { x = bulbasaur_x; y = table_row }
  | R.Squirtle -> { x = squirtle_x; y = table_row }
  | R.Charmander -> { x = charmander_x; y = table_row }

let ball_grid starter : Pokemon_engine.Pose.grid =
  {
    map = lab_map;
    tiles = [ ball_tile starter ];
    facing = Some Grid_geometry.Direction.North;
  }

let ball_observed starter : Pokemon_engine.Pose.observed =
  {
    at_map = lab_map;
    at_tile = ball_tile starter;
    faces = Some Grid_geometry.Direction.North;
  }

let starter_from_options options =
  match Run_options.find options "starter" with
  | None -> Ok R.Squirtle
  | Some raw -> R.starter_of_string raw

let bad_args msg = Error (Failure.cause ~repeats:true "bad_args" msg)

let decode_step args =
  let where = "choose_starter: " in
  match Json_field.string ~where "step" args with
  | Ok (("approach" | "pick" | "clear") as s) -> Ok s
  | Ok other -> bad_args (Printf.sprintf "%sunknown step %S" where other)
  | Error msg -> bad_args msg

let step_south_clear t =
  let leg : Pokemon_engine.Pokemon_action.leg =
    { direction = Grid_geometry.Direction.South; tiles = 1 }
  in
  Checkpoint_walks.walk_tap_legs t [ leg ]

let pick (t : Checkpoint_state.t) starter =
  let log = t.config.log in
  t.at <- Some (ball_observed starter);
  let* () = Talk.answer ~log ~yes:true () in
  (* The YES's settle has answered NO to the nickname with its B. *)
  let* () = Talk.talk ~log () in
  let* () = Talk.scene ~log () in
  t.at <- Some (ball_observed starter);
  step_south_clear t

let run (t : Checkpoint_state.t) _event args =
  let* step = decode_step args in
  match starter_from_options t.config.program_options with
  | Error msg -> bad_args msg
  | Ok starter -> (
      match step with
      | "approach" -> Checkpoint_walks.walk_to t (ball_grid starter)
      | "pick" -> pick t starter
      | "clear" ->
          t.at <- Some (ball_observed starter);
          step_south_clear t
      | _ -> bad_args "choose_starter: unsupported step")
