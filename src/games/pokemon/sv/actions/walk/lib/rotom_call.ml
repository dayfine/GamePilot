module Input = Sv_actions.Story_input

type game_steps = {
  read_overworld : unit -> bool;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let ms_per_s = 1000

(* A dialog with no battle menu by the deadline is a Rotom Phone call: B goes
   through it (A could take an answer) until the overworld is back. *)
let call_limit_ms = 60_000

let call_timeout steps =
  Error
    (steps.failed "call_not_over"
       (Printf.sprintf "the call did not end in %d s." (call_limit_ms / ms_per_s)))

let clear steps =
  steps.log "a call interrupted the walk; going through it with B.";
  let deadline = steps.now () +. float_of_int call_limit_ms in
  let rec go () =
    if steps.read_overworld () then Ok Map_walk.Battle_over
    else if steps.now () >= deadline then call_timeout steps
    else (
      Input.press steps.submit Wire.B;
      go ())
  in
  go ()
