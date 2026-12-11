open Plza_rules.Walk_args
module Failure = Engine_run.Failure

type game_steps = Leg_play.game_steps = {
  submit : Wire.command -> unit;
  race : Wire.command -> (Walk_screen.t -> bool) -> Walk_screen.t option;
  read_screen : unit -> Walk_screen.t;
  log : string -> unit;
  log_detail : string -> unit;
}

type outcome = (unit, Failure.cause) result

let ( let* ) = Result.bind
let play_legs = Leg_play.play_legs

(* Reads the screen once the legs are done, so queued inputs have finished
    before the event ends, and logs what it shows. *)
let log_final_screen steps walk =
  let screen = steps.read_screen () in
  steps.log
    (Printf.sprintf "[PLZA] %s: legs done, screen now: %s" walk
       (Walk_screen.describe screen))

type last_leg_result = Ended of outcome | Spent of int

let talk_game_steps { submit; read_screen; log; log_detail; _ } :
    Talk_prompt.game_steps =
  { submit; read_screen; log; log_detail }

(* How long a walk into a talk looks for the prompt after its last leg. *)
let talk_tail_ms = 1000
let talk_poll_ms = 250
let talk_retry_gap_ms = 1000

let talk_at_prompt steps walk ~held_ms =
  Talk_prompt.talk (talk_game_steps steps) walk ~held_ms

let resolve_hit steps walk = function
  | Last_leg_end.Battle_hit held_ms ->
      Battle_stop.stopped steps.log walk ~held_ms
  | Done_hit | Prompt_hit _ | Talk_hit _ -> Ok ()

let elapsed_since ~walk_only start_ms (screen : Walk_screen.t) =
  let base = Option.value !start_ms ~default:screen.at_ms in
  if !start_ms = None then start_ms := Some base;
  Walk_inputs.walk_ms_of_hold ~walk_only (screen.at_ms -. base)

let flush_logs steps pending =
  List.iter
    (function `Log s -> steps.log s | `Detail s -> steps.log_detail s)
    (List.rev !pending);
  pending := []

let make_race_stop ~walk_only ~stop_on_battle ~start_ms ~streak ~check_stop ~hit
    screen =
  let held_ms = elapsed_since ~walk_only start_ms screen in
  streak := Battle_stop.streak ~stop_on_battle !streak screen;
  if Battle_stop.holds !streak then (
    hit := Some (Last_leg_end.Battle_hit held_ms);
    true)
  else
    match check_stop screen ~held_ms with
    | Some h ->
        hit := Some h;
        true
    | None -> false

(* One continuous hold via [race] for scene/fade/dialog triggers that cannot
   overshoot a narrow prompt hitbox. *)
let race_last_leg steps ~walk_only ~stop_on_battle walk move ~until
    ~earliest_end_ms =
  let budget = match List.rev move.legs with [] -> 0 | l :: _ -> l.walk_ms in
  let* () = Leg_play.play_legs_but_last_walk steps ~walk_only move in
  if budget <= 0 then Ok (Spent 0, 0)
  else
    let* cmd = Leg_play.last_leg_command ~walk_only move budget in
    let start_ms = ref None and streak = ref 0 and pending = ref [] in
    let log s = pending := `Log s :: !pending
    and log_detail s = pending := `Detail s :: !pending in
    let check_stop =
      Last_leg_end.make_stop_check ~log ~log_detail walk ~earliest_end_ms until
    in
    let hit = ref None in
    let stop =
      make_race_stop ~walk_only ~stop_on_battle ~start_ms ~streak ~check_stop
        ~hit
    in
    let raced = steps.race cmd stop in
    flush_logs steps pending;
    match (raced, !hit) with
    | Some _, Some h -> Ok (Ended (resolve_hit steps walk h), !streak)
    | _ -> Ok (Spent budget, !streak)

let talk_slice_check steps walk ~after_legs (screen : Walk_screen.t) ~held_ms =
  if after_legs || not screen.interact_prompt then Last_leg_end.Walk_on
  else
    match talk_at_prompt steps walk ~held_ms with
    | Talk_prompt.Started -> Last_leg_end.Ended
    | Talk_prompt.Prompt_stayed cause -> Last_leg_end.Failed cause
    | Talk_prompt.Nothing_started -> Last_leg_end.Walk_on

