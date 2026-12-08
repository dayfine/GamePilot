(** An [align_camera] action's landmark, as a SwSh plan gives it: its template,
    area and target, and how the template is matched ([match]: [mse], the
    default, with an optional [max_score]; or [ncc] with a [min_score] and
    optional [scales], the template sizes to try, each 0.5 to 2.0, default
    [[1.0]]). *)

val fields : string list
(** The landmark's arg names. *)

val landmark :
  where:string -> Json_field.obj -> (Camera_aim.landmark, string) result
(** The landmark the args declare, or why they do not declare one. *)
