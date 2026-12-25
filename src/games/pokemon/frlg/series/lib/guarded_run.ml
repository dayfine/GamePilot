(* A run and the console steps around it, with the shiny it holds unsaved
   (Unsaved_shiny). The licence stop and the steps after the run come from
   Checkpoint_live_run. *)

open Checkpoints_series
open Live_checkpoint
module A = Frlg_actions

type t = {
  log : string -> unit;
  held : A.Unsaved_shiny.t;
  reset_mode : A.Rng_reset.mode;
}

(* How a run ends that failed with a shiny held: no attempt follows it. *)
let kept held ~at =
  Option.map
    (fun reason ->
      let code = Pokemon_engine.needs_takeover_code in
      Failed { at; reason = code ^ ": " ^ reason; repeats = true })
    (A.Unsaved_shiny.reason held)

let session_failed held (f : Daemon_run.failed) =
  match kept held ~at:f.at with
  | None -> failed f
  | Some outcome ->
      print_endline ("[Run] failed at " ^ f.at ^ ": " ^ f.reason);
      outcome

(* A failure outside the checkpoint's events ([why]). *)
let hand_over t ~at why =
  Option.map
    (fun reason ->
      t.log ("[Run] failed: " ^ why);
      A.Rng_reset.hand_over ~log:t.log t.reset_mode reason)
    (A.Unsaved_shiny.reason t.held)
  |> Fun.flip Option.bind (fun () -> kept t.held ~at)

let raised t e =
  let at = "raised" and reason = Printexc.to_string e in
  match hand_over t ~at reason with
  | Some outcome -> (outcome, Console_runs.Needs_takeover)
  | None ->
      (Failed { at; reason; repeats = false }, Console_runs.Failed_event)

let note_unsaved t =
  Option.iter
    (fun name ->
      t.log
        ("!!! UNSAVED SHINY: " ^ name
       ^ " is in no save yet. Save in the game before another run reloads."))
    (A.Unsaved_shiny.held t.held)

let stopped t ~at reason =
  t.log ("[Run] " ^ reason);
  note_unsaved t;
  Failed { at; reason; repeats = true }

let steps_after t ~next_frame steps outcome =
  match
    Console_session.after ~unsaved_shiny:t.held ~log:t.log ~next_frame steps
  with
  | Ok () ->
      (match outcome with Passed _ -> note_unsaved t | Failed _ -> ());
      outcome
  | Error reason ->
      let at = "save" in
      Option.value
        (hand_over t ~at reason)
        ~default:(Failed { at; reason; repeats = true })

let stop_if_licence_in_use t ~picture ~save_failure body =
  let on_stop reason =
    let outcome = stopped t ~at:"console steps" reason in
    save_failure ();
    outcome
  in
  Daemon_run.guard_session ~on_stop
    ~on_raised:(fun e -> fst (raised t e))
    (fun () -> Switch.Licence_in_use.stop_when_shown ~picture body)

let on_switch t ~picture ~save_failure ~next_frame ~save_after_pass run =
  stop_if_licence_in_use t ~picture ~save_failure (fun () ->
      let outcome, kind = run () in
      (match outcome with Failed _ -> save_failure () | Passed _ -> ());
      let steps = Console_runs.after_run ~save_after_pass kind in
      steps_after t ~next_frame steps outcome)

let when_lost t body =
  let report why =
    Option.iter
      (fun reason ->
        t.log ("[Run] failed: disconnected: " ^ why);
        A.Rng_reset.hand_over_lost ~log:t.log t.reset_mode reason)
      (A.Unsaved_shiny.reason t.held)
  in
  Daemon_run.when_lost report body