let slice_end_check steps walk ~earliest_end_ms = function
  | Event Prompt ->
      Last_leg_end.check_end_event ~log:steps.log ~log_detail:steps.log_detail
        ~prompt_steady:(fun () -> Talk_prompt.steady (talk_game_steps steps))
        walk Prompt ~earliest_end_ms
  | Talk { after_legs } -> talk_slice_check steps walk ~after_legs
  | Scene | Event (Dialog | Fade_black | Fade_white) ->
      fun _ ~held_ms:_ -> Last_leg_end.Walk_on

let verdict_outcome = function
  | Last_leg_end.Walk_on -> None
  | Ended -> Some (Ok ())
  | Failed cause -> Some (Error cause)

(* 250 ms stop-and-check slices for Prompt/Talk walks so full-speed momentum
   does not overshoot narrow interactable prompt hitboxes. *)
let slice_last_leg steps ~walk_only ~stop_on_battle walk move ~until
    ~earliest_end_ms =
  let budget = match List.rev move.legs with [] -> 0 | l :: _ -> l.walk_ms in
  let* () = Leg_play.play_legs_but_last_walk steps ~walk_only move in
  let game_steps : Walk_screen.t Stick_walk.Last_leg.game_steps =
    {
      hold_direction = Leg_play.hold_last_leg steps ~walk_only move;
      read_screen = steps.read_screen;
      read_at_ms = (fun screen -> screen.at_ms);
    }
  in
  let streak = ref 0 in
  let check_end = slice_end_check steps walk ~earliest_end_ms until in
  let check screen ~held_ms =
    streak := Battle_stop.streak ~stop_on_battle !streak screen;
    if Battle_stop.holds !streak then
      Some (Battle_stop.stopped steps.log walk ~held_ms)
    else verdict_outcome (check_end screen ~held_ms)
  in
  let* verdict =
    Stick_walk.Last_leg.play game_steps ~budget:Command_and_screen_time
      ~duration_ms:budget ~check
  in
  match verdict with
  | Stick_walk.Last_leg.Ended outcome -> Ok (Ended outcome, !streak)
  | Spent hold -> Ok (Spent (Stick_walk.Last_leg_hold.elapsed_ms hold), !streak)

let run_last_leg steps ~walk_only ~stop_on_battle walk move ~until
    ~earliest_end_ms =
  match until with
  | Scene | Event (Dialog | Fade_black | Fade_white) ->
      race_last_leg steps ~walk_only ~stop_on_battle walk move ~until
        ~earliest_end_ms
  | Event Prompt | Talk _ ->
      slice_last_leg steps ~walk_only ~stop_on_battle walk move ~until
        ~earliest_end_ms

let prompt_steady steps walk =
  let steady =
    (steps.read_screen ()).interact_prompt
    && Talk_prompt.steady (talk_game_steps steps)
  in
  if steady then
    steps.log
      (Printf.sprintf "[PLZA] %s: the A prompt shows before the walk: no walk."
         walk);
  steady

(* Only a walk of one straight leg to the first A prompt ahead. *)
let prompt_before_walking steps walk move =
  match move.legs with
  | [ { angle_deg = 0.0; _ } ] -> prompt_steady steps walk
  | _ -> false

let no_talk walk =
  Failure.cause "walk_no_end"
    (Printf.sprintf "%s: no talk started within %d ms after the last leg" walk
       talk_tail_ms)

(* After the legs: up to 1 s of reads for the prompt, A on it; the battle
   HUD's reads in a row carried on from the last leg's. *)
let rec talk_tail steps ~stop_on_battle walk ~held_ms ~streak tail =
  if tail >= talk_tail_ms then Error (no_talk walk)
  else talk_read steps ~stop_on_battle walk ~held_ms ~streak tail

and talk_read steps ~stop_on_battle walk ~held_ms ~streak tail =
  let screen = steps.read_screen () in
  let streak = Battle_stop.streak ~stop_on_battle streak screen in
  let next tail = talk_tail steps ~stop_on_battle walk ~held_ms ~streak tail in
  if Battle_stop.holds streak then Battle_stop.stopped steps.log walk ~held_ms
  else if not screen.interact_prompt then (
    steps.submit (Walk_inputs.wait talk_poll_ms);
    next (tail + talk_poll_ms))
  else
    match talk_at_prompt steps walk ~held_ms with
    | Talk_prompt.Started -> Ok ()
    | Talk_prompt.Prompt_stayed cause -> Error cause
    | Talk_prompt.Nothing_started -> next (tail + talk_retry_gap_ms)

