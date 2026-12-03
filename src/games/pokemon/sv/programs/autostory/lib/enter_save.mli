(** Entering a saved Scarlet/Violet game from the post-launch title screen:
    waits through the initial boot logo, then pulses A while polling for the
    overworld minimap until the save finishes loading or the timeout expires. *)

type game_steps = {
  sleep_ms : int -> unit;  (** Wait [ms] milliseconds. *)
  press_a : unit -> unit;  (** Press A to advance past the title screen. *)
  overworld_shown : unit -> bool;
      (** [true] when the overworld minimap is visible. *)
  now_ms : unit -> int;  (** Monotonic clock in milliseconds. *)
}
(** Game steps driven by {!run}. *)

val boot_wait_ms : int
(** Initial wait (10 s) after launch before pulsing A on the title screen. *)

val poll_wait_ms : int
(** Pause (2 s) between title-screen A pulses while waiting for the overworld.
*)

val timeout_ms : int
(** Total timeout (60 s) before reporting that the save did not load. *)

val run : log:(string -> unit) -> game_steps -> (unit, string) result
(** Navigates from SV's post-launch boot screen into the overworld. *)
