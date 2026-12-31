(** Where the lawn the player stands on ends, up the picture in each direction
    ahead: where neither the lawn's colour, in the sun or in shade, nor its
    smoothness goes on. A shadow across the lawn is lawn; leaves, rock and far
    scenery are not. In daylight only. GamePilot's own. *)

type edge = {
  degrees_right : float;  (** of where the camera looks; negative left *)
  row : float;  (** of the 1920x1080 frame; 0 when the lawn fills the column *)
}
(** The end of the lawn in one column of the picture. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Colour probes in 18 columns 4 degrees apart. *)

val read :
  ends_at:(foot:float -> again:float -> bool) ->
  Effects.measurements ->
  edge list option
(** The edge, left to right, without the columns that start on no lawn; [None]
    when a box is missing. The lawn stops at row [foot] and shows again from row
    [again] up: [ends_at] says whether it ended there, or a flower bed, a body
    or a rock only stands on it. *)
