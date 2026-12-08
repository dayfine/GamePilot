module J = Json_field
module M = Menu_input
module Failure = Pokemon_engine.Failure
module Press = Frlg_overworld.Boulder_press

type args = {
  direction : Grid_geometry.Direction.t;
  tiles : int;
  activate : bool;
}

let ( let* ) = J.( let* )

let decode ~where a =
  let* direction = Grid_maps.Grid_field.direction ~where "direction" a in
  let* tiles = J.int ~where "tiles" a in
  let* activate = J.bool_or ~where ~default:false "activate" a in
  if tiles < 1 then J.error "%stiles is %d, not 1 or more." where tiles
  else Ok { direction; tiles; activate }

let args_of a = Action_args.decode ~action:"push_boulder" decode a

module Q = Quiet_overworld

(* After A, the overworld this long quiet means A found nothing to use;
   Strength's question shows well within the look. *)
let nothing_quiet_ms = 1000
let nothing_look_timeout_ms = 3000

(* The fork's A for Strength: 160 ms held, 800 ms released. *)
let strength_release_ms = 800

(* A, then the quiet watch: nothing showing means no boulder; else YES to
   "Would you like to use STRENGTH?" (the arrow read, where the fork presses B
   and gives up after 60 s) and its message closed with the talk settle. *)
let use_strength ~log direction =
  M.press ~cooldown_ms:strength_release_ms Wire.A;
  let s =
    Q.wait ~quiet_ms:nothing_quiet_ms ~timeout_ms:nothing_look_timeout_ms
  in
  log (Printf.sprintf "Boulder: after A for Strength, %s." (Q.describe s));
  if Q.quiet s ~quiet_ms:nothing_quiet_ms then
    M.fail "boulder_push"
      (Printf.sprintf "no boulder %s: A for Strength showed nothing."
         (Grid_geometry.Direction.name direction));
  M.answer_yes ~code:"boulder_push"
    ~taken:(fun m -> not (Frlg_readers.Dialog.dialog_up m))
    "the boulder's Strength question";
  M.settle_back ~label:"strength" ~log

let shot () = Option.bind (Effects.read ()) Press.screen
let wait ms = ignore (Effects.await ~timeout_ms:ms (fun _ -> false))

let still_shot () =
  Boulder_push.still_shot ~shot ~pause:(fun () ->
      wait Boulder_push.still_poll_ms)

let step_tap direction =
  let tap = Grid_maps.Move_mechanics.frlg.walk.tap in
  ignore
    (Effects.submit
       [
         M.hold ~hold_ms:tap.hold_ms ~cooldown_ms:tap.release_ms
           (M.dpad direction);
       ])

let describe (r : Press.read) =
  if r.scrolled then "the player walked a tile"
  else if r.boulder_moved then "the boulder moved, the player in place"
  else "nothing moved"

let press ~log direction : Press.read =
  let before = shot () in
  step_tap direction;
  match (before, still_shot ()) with
  | Some before, Some after ->
      let r = Press.read ~before ~after direction in
      log
        (Printf.sprintf "Boulder: tap %s: %s."
           (Grid_geometry.Direction.name direction)
           (describe r));
      r
  | _ ->
      log
        "Boulder: no shot of the screen around the tap: read as nothing moved.";
      { scrolled = false; boulder_moved = false }

let wait_quiet () =
  Q.wait ~quiet_ms:Q.after_battle_quiet_ms ~timeout_ms:Q.battle_exit_timeout_ms

(* The quiet overworld after a battle, logged. *)
let wait_out_battle_exit ~log =
  let s = wait_quiet () in
  log (Printf.sprintf "Story: after the battle, %s" (Q.describe s))

(* As the fork clears a stopped tap, in its order: the quiet overworld; a
   battle run from, or a box closed, then the quiet again. *)
let clear_interrupt ~flee ~log () =
  let first = wait_quiet () in
  let s =
    if first.showing.battle then (
      log "Boulder: a wild battle stopped the push; running from it.";
      M.raise_error (flee ());
      wait_out_battle_exit ~log;
      wait_quiet ())
    else if first.showing.dialog then (
      log "Boulder: a box stopped the push; closing it.";
      M.settle_back ~label:"boulder" ~log;
      wait_quiet ())
    else first
  in
  let quiet = Q.quiet s ~quiet_ms:Q.after_battle_quiet_ms in
  log
    (Printf.sprintf "Boulder: after the tap, %s%s." (Q.describe s)
       (if quiet then "; tapping again" else ""));
  quiet

let checkpoint_game_steps (t : Checkpoint_state.t) : Boulder_push.game_steps =
  let log = t.config.log in
  {
    press = press ~log;
    clear_interrupt = clear_interrupt ~flee:t.config.flee ~log;
  }

(* One blind turn tap when the reckoned pose faces elsewhere: no reader for
   the player's facing yet. *)
let turn_to (at : Pokemon_engine.Pose.observed) direction =
  if at.faces <> Some direction then
    ignore (Effects.submit (Frlg_overworld.Route_legs.turn_tap direction))

let taps t (a : args) =
  Effects.with_probes (Press.probes @ Frlg_readers.Screen_facts.probes)
    (fun () ->
      Boulder_push.push_tiles (checkpoint_game_steps t) a.direction a.tiles)

(* After a whole push, as the fork records it: the walks after it planned
   round the boulder where it stands, or past it once it fell. *)
let note_pushed (t : Checkpoint_state.t) at (a : args) =
  match Frlg_overworld.Route_target.place_of t.world at with
  | Ok place ->
      t.world <-
        Frlg_overworld.Frlg_steps.with_boulder_pushed t.world place a.direction
          a.tiles
  | Error _ -> ()

let pushed (t : Checkpoint_state.t) at (a : args) =
  if a.activate then use_strength ~log:t.config.log a.direction;
  let p = taps t a in
  t.at <- Some (Boulder_push.walked_to at a.direction p.walked);
  match p.failure with
  | Some why -> M.fail "boulder_push" why
  | None -> note_pushed t at a

let push (t : Checkpoint_state.t) (a : args) =
  match t.at with
  | None ->
      Error (Failure.cause "no_pose" "no reckoned pose before the boulder push")
  | Some at ->
      turn_to at a.direction;
      M.run (fun () -> pushed t at a)

let run (t : Checkpoint_state.t) (_ : Pokemon_engine.Plan.event) args =
  Result.bind (args_of args) (push t)
