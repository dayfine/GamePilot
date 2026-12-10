open Checkpoint_state
open Checkpoint_walks
module Failure = Pokemon_engine.Failure

let trainer_wait_timeout_ms = 30000
let bike_select_hold_ms = 120
let bike_select_wait_ms = 900

let direction_of_string = function
  | "north" -> Ok Grid_geometry.Direction.North
  | "east" -> Ok East
  | "south" -> Ok South
  | "west" -> Ok West
  | s -> Error (Failure.cause ~repeats:true "bad_args" ("bad direction " ^ s))

let parse_direction args =
  match Json_field.string ~where:"trainer_wait." "direction" args with
  | Error msg -> Error (Failure.cause ~repeats:true "bad_args" msg)
  | Ok s -> direction_of_string s

let await_dialog () =
  ignore
    (Effects.await ~timeout_ms:trainer_wait_timeout_ms
       Frlg_readers.Dialog.dialog_up)

let await_trainer_dialog () =
  Effects.with_probes Frlg_readers.Screen_facts.probes await_dialog

let trainer_wait t event args =
  Result.bind (parse_direction args) (fun dir ->
      Result.map (fun () -> await_trainer_dialog ()) (step t event dir))

let ride_bike t _event _args =
  t.config.log "Bike: pressing SELECT to mount.";
  let cmd =
    Wire.press ~hold_ms:bike_select_hold_ms ~cooldown_ms:bike_select_wait_ms
      [ Wire.Select ]
  in
  ignore (Effects.submit [ cmd ]);
  Ok ()

let register_bike t _event _args =
  Menu_input.run (fun () -> Register_item.register ~log:t.config.log "bicycle")

let center_enter_legs =
  [
    Room_legs.leg ~warp:Fade Grid_geometry.Direction.North 1;
    Room_legs.leg Grid_geometry.Direction.North 5;
  ]

let center_exit_legs =
  [
    Room_legs.leg Grid_geometry.Direction.South 4;
    Room_legs.leg ~warp:Fade Grid_geometry.Direction.South 1;
  ]

let run_center_legs t legs _event _args =
  let dir =
    Option.value
      (Option.bind t.at (fun at -> at.faces))
      ~default:Grid_geometry.Direction.North
  in
  let facing = ref dir in
  Menu_input.run (fun () ->
      List.iter (Room_legs.walk_leg ~log:t.config.log facing) legs)

let center_enter t = run_center_legs t center_enter_legs
let center_exit t = run_center_legs t center_exit_legs

let actions t =
  [
    ("trash_cans", Trash_cans.run t);
    ("trainer_wait", trainer_wait t);
    ("register_bike", register_bike t);
    ("ride_bike", ride_bike t);
    ("center_enter", center_enter t);
    ("center_exit", center_exit t);
  ]

let party_moves_kept =
  [
    "register_bike";
    "ride_bike";
    "center_enter";
    "center_exit";
    "trash_cans";
    "trainer_wait";
    "grind_check";
  ]
