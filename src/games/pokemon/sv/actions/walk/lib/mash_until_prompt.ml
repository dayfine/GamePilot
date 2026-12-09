type game_steps = {
  read_dialog : unit -> Sv_readers.Dialog_box.t;
  press_a : unit -> unit;
  wait : int -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
}

let poll_ms = 250

let timed_out steps ~limit_ms =
  steps.failed "prompt_failed"
    (Printf.sprintf "no choice prompt within %d ms of pressing A on dialogs."
       limit_ms)

(* What to do on one read: [Wait since] carries when the box first showed
   without its arrow on every read since ([None]: it has not). *)
type next = Press_a | Wait of float option | Prompt

let next ~settle_ms ~t ~arrowless_since (dialog : Sv_readers.Dialog_box.t) =
  match (dialog, arrowless_since) with
  | Finished, _ -> Press_a
  | No_dialog, _ -> Wait None
  | Printing, None -> Wait (Some t)
  | Printing, Some since ->
      if t -. since >= float_of_int settle_ms then Prompt else Wait (Some since)

let run steps ~settle_ms ~limit_ms =
  let deadline = steps.now () +. float_of_int limit_ms in
  let rec go arrowless_since =
    let t = steps.now () in
    if t > deadline then Error (timed_out steps ~limit_ms)
    else
      match next ~settle_ms ~t ~arrowless_since (steps.read_dialog ()) with
      | Prompt -> Ok ()
      | Press_a ->
          steps.press_a ();
          go None
      | Wait since ->
          steps.wait poll_ms;
          go since
  in
  go None
