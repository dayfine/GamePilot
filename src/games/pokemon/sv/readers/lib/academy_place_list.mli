(** Reader: the list of the Academy's places that a dorm room's door opens
    (1080p): an orange list at the left, its highlighted row a yellow bar that
    the list scrolls under, and at the right a picture of the Academy over a
    dark panel that describes the highlighted place. The list is told by three
    solid colours (the orange panel right of the scrollbar, the picture's light
    blue sky and the dark panel above its text), and a place by its
    description's white text ({!schoolyard_template}, 操場's two lines in
    Traditional Chinese, cut at 1080p): a [core.template_ncc@1] search of the
    panel. The description follows the highlight wherever the list has scrolled.
    GamePilot's own. *)

val schoolyard_template : string
(** ["src/games/pokemon/sv/assets/templates/academy_place_schoolyard.png"] from
    the repo root. *)

val probes :
  picture:Wire.box -> description:Effects.template_hash -> Wire.probe_spec list
(** The three colours and the description's search, with its template uploaded.
*)

val shown : Effects.measurements -> bool
(** The place list: the orange panel, the light blue sky and the dark panel,
    each solid; [false] when a probe is missing. *)

val min_description_score : float
(** The lowest correlation at which the description counts as found (0.6). *)

val described : Effects.measurements -> bool
(** The list {!shown} with the searched place's description, correlating
    {!min_description_score} or more: that place is highlighted. *)
