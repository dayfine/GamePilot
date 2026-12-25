(** Whether a request the program sends matches the wire log's, and how the
    replay names a request in a divergence. *)

(** Whether the program may subscribe probes the recording never had. *)
type new_probes =
  | Refused  (** No new probe. *)
  | Allowed of string list  (** New probes with these ids. *)

type probes = {
  allowed : new_probes;
  logged : string list;  (** Every probe id the log's client subscribes. *)
  added : string list;
      (** The ids of new probes the program has subscribed so far. *)
}
(** What the replay knows of probe ids at a point of the log. *)

val describe : Wire.message -> string
(** A request's method and id, with its commands or probe ids. *)

val differing_field :
  probes -> expected:Wire.request -> actual:Wire.request -> string option
(** The first field in which [actual] differs from the log's [expected] of the
    same method: a subscribe may add allowed new probes, an unsubscribe may name
    the ones added so far. *)

val after : probes -> expected:Wire.message -> actual:Wire.message -> probes
(** [probes] once [actual] is sent for the log's [expected]: a subscribe's new
    ids added. *)

val unused : probes -> string list
(** The allowed new probe ids the program never subscribed. *)
