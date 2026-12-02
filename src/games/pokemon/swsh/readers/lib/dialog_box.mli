(** Sword and Shield's bottom dialog box: the solid white rounded text box and
    the dark cutscene dialog box. *)

(** Dialog box state on screen. *)
type t =
  | No_dialog  (** Neither white nor dark dialog box is showing. *)
  | White_dialog  (** Standard white bottom dialog box. *)
  | Black_dialog  (** Dark bottom dialog box (cutscene / battle narration). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Colour-stats probe on the bottom dialog box's quiet lower border. *)

val read : Effects.measurements -> t
(** Classifies the dialog box from the current frame's measurements. *)
