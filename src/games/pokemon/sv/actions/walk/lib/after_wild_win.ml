module Input = Sv_actions.Story_input
module L = Pokemon_battle.Level_up
module Steps = Sv_actions.Battle_level_up_steps

type game_steps = {
  read_screen : unit -> Story_walk.screen;
  level_up : L.game_steps;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

type timing = { watch_ms : int; quiet_ms : int; limit_ms : int }

(* Measured on Scarlet (05.01 testing-4): Crocalor's "Oh!?" came 5-6 s after
   the overworld, once the level-up panel had gone, and after A on it the
   evolution played 9 s in the field with no dialog box. *)
let timing = { watch_ms = 10_000; quiet_ms = 12_000; limit_ms = 60_000 }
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
  if answered || not (quiet s) then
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

let rec watch steps ~start =
  let* answered = answer_level_up steps in
  if answered || (steps.read_screen ()).dialog then (
    steps.log "a dialog or an evolution after the win; going through it with A.";
    go_through steps ~start ~quiet_since:None)
  else if elapsed_since steps start timing.watch_ms then Ok ()
  else (
    Input.wait steps.submit poll_ms;
    watch steps ~start)

let clear steps = watch steps ~start:(steps.now ())

let clear_dialog steps =
  steps.log
    "a dialog over the overworld (a late evolution?); going through it with A.";
  go_through steps ~start:(steps.now ()) ~quiet_since:None
