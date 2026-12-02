(** Sword and Shield's Save screen: the solid cyan right half and the dark "Save
    your progress" button pill. *)

(** State of the Save screen. *)
type t =
  | Not_shown  (** The Save screen is not on screen. *)
  | Prompt  (** The "Save your progress" button is highlighted. *)
  | Saving_or_done  (** Saving in progress or "You saved your progress!". *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Colour-stats probes on the cyan background and the "Save your progress"
    pill. *)

val read : Effects.measurements -> t
(** Classifies the Save screen from the current frame's measurements. *)
