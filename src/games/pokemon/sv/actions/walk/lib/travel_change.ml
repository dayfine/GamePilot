module Input = Sv_actions.Story_input
module Walk = Sv_rules.Walk_args

let ( let* ) = Result.bind
let refused_close_limit_ms = 10_000

let check_mounted (steps : Story_walk.game_steps) ~log =
  if not (steps.read_screen ()).dialog then Ok ()
  else (
    log "a dialog after Plus: the game refused the ride here.";
    let* () =
      Story_walk.mash_until_overworld ~button:Wire.B steps
        ~limit_ms:refused_close_limit_ms
    in
    Error
      (steps.failed "mount_refused"
         "mount refused: the game showed a dialog after Plus instead of \
          mounting (no ride here)."))

let change (steps : Story_walk.game_steps) ~log ~(from : Walk.travel)
    ~(into : Walk.travel) =
  match (Walk.mounted from, Walk.mounted into) with
  | false, false | true, true -> Ok ()
  | false, true ->
      log ("by " ^ Walk.travel_name into ^ ": Plus.");
      Input.mount steps.submit;
      check_mounted steps ~log
  | true, false ->
      log "by on_foot: Plus.";
      Input.dismount steps.submit;
      Ok ()

let dismount_release_ms = 1500

let dismount (steps : Story_walk.game_steps) ~log =
  log "dismount: Plus.";
  Input.dismount ~release_ms:dismount_release_ms steps.submit

type game_steps = {
  walk : Story_walk.game_steps;
  open_menu : unit -> (unit, Engine_run.Failure.cause) result;
  read_ride : unit -> Sv_readers.Ride_indicator.t option;
  back_to_overworld : unit -> (unit, Engine_run.Failure.cause) result;
}

let ride_reads = 3
let ride_read_wait_ms = 300

(* The menu's ride row may draw a frame or two after the menu opens. *)
let rec read_ride steps ~left =
  match steps.read_ride () with
  | Some _ as ride -> ride
  | None when left <= 1 -> None
  | None ->
      Input.wait steps.walk.submit ride_read_wait_ms;
      read_ride steps ~left:(left - 1)

let mount_again steps ~log = function
  | Some Sv_readers.Ride_indicator.On_foot ->
      log "on foot after the interrupt: Plus.";
      Input.mount steps.walk.submit;
      check_mounted steps.walk ~log
  | Some Riding -> Ok ()
  | None ->
      log "the ride was not read in the menu; going on as before.";
      Ok ()

let remount steps ~log =
  let* () = steps.open_menu () in
  let ride = read_ride steps ~left:ride_reads in
  let* () = steps.back_to_overworld () in
  mount_again steps ~log ride

let menu_gap_ms = 1000

let menu_game_steps ~walk ~(menu : Overworld_menu.game_steps) ~read_ride =
  {
    walk;
    open_menu = (fun () -> Overworld_menu.open_menu menu);
    read_ride;
    back_to_overworld =
      (fun () -> Overworld_menu.back_to_overworld menu ~gap_ms:menu_gap_ms);
  }

let restore steps ~log ~by =
  if Walk.mounted by then remount steps ~log else Ok ()
