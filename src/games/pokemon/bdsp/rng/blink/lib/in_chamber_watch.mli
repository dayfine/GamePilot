(** The player eye-blink watch shared by {!In_chamber_reidentifier} and
    {!In_chamber_refinement}: the eye probe's samples and the daemon's capture
    gaps since the watch began, the frame and lease bookkeeping of one poll, and
    the blink events extracted from what was seen.

    Moved out of {!In_chamber_reidentifier} unchanged so that the late
    refinement keeps watching the same subscription after the re-identifier
    locks, with every blink seen before the lock. GamePilot's own code. *)

type t
(** One watch: mutable, owned by whoever polls it. *)

val make : target_id:string -> threshold:float -> lease_renew_seconds:float -> t
(** A watch starting now ({!Effects.now}) with no samples, reading the probe
    [target_id], extracting blinks at the depth [threshold] and renewing the
    lease every [lease_renew_seconds]. *)

val start_seconds : t -> float
(** When the watch began, in daemon seconds. *)

val now_seconds : unit -> float
(** {!Effects.now} in seconds. *)

val renew_lease_if_due : t -> float -> unit
(** Renews the input lease silently ({!Effects.renew_lease}) when
    [lease_renew_seconds] have passed since the last renewal at the given daemon
    second. *)

val drain_gaps : t -> unit
(** Keeps the daemon's capture gaps reported since the last drain
    ({!Effects.take_gaps}). *)

val await_next_frame : t -> unit
(** Waits up to 1 s for a frame newer than the last one seen and keeps its eye
    score, if it has one. *)

val due_for_check : t -> float -> bool
(** Whether a second has passed since the last check at the given daemon second;
    when it has, that second becomes the last check. *)

type blinks = {
  origin : float;  (** Daemon seconds of the first sample. *)
  events : Bdsp_rng.Blink_extraction.blink_event list;
      (** Every blink seen, in seconds from [origin]. *)
  gaps : Bdsp_rng.Blink_extraction.frame_gap list;
      (** Capture gaps, in seconds from [origin]: missing frames and the
          daemon's reported gaps. *)
}
(** The blinks extracted from a watch's samples. *)

val blinks : t -> blinks option
(** The blinks seen so far; [None] before the first sample. *)

val last_event_count : t -> int
(** How many blinks the last evaluation saw. *)

val set_last_event_count : t -> int -> unit
(** Records how many blinks an evaluation saw. *)

val trim : t -> cutoff_s:float -> unit
(** Drops samples and gaps before [cutoff_s] (daemon seconds) and forgets the
    last blink count. *)

val diagnostics : t -> tick_seconds:float option -> string
(** {!In_chamber_window.format_diagnostics} of everything seen so far. *)
