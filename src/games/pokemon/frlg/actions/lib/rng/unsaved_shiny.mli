(** A shiny the run holds that no save in the game covers yet: a failure after
    it must not reload the save. GamePilot's own. *)

type t
(** What one checkpoint run holds. *)

val create : unit -> t
(** Nothing held. *)

val hold : t -> string -> unit
(** A shiny of this name was caught, claimed, hatched or parked. *)

val hold_caught : t -> Wild_rng.end_ -> Capture.result option -> unit
(** {!hold} for a hunt that ended with its shiny kept, a star in doubt too. *)

val saved : t -> unit
(** The game was saved: nothing is held. *)

val held : t -> string option
(** The shiny held, by name. *)

val reason : t -> string option
(** Why a run that failed is left for a person: [None] with nothing held. It
    does not say how the run failed: a queue looks for its [miss_reasons] in a
    run's ending, and would try again. *)
