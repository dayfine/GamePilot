(** The left stick for running aside of where the camera looks. From [aimed] in
    [dev/sv/battle_escape.py]. *)

val toward : float -> float * float
(** Fully pushed, so many degrees right of the camera's direction. A part the
    game would not count is left out or made as large as it counts: no way lies
    within 6 degrees of straight ahead except straight ahead. *)
