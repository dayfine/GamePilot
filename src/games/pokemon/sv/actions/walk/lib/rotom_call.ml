module Input = Sv_actions.Story_input

type game_steps = {
  read_overworld : unit -> bool;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let ms_per_s = 1000

(* A dialog with no battle menu by the deadline is a Rotom Phone call, or a
   story talk the walk ran into: B goes through it until the overworld is back.
   B cannot close a talk's forced choice (Clive's "What do you think of
   Cassiopeia?" on a ride to the Ruchbah base's gate held a call 60 s), so
   every third press is A, which takes the choice's top row. *)
let call_limit_ms = 60_000
let a_every = 3

let call_timeout steps =
  Error
    (steps.failed "call_not_over"
       (Printf.sprintf "the call did not end in %d s." (call_limit_ms / ms_per_s)))

let clear steps =
  steps.log
    "a call interrupted the walk; going through it with B (A every third \
     press, for a forced choice).";
  let deadline = steps.now () +. float_of_int call_limit_ms in
  let rec go n =
    if steps.read_overworld () then Ok Sv_actions.Walk_interrupt.Battle_over
    else if steps.now () >= deadline then call_timeout steps
    else (
      Input.press steps.submit
        (if n mod a_every = a_every - 1 then Wire.A else Wire.B);
      go (n + 1))
  in
  go 0
