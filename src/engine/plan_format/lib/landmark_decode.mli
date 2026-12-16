(** An [align_camera] action's landmark, as a plan gives it: its template, area
    and target, and how the template is matched ([match]: [mse], the default,
    with an optional [max_score]; or [ncc] with a [min_score] and optional
    [scales], the template sizes to try, each 0.5 to 2.0, default [[1.0]]). Or,
    in place of [template] and [match], a [reader]: one of the game's own colour
    readers, read on each frame in the area, whose [target_x] is where the
    landmark's centre sits ({!Camera_aim.Colour_reader}). *)

val fields : string list
(** The landmark's arg names. *)

val landmark :
  ?readers:string list ->
  where:string ->
  Json_field.obj ->
  (Camera_aim.landmark, string) result
(** The landmark the args declare, or why they do not declare one. [readers] are
    the names a [reader] may take (none by default: the game reads no landmark
    by colour). *)
