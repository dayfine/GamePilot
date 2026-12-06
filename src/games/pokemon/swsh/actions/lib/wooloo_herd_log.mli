(** Sword and Shield, Turffield's Gym mission: the herd's log lines that are not
    a step's ({!Wooloo_herd}). New code, no fork counterpart. *)

val tally :
  sweeps:int ->
  steps:int ->
  pushes:int ->
  cleared:int ->
  elapsed_ms:float ->
  string
(** The counts and time for the closing line:
    ["3 sweeps, 120 steps (14 pushes), 1 screens cleared, in 98.2 s"]. *)

val ignored : step:int -> at:Wooloo_push.point -> still:int -> string
(** A target ignored for not moving in [still] steps. *)

val quiet : step:int -> stall_steps:int -> where:string -> string
(** Chasing stopped after [stall_steps] steps without progress; [where] is the
    sweep's {!Wooloo_sweep.describe}. *)

val left_field : step:int -> string
(** The screen left the field and the herd clears it. *)
