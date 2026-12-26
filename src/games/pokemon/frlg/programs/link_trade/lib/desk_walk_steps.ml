let ( let* ) = Result.bind
let tutorial_wait_ms = 2500
let column_wait_ms = 1000
let tap_hold_ms = 100
let tap_settle_ms = 450

let run_plan ~world ~options json =
  let* plan =
    Frlg_checkpoints.Plan_file.decode ~source:"frlg.link_trade desk walk" json
  in
  Frlg_checkpoints.Checkpoint_run.run options world plan
  |> Result.map ignore
  |> Result.map_error Pokemon_engine.Failure.to_string

let holds_within ms pred =
  match Effects.await ~timeout_ms:ms pred with
  | Effects.Holds _ -> true
  | Effects.Timeout -> false

let dialog_up () = holds_within tutorial_wait_ms Frlg_readers.Dialog.dialog_up

let read_column () =
  match
    Effects.await ~timeout_ms:column_wait_ms (fun m ->
        Option.is_some (Frlg_readers.Upstairs_column.player_x m))
  with
  | Effects.Holds m -> Frlg_readers.Upstairs_column.player_x m
  | Effects.Timeout -> None

let tap_command direction =
  Wire.press ~hold_ms:tap_hold_ms ~cooldown_ms:tap_settle_ms
    [ Frlg_actions.Menu_input.dpad direction ]

let tap direction = ignore (Effects.submit [ tap_command direction ])

let make ~world ~(options : Frlg_checkpoints.Checkpoint_run.options) :
    Desk_walk.game_steps =
  {
    run_plan = run_plan ~world ~options;
    dialog_up;
    read_column;
    tap;
    log = options.log;
  }

let with_probes f =
  Effects.with_probes
    (Frlg_readers.Dialog.probes @ Frlg_readers.Upstairs_column.probes)
    f

let escort_wait_ms = 30_000
let column_steady_ms = 1500

(* The column while no text box shows. *)
let free_column m =
  if Frlg_readers.Dialog.dialog_up m then None
  else Frlg_readers.Upstairs_column.player_x m

(* The attendant walks the player out and says goodbye before the pad is free,
   and the column reads for a frame or two on the way: it counts once it has
   stayed the same. *)
let rec settled_column ~deadline =
  let left_ms = int_of_float (deadline -. Effects.now ()) in
  if left_ms <= 0 then None
  else
    match
      Effects.await ~timeout_ms:left_ms (fun m ->
          Option.is_some (free_column m))
    with
    | Effects.Timeout -> None
    | Effects.Holds m ->
        let column = free_column m in
        if holds_within column_steady_ms (fun m -> free_column m <> column) then
          settled_column ~deadline
        else column

let read_settled_column () =
  settled_column ~deadline:(Effects.now () +. float_of_int escort_wait_ms)

let stairs_wait_ms = 4000

let read_downstairs () =
  match
    Effects.await ~timeout_ms:stairs_wait_ms (fun m ->
        Option.is_some (Frlg_readers.Downstairs_column.player_x m))
  with
  | Effects.Holds m -> Frlg_readers.Downstairs_column.player_x m
  | Effects.Timeout -> None

let faded m =
  (Frlg_readers.Screen_facts.of_measurements m).fade
  <> Screen_state.Fade.No_fade

(* The fade drops the taps still queued: on 1F they would climb back up. *)
let west_to_stairs taps =
  let west = List.init taps (fun _ -> tap_command West) in
  match
    Effects.race (west @ [ Wire.Wait { wait_ms = stairs_wait_ms } ]) ~stop:faded
  with
  | Stopped _ -> true
  | Finished _ -> false

(* From 1F's row 6 at the door's column: two steps to the mat, one through. *)
let exit_legs =
  Frlg_actions.Room_legs.
    [
      leg Grid_geometry.Direction.South 2;
      leg ~warp:Fade Grid_geometry.Direction.South 1;
    ]

(* A dropped tap leaves the player short of the door, still facing it. *)
let one_more_step =
  Frlg_actions.Room_legs.[ leg ~warp:Fade Grid_geometry.Direction.South 1 ]

let door_step_tries = 3

let walk_out ~log () =
  let facing = ref Grid_geometry.Direction.East in
  let walk legs =
    Frlg_actions.Menu_input.run (fun () ->
        List.iter (Frlg_actions.Room_legs.walk_leg ~log facing) legs)
  in
  let rec again tries = function
    | Error (cause : Pokemon_engine.Failure.cause)
      when cause.code = "no_warp_fade" && tries > 0 ->
        log "[Door] no fade: another step south";
        again (tries - 1) (walk one_more_step)
    | outcome -> outcome
  in
  again door_step_tries (walk exit_legs)
  |> Result.map_error Pokemon_engine.Failure.cause_to_string

let door_steps ~log : Door_walk.game_steps =
  {
    read_upstairs = read_settled_column;
    read_downstairs;
    tap;
    turn =
      (fun d -> ignore (Effects.submit (Frlg_overworld.Route_legs.turn_tap d)));
    west_to_stairs;
    walk_out = walk_out ~log;
    log;
  }

let with_door_probes f =
  Effects.with_probes
    (Frlg_readers.Dialog.probes @ Frlg_readers.Upstairs_column.probes
   @ Frlg_readers.Downstairs_column.probes @ Frlg_readers.Screen_facts.probes)
    f
