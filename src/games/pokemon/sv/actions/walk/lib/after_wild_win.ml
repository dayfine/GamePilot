module Input = Sv_actions.Story_input
module L = Pokemon_battle.Level_up
module Steps = Sv_actions.Battle_level_up_steps

type game_steps = {
  read_screen : unit -> Story_walk.screen;
  read_battle_menu : unit -> bool;
  level_up : L.game_steps;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

type timing = {
  watch_ms : int;
  talk_watch_ms : int;
  quiet_ms : int;
  limit_ms : int;
}

(* An evolution's first line can come 5-6 s after the overworld returns, and
   the evolution then plays about 9 s with no dialog box. A walk that expects
   no talk catches a later one as it walks ({!clear_dialog}, {!answer_shown}),
   so it watches 2 s; a walk to a talk would take the "Oh!?" for its talk. *)
let timing =
  {
    watch_ms = 2_000;
    talk_watch_ms = 10_000;
    quiet_ms = 12_000;
    limit_ms = 60_000;
  }

let poll_ms = 400
let ms_per_s = 1000
let quiet (s : Story_walk.screen) = s.overworld && not s.dialog
let elapsed_since steps t ms = steps.now () -. t >= float_of_int ms

let not_over steps =
  Error
    (steps.failed "after_win_dialog_not_over"
       (Printf.sprintf "the dialog after a wild win did not end in %d s."
          (timing.limit_ms / ms_per_s)))

let level_up_shown (o : L.outcome) =
  o.evolution <> L.No_evolution || o.declined <> []

(* An evolution or a move to learn showing now, answered by the shared
   Level_up's decisions; [Ok false] when none shows. *)
let answer_level_up steps =
  match L.run steps.level_up Steps.policy ~members:Steps.party with
  | Error why -> Error (steps.failed "after_win_level_up_failed" why)
  | Ok outcomes -> Ok (List.exists level_up_shown outcomes)

let ( let* ) = Result.bind

(* A on a dialog box once no Yes/No shows (Level_up answers those first), as
   the fork's battles press A: B on an evolution's first line in the field
   ("Oh!?") or in its scene cancels it. *)
let rec go_through steps ~start ~quiet_since =
  let* answered = answer_level_up steps in
  let s = steps.read_screen () in
  if (not answered) && steps.read_battle_menu () then (
    steps.log "a new wild battle's menu after the win: the walk fights it.";
    Ok ())
  else if answered || not (quiet s) then
    if elapsed_since steps start timing.limit_ms then not_over steps
    else (
      if s.dialog then Input.press steps.submit Wire.A
      else Input.wait steps.submit poll_ms;
      go_through steps ~start ~quiet_since:None)
  else
    match quiet_since with
    | Some t when elapsed_since steps t timing.quiet_ms -> Ok ()
    | _ ->
        let since = Option.value quiet_since ~default:(steps.now ()) in
        Input.wait steps.submit poll_ms;
        go_through steps ~start ~quiet_since:(Some since)

let hold_ms = 1000
let hold_poll_ms = 250

(* The overworld on every look for [hold_ms]: a fire move's flames cross the
   minimap's ball box for about 0.5 s and read as the overworld mid-turn, where
   the overworld after a win stays. GamePilot's own: the fork's walk battles
   take one look. *)
let held steps =
  let start = steps.now () in
  let rec look () =
    elapsed_since steps start hold_ms
    ||
    (Input.wait steps.submit hold_poll_ms;
     (steps.read_screen ()).overworld && look ())
  in
  look ()

let rec watch steps ~start ~watch_ms =
  let* answered = answer_level_up steps in
  if answered || (steps.read_screen ()).dialog then (
    steps.log "a dialog or an evolution after the win; going through it with A.";
    go_through steps ~start ~quiet_since:None)
  else if elapsed_since steps start watch_ms then Ok ()
  else (
    Input.wait steps.submit poll_ms;
    watch steps ~start ~watch_ms)

let clear steps ~expect_talk =
  let watch_ms =
    if expect_talk then timing.talk_watch_ms else timing.watch_ms
  in
  watch steps ~start:(steps.now ()) ~watch_ms

let answer_shown steps =
  let start = steps.now () in
  let* answered = answer_level_up steps in
  if answered then (
    steps.log "an evolution or a move to learn during the walk; answered.";
    Result.map (fun () -> true) (go_through steps ~start ~quiet_since:None))
  else Ok false

(* Not held: an evolution or a move to learn after a real win is answered
   here, as the fight's B on it would cancel an evolution. *)
let over steps = if held steps then Ok true else answer_shown steps

let clear_dialog steps =
  steps.log
    "a dialog over the overworld (a late evolution?); going through it with A.";
  go_through steps ~start:(steps.now ()) ~quiet_since:None
