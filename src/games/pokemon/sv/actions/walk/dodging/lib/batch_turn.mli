(** The turn off its line a wide-gap walk's sticks are sent with, and the one
    its frames ask for next. GamePilot's own. *)

type t = private {
  deg : float;  (** the turn the batch is sent with *)
  want : float;  (** the one the last frame asked for *)
  since_ms : float;  (** what the wait before the next turn counts from *)
  off_its_way : bool;
      (** a turn a frame asked for has taken the walk off its own way, or it was
          beside its line when it was given a new one *)
  asked_ms : float option;
      (** the frame that asked for these sticks, the ones before running on
          until they start; none when those had let go *)
}
(** A walk's turn, as the batch has it and as its frames ask. *)

val start : t
(** No turn, asked for by no frame. *)

val goes_out : t -> t
(** A batch starts: nothing but its own turn is asked for yet. *)

val wants : t -> float -> t
(** A frame asks for this one. *)

val turned : t -> at_ms:float -> t
(** The turn the frame at [at_ms] asked for is sent; the next one waits from
    then. *)

val as_it_ran : t -> at_ms:float -> t
(** The same turn is sent anew at that frame, which does not delay the next. *)

val by : t -> deg:float -> t
(** Sent with this one, once the sticks before have let go. Neither [since_ms]
    nor [off_its_way] changes. *)

val held_on : t -> at_ms:float -> t
(** The sticks before do not let go: they run on from that frame, and the next
    turn waits from it. *)

val onto_way :
  t -> deg:float -> off_its_way:bool -> at_ms:float -> turn_due:bool -> t
(** Sent with this one along a new line at that frame. The next turn waits from
    it only where [turn_due], the frame having asked for a turn as well. *)

val calm : t -> t
(** The player stands: no turn, on its own way. [since_ms] stays. *)

val fought : t -> now:float -> t
(** The same after a battle that ended [now]: the next turn waits from then. *)
