(* The fork's [STOP_MARKER] and [DIRECTIONAL_ONLY]: forward in [hold_ms]
   pieces, realigned after each (map opened and closed, then L), 40 s in all.
   The fork reads an arrival icon we have no reader for, so arrival is the
   marker gone from the minimap for [gone_ms]; its stand-still recovery
   ([handle_when_stationary_in_overworld]) is not ported, so such a walk
   fails at its time limit. *)

type frame = {
  overworld : bool;
  dialog : bool;
  battle : bool;
  marker_shown : bool;
  t_ms : float;
}

type game_steps = {
  race : Wire.command list -> stop:(frame -> bool) -> frame option;
  menu : Overworld_menu.game_steps;
  meet_wild_battle : unit -> (bool, Engine_run.Failure.cause) result;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let ( let* ) = Result.bind
let first_wait_ms = 2000
let hold_ms = 20_000
let holds = 2
let gone_ms = 1500
let off_overworld_ms = 60_000
let confirm_ms = 5000
let back_gap_ms = 2000
let ms_per_s = 1000

let arrived ~since f =
  if f.overworld && not f.marker_shown then (
    let start = Option.value !since ~default:f.t_ms in
    since := Some start;
    f.t_ms -. start >= float_of_int gone_ms)
  else (
    since := None;
    false)

(* Why a race stopped. *)
type stop = Reached | Talk | Fight | Left_overworld | Back | Ran_out

(* While the stick holds, leaving the overworld stops the race; while the
   walk waits off it, its return does. *)
let reason ~since ~waiting f =
  if f.dialog then Some Talk
  else if f.battle then Some Fight
  else if arrived ~since f then Some Reached
  else if waiting && f.overworld then Some Back
  else if (not waiting) && not f.overworld then Some Left_overworld
  else None

let race_for steps ~waiting cs =
  let since = ref None and why = ref None in
  let stop f =
    why := reason ~since ~waiting f;
    Option.is_some !why
  in
  match steps.race cs ~stop with
  | None -> Ran_out
  | Some _ -> Option.value !why ~default:Ran_out

let wait ms = [ Wire.Wait { wait_ms = ms } ]

let forward =
  match Wire.stick 0. 1. with
  | Ok s -> [ Wire.press ~left_stick:s ~hold_ms ~cooldown_ms:0 [] ]
  | Error _ -> []

let log steps line = steps.log line

(* The fork's REALIGN_OLD_MARKER: the map opened and closed turns the player
   to the marker, and L puts the camera behind. *)
let realign_once steps =
  let* () = Overworld_menu.open_map steps.menu in
  let* () = Overworld_menu.back_to_overworld steps.menu ~gap_ms:back_gap_ms in
  Ok (Sv_actions.Story_input.press steps.menu.submit Wire.L)

(* A realign the map could not open for: a wild battle met, then again. *)
let realign steps =
  match realign_once steps with
  | Ok () -> Ok ()
  | Error cause -> (
      match steps.meet_wild_battle () with
      | Ok true -> realign_once steps
      | Ok false -> Error cause
      | Error _ as e -> e)

let marker_shown steps =
  Option.is_some (steps.race (wait confirm_ms) ~stop:(fun f -> f.marker_shown))

let failed steps text = Error (steps.failed "walk_failed" text)

let rec walk steps ~held =
  if held >= holds then
    failed steps
      (Printf.sprintf "no marker reached in %d s of walking."
         (holds * hold_ms / ms_per_s))
  else
    match race_for steps ~waiting:false forward with
    | Reached -> Ok (log steps "the marker is reached.")
    | Talk -> failed steps "a dialog box showed before the marker."
    | Fight -> after_battle steps
    | Left_overworld -> off_overworld steps ~held
    | Back | Ran_out ->
        let* () = realign steps in
        walk steps ~held:(held + 1)

(* The fork waits for the battle or the dialog box that took the minimap. *)
and off_overworld steps ~held =
  match race_for steps ~waiting:true (wait off_overworld_ms) with
  | Reached -> Ok (log steps "the marker is reached.")
  | Talk -> failed steps "a dialog box showed before the marker."
  | Fight -> after_battle steps
  | Back | Left_overworld ->
      let* () = realign steps in
      walk steps ~held:(held + 1)
  | Ran_out -> failed steps "the overworld did not come back in 60 s."

(* After a battle the fork walks on from the start while the marker shows,
   and takes it as reached when it does not. *)
and after_battle steps =
  let* (_ : bool) = steps.meet_wild_battle () in
  let* () = realign steps in
  if marker_shown steps then walk steps ~held:0
  else Ok (log steps "no marker after the battle: it is reached.")

let until_reached steps =
  ignore (steps.race (wait first_wait_ms) ~stop:(fun _ -> false) : frame option);
  walk steps ~held:0
