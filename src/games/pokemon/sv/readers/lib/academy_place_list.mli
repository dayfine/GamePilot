(** Reader: the list of the Academy's places that a dorm room's door opens
    (1080p), an orange list with a yellow highlighted row at the left and a dark
    panel describing the highlighted place at the right: whether the list is
    open, and whether the highlighted place is the one a description template
    shows ({!schoolyard_template}, 操場 in Traditional Chinese, or
    {!principal_office_template}, 校長室), on whichever row the scrolled list puts
    it. GamePilot's own. *)

val schoolyard_template : string
(** ["src/games/pokemon/sv/assets/templates/academy_place_schoolyard.png"] from
    the repo root. *)

val principal_office_template : string
(** ["src/games/pokemon/sv/assets/templates/academy_place_principal_office.png"]:
    校長室's description, cut from a 640-wide run frame scaled to 1080p. *)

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
