(** PLZA's inputs as the wire sends them: a button press, a wait, and the left
    stick tilted toward an angle ({!Switch.Stick_tilt}), walking or running.
    Ported from PokemonLZA_AutoStoryConsoleBackend.cpp: a tilt asked to run is
    run (B held with the stick) unless the run walks only, as every checkpoint
    before 03.04 does in PokemonLZA_AutoStory.cpp.

    Where we differ: the fork also reads the screen 80 ms before a queued run
    ends, to queue the next slice back to back; here each run ends before the
    next screen read, as the wire's submit returns once its batch is done. *)

(** How fast a held direction moves the player. *)
type pace = Walk  (** The stick alone. *) | Run  (** The stick with B held. *)

val tilt :
  walk_only:bool ->
  pace ->
  degrees:float ->
  duration_ms:int ->
  release_ms:int ->
  (Wire.command, string) result
(** The stick held toward [degrees] for [duration_ms], then centred for
    [release_ms]. At {!Run}, unless [walk_only], B is held with it for
    [duration_ms /. run_speedup] (truncated). *)

val button : Wire.button -> hold_ms:int -> release_ms:int -> Wire.command
(** A button held for [hold_ms], then released for [release_ms]. *)

val walk_ms_of_hold : walk_only:bool -> float -> int
(** Converts wall-clock hold time in ms to walk-equivalent ms (multiplying by
    [run_speedup] when running with B). *)

val wait : int -> Wire.command
(** Nothing pressed for that many ms. *)