(* The last leg's end, or the reads for the prompt after it. *)
let talk_after_last_leg steps ~stop_on_battle walk = function
  | Error failure -> Error failure
  | Ok (Ended outcome, _) -> outcome
  | Ok (Spent held_ms, streak) ->
      talk_tail steps ~stop_on_battle walk ~held_ms ~streak 0

(* A walk into a talk, as PokemonLZA_AutoStoryWalks.cpp walks it. *)
let walk_into_talk steps ~walk_only ~stop_on_battle walk move ~after_legs =
  let early =
    if prompt_before_walking steps walk move then
      talk_at_prompt steps walk ~held_ms:0
    else Talk_prompt.Nothing_started
  in
  match early with
  | Talk_prompt.Started -> Ok ()
  | Talk_prompt.Prompt_stayed cause -> Error cause
  | Talk_prompt.Nothing_started ->
      talk_after_last_leg steps ~stop_on_battle walk
        (run_last_leg steps ~walk_only ~stop_on_battle walk move
           ~until:(Talk { after_legs })
           ~earliest_end_ms:0)

(* As PokemonLZA_AutoStoryWalks.cpp ends a walk before it walks: a walk of
   one straight leg to the first A
   prompt ahead, with no earliest end, does not walk when it already shows. *)
let ends_before_walking steps walk move ~until ~earliest_end_ms =
  match until with
  | Event Prompt when earliest_end_ms = 0 ->
      prompt_before_walking steps walk move
  | _ -> false

let walk_last_leg_to_event steps ~walk_only ~stop_on_battle walk move ~until
    ~earliest_end_ms =
  match
    run_last_leg steps ~walk_only ~stop_on_battle walk move ~until
      ~earliest_end_ms
  with
  | Error failure -> Error failure
  | Ok (Ended outcome, _) -> outcome
  | Ok (Spent elapsed_ms, _) ->
      Error (Last_leg_end.timed_out walk until ~elapsed_ms)

let walk_to_event steps ~walk_only ~stop_on_battle walk move ~until
    ~earliest_end_ms =
  if ends_before_walking steps walk move ~until ~earliest_end_ms then Ok ()
  else
    walk_last_leg_to_event steps ~walk_only ~stop_on_battle walk move ~until
      ~earliest_end_ms

let walk_to_end steps ~walk_only ~stop_on_battle walk move ~until
    ~earliest_end_ms =
  match until with
  | Talk { after_legs } ->
      walk_into_talk steps ~walk_only ~stop_on_battle walk move ~after_legs
  | Scene | Event _ ->
      walk_to_event steps ~walk_only ~stop_on_battle walk move ~until
        ~earliest_end_ms

let battle_game_steps steps : Battle_stop.game_steps =
  {
    read_screen = steps.read_screen;
    wait = (fun ms -> steps.submit (Walk_inputs.wait ms));
  }

let walk_step steps ~walk_only ~battle_ahead walk
    (args : Plza_rules.Walk_args.t) =
  if args.move.wait_before_ms > 0 then
    steps.submit (Walk_inputs.wait args.move.wait_before_ms);
  let { submit; read_screen; log; log_detail; _ } = steps in
  let free = Free_control_wait.screen_game_steps ~submit ~read_screen ~log in
  let* () = Free_control_wait.wait free walk in
  let face = Face_heading.screen_game_steps ~submit ~read_screen ~log_detail in
  let* () =
    Option.fold ~none:(Ok ()) ~some:(Face_heading.face face) args.heading_deg
  in
  match args.until with
  | Some until ->
      walk_to_end steps ~walk_only ~stop_on_battle:battle_ahead walk args.move
        ~until ~earliest_end_ms:args.earliest_end_ms
  | None ->
      let* () = play_legs steps ~walk_only args.move in
      Ok (log_final_screen steps walk)

(* As the fork's walk action (PokemonLZA_AutoStoryActionTable.cpp): with a
   story battle ahead, the battle HUD before the walk, or after a failed one,
   is a battle on screen. *)
let run_event steps ~walk_only ~battle_ahead walk args =
  if battle_ahead && Battle_stop.showing (battle_game_steps steps) then
    Error Battle_stop.battle_on_screen
  else
    match walk_step steps ~walk_only ~battle_ahead walk args with
    | Error _ when battle_ahead && Battle_stop.showing (battle_game_steps steps)
      ->
        Error Battle_stop.battle_on_screen
    | walked -> walked
