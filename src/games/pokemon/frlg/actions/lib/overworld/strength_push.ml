module J = Json_field
module M = Menu_input
module Failure = Pokemon_engine.Failure
module Press = Frlg_overworld.Boulder_press

type args = {
  walk_first : Scripted_walk.step list;
  direction : Grid_geometry.Direction.t;
  tiles : int;
  activate : bool;
  onto_switch : bool;
  expect : string list;
}

let ( let* ) = J.( let* )

let lines_of ~where a =
  let* lines = J.list_opt ~where "expect" a in
  match lines with
  | None -> Ok []
  | Some lines -> J.strings (where ^ "expect") (`List lines)

let walk_first_of ~where a =
  let* steps = Scripted_walk.steps_field ~where "walk_first" a in
  if List.exists (fun (s : Scripted_walk.step) -> s.warp) steps then
    J.error "%swalk_first has a warp: the boulder is in the same room." where
  else Ok steps

let decode ~where a =
  let* walk_first = walk_first_of ~where a in
  let* direction = Grid_maps.Grid_field.direction ~where "direction" a in
  let* tiles = J.int ~where "tiles" a in
  let* activate = J.bool_or ~where ~default:false "activate" a in
  let* onto_switch = J.bool_or ~where ~default:false "onto_switch" a in
  let* expect = lines_of ~where a in
  if tiles < 1 then J.error "%stiles is %d, not 1 or more." where tiles
  else if expect <> [] && not onto_switch then
    J.error "%sexpect needs onto_switch." where
  else Ok { walk_first; direction; tiles; activate; onto_switch; expect }

let args_of a = Action_args.decode ~action:"push_boulder" decode a

module Q = Quiet_overworld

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

let clear_trailing_dialog ~log =
  match Effects.read () with
  | Some m when (Frlg_readers.Screen_facts.of_measurements m).dialog ->
      log "Boulder: clearing dialog after tap (e.g. Repel wore off).";
      M.settle_back ~label:"boulder" ~log
  | _ -> ()

(* What the tap did, from the shot before it and the still screen now. *)
let read_tap ~log direction before : Press.read =
  match (before, still_shot ()) with
  | Some before, Some after ->
      let r = Press.read ~before ~after direction in
      log
        (Printf.sprintf "Boulder: tap %s: %s."
           (Grid_geometry.Direction.name direction)
           (describe r));
      clear_trailing_dialog ~log;
      r
  | _ ->
      log
        "Boulder: no shot of the screen around the tap: read as nothing moved.";
      { scrolled = false; boulder_moved = false }

let press ~log direction =
  let before = shot () in
  step_tap direction;
  read_tap ~log direction before

(* A pressed switch holds the player for a second ([delay 60]) after the
   boulder's slide; the words come after two more shakes and a sound. *)
let switch_script_ms = 2000
let words_ms = 10_000

let wait_out_switch ~log = function
  | [] ->
      wait switch_script_ms;
      Ok ()
  | expect ->
      Result.map_error
        (fun (c : Failure.cause) -> c.detail)
        (Talk_check.await_said ~log ~box_ms:words_ms expect)

let press_onto_switch ~log ~expect direction =
  let before = shot () in
  step_tap direction;
  log "Boulder: onto the switch; waiting its script out.";
  Result.map
    (fun () -> read_tap ~log direction before)
    (wait_out_switch ~log expect)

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

let checkpoint_game_steps (t : Checkpoint_state.t) ~expect :
    Boulder_push.game_steps =
  let log = t.config.log in
  {
    press = press ~log;
    press_onto_switch = press_onto_switch ~log ~expect;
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
      Boulder_push.push_tiles ~onto_switch:a.onto_switch
        (checkpoint_game_steps t ~expect:a.expect)
        a.direction a.tiles)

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
  if a.activate then Use_strength.use ~log:t.config.log a.direction;
  let p = taps t a in
  t.at <- Some (Boulder_push.walked_to at a.direction p.walked);
  match p.failure with
  | Some why -> M.fail "boulder_push" why
  | None -> note_pushed t at a

let behind_boulder at (a : args) =
  List.fold_left
    (fun at (s : Scripted_walk.step) ->
      Boulder_push.walked_to at s.direction s.tiles)
    at a.walk_first

let push (t : Checkpoint_state.t) (a : args) =
  match t.at with
  | None ->
      Error (Failure.cause "no_pose" "no reckoned pose before the boulder push")
  | Some start ->
      Scripted_walk.walk_steps t a.walk_first;
      let at = behind_boulder start a in
      turn_to at a.direction;
      M.run (fun () -> pushed t at a)

let run (t : Checkpoint_state.t) (_ : Pokemon_engine.Plan.event) args =
  Result.bind (args_of args) (push t)
