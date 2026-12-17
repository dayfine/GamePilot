(** A landmark SV reads by colour, not by a template
    ({!Camera_aim.Colour_reader}): a plan's [align_camera] or a walk's [follow]
    that names a [reader] ({!Sv_rules.landmark_readers}). GamePilot's own.

    Today the item beam ({!Sv_readers.Item_beam}): its sighting is the foot of
    the tallest beam whose foot lies in the landmark's area, so [target_x] is
    where the item sits across the frame, and the area keeps beams elsewhere
    (another item, a false read) out. *)

val beam_sighting :
  Camera_aim.box -> Sv_readers.Item_beam.beam list -> Camera_aim.sighting option
(** The first (tallest) beam whose foot is in the box, as a sighting at its
    foot's x. *)

val watch :
  picture:Wire.box -> Camera_aim.landmark -> Switch.Landmark_aim.watch option
(** The reader's probes and sightings; [None] for a template landmark or a
    reader SV does not know. *)
