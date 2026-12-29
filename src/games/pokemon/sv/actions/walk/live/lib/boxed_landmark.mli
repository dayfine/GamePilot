(** A landmark that a picture reader finds as one box: which way it lies, from
    picture to picture of a run. GamePilot's own. *)

(** What finds the box. *)
module type Reader = sig
  val read_by : string
  (** The [read_by] of the landmarks it finds. *)

  val probes : picture:Wire.box -> Wire.probe_spec list
  (** What {!read} needs. *)

  val read : Effects.measurements -> Switch.Native_box.t option
  (** The box around the landmark; none when the picture shows none. *)
end

(** The landmark's edges are those of the newest box. *)
module Make (_ : Reader) : Landmark_reader.S
