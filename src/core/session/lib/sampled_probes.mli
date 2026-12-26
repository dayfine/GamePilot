(** Probes too slow to read on every picture: subscribed for one look, then off
    for a while, and so on.

    The daemon reads every probe on its one thread, so a set that takes longer
    than the time between two pictures leaves its ring of pictures full and
    every picture late (about 300 ms). Off long enough, the ring empties again.
    The daemon has begun the next picture by the time it hears the set is to go
    off, so a look is usually two pictures. *)

type t
(** One set. *)

(** What an answer of the daemon says of the set. *)
type answered =
  | Not_its  (** another request's *)
  | Now_on  (** the daemon reads the set *)
  | Now_off  (** it reads none of it *)
  | Now_refused  (** it refused the request: the set is done ({!refusal}) *)

val start :
  send:(Wire.call -> int) -> rest_ms:float -> Wire.probe_spec list -> t
(** Asks for the set; [send] sends a request and returns its id. *)

val ids : t -> string list
(** Its probes' ids. *)

val picture : t -> send:(Wire.call -> int) -> Wire.frame -> unit
(** The frame just taken: asks for the set to go off after a look, and on again
    after [rest_ms] of pictures without one. *)

val answered : t -> int -> (Wire.json, Wire.error) result -> answered
(** The daemon answered this request. *)

val refusal : t -> Wire.error option
(** Why the daemon refused the set, which is no use any more. *)

val leave : t -> unit
(** Nobody looks any more: the set goes off once the look under way is over, and
    its rest is counted on. *)

val wanted : t -> bool
(** Not left. *)

val take_up : t -> rest_ms:float -> Wire.probe_spec list -> bool
(** Goes on with the set where it was, with this rest from now on, if these are
    its probes; whether they are. *)

val over : t -> bool
(** Left, and off: the daemon reads none of it. *)
