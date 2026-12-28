(** What finds one kind of landmark ahead of a run, from picture to picture. A
    new kind is a module of this shape, given to {!Landmarks_ahead.start}.
    GamePilot's own. *)

type sight = {
  heading : float;  (** degrees on the ground, right of its ahead *)
  at_ms : float;  (** of the picture it was seen in *)
}
(** Which way the landmark lies. *)

(** One kind's reader. *)
module type S = sig
  type t
  (** What a run has shown of it. *)

  val read_by : string
  (** The [read_by] of the landmarks it finds. *)

  val none : t
  (** Nothing seen yet. *)

  val begins : t -> t
  (** A race begins: its {!probes} are fixed from here on. *)

  val probes : t -> picture:Wire.box -> Wire.probe_spec list
  (** To hold through the race. *)

  val look : t -> camera:float -> Effects.measurements -> t
  (** A picture of the race, taken with the camera in this direction. *)

  val last : t -> sight option
  (** The newest it is sure of. *)
end
