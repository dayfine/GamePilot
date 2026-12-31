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
  match
    Effects.await ~timeout_ms:trainer_wait_timeout_ms
      Frlg_readers.Dialog.dialog_up
  with
  | Effects.Holds _ -> Ok ()
  | Effects.Timeout ->
      Error
        (Failure.cause "trainer_wait_timeout"
           "trainer dialog did not show before timeout")

let await_trainer_dialog () =
  Effects.with_probes Frlg_readers.Screen_facts.probes await_dialog

let trainer_wait t event args =
  Result.bind (parse_direction args) (fun dir ->
      Result.bind
        (step t { event with way = None; declared_after = None } dir)
        (fun () -> await_trainer_dialog () |> declared t event))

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
let poster_hold_ms = 160
let poster_wait_ms = 800

let poster_switch t _event _args =
  t.config.log "Story: the switch behind the poster.";
  ignore
    (Effects.submit
       [ Wire.press ~hold_ms:poster_hold_ms ~cooldown_ms:poster_wait_ms [ A ] ]);
  Talk.scene ~log:t.config.log ()

let actions t =
  [
    ("trash_cans", Trash_cans.run t);
    ("trainer_wait", trainer_wait t);
    ("register_bike", register_bike t);
    ("ride_bike", ride_bike t);
    ("center_enter", center_enter t);
    ("center_exit", center_exit t);
    ("poster_switch", poster_switch t);
    ("level", Story_grind.level t);
    ("setup_battle", Setup_battle.run t);
    ("waterfall", Waterfall.run t);
    ("cut_from_party", Party_field_move.run ~move:"cut" t);
    ("league_top_up", League_actions.league_top_up t);
    ("hall_of_fame", League_actions.hall_of_fame t);
    ("choose_starter", Choose_starter.run t);
  ]
  @ Story_slope.actions t

let party_moves_kept =
  [
    "register_bike";
    "ride_bike";
    "center_enter";
    "center_exit";
    "poster_switch";
    "trash_cans";
    "trainer_wait";
    "grind_check";
    "level";
    (* Consumes the pre-battle party_moves read on entry and calls
       forget_party_moves itself when the battle ends. *)
    "setup_battle";
    "waterfall";
    "cut_from_party";
    "league_top_up";
  ]
  @ Story_slope.party_moves_kept
