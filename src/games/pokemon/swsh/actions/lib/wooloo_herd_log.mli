(** Sword and Shield, Turffield's Gym mission: the herd's log lines
    ({!Wooloo_herd}). New code, no fork counterpart. *)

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

val step :
  step:int ->
  where:string ->
  in_pen:int ->
  landed:int ->
  nearest_px:float option ->
  tracked:string ->
  what:string ->
  look_ms:float ->
  took_ms:float ->
  moved_ms:float ->
  stalled:bool ->
  string
(** A step's line: where the sweep is, the wool in the pen and at the mat, the
    player's distance to the nearest wool in the pen, which wool moved, the
    move, its times and how long the player moved. *)
