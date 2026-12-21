module S = Queue_state

type game_steps = {
  run_step : S.action -> Queue_format.step -> S.outcome;
  save_progress : S.t -> unit;
  stop_requested : unit -> bool;
}

type ending = All_done | Hard_stop of string | Stopped

(* A follow-up index past the entry's steps: nothing runs. *)
let missing_step = "no such on_pass step"

let stop_with steps state reason =
  let state = S.stopped_with state reason in
  steps.save_progress state;
  state

let rec loop steps q state =
  match S.next q state with
  | S.Finished -> (state, All_done)
  | _ when steps.stop_requested () -> (stop_with steps state "stopped", Stopped)
  | action -> run_action steps q state action

and run_action steps q state action =
  let outcome =
    match S.step_of action with
    | Some step -> steps.run_step action step
    | None -> S.Hard missing_step
  in
  let state = S.record q state action outcome in
  steps.save_progress state;
  match (outcome, state.stopped) with
  | S.Stop_asked, _ -> (state, Stopped)
  | _, Some reason -> (state, Hard_stop reason)
  | _, None -> loop steps q state

let run steps q state =
  let state = S.resumed state in
  steps.save_progress state;
  loop steps q state

(* Exit codes: a hard stop fails; a person's stop is SIGINT's 128 + 2. *)
let hard_exit = 1
let stop_exit = 130

let exit_code = function
  | All_done -> 0
  | Hard_stop _ -> hard_exit
  | Stopped -> stop_exit
