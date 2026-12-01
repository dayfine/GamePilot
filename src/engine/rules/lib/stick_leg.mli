(** One timed left-stick leg. *)

type t = {
  angle_deg : float;  (** Degrees clockwise from up. *)
  walk_ms : int;  (** Time to hold the stick, in milliseconds. *)
}
(** A direction and a duration. *)

val to_string : t -> string
(** The leg as written in a plan, such as [[90, 500]]. *)
