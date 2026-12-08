(** Sword and Shield's area-name banner: the crimson bar with the area's name in
    white that slides in at the bottom right when the player enters a town or a
    Wild Area zone ("Bridge Field", "Wedgehurst"), over a dark grey band. There
    is no OCR here (the fork reads such text with it): the name is told apart by
    its ink, the width of the white text and how its ink spreads along it, from
    two [core.line_shares@1] probes over the name's strip, against signatures
    measured on run frames of the English game: other languages' names need
    their own. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Colour stats of the bar's right end and of the band under it, and the white
    and crimson shares of the name's strip, per column. *)

val shown : Effects.measurements -> bool
(** The bar's right end is solid crimson and the band under it dark grey. *)

type signature = {
  width : float;  (** The name's ink span over the strip's width. *)
  profile : float list;
      (** The span cut in eight, each part's mean ink share over the eight's
          mean: how the letters and word gaps spread, at any resolution. *)
}
(** What the banner's name looks like. *)

val read : Effects.measurements -> signature option
(** The name's signature while the banner is {!shown} and has settled (the
    name's ink lies whole inside the bar, centred where the banner stops). *)

val signature_to_string : signature -> string
(** ["width 0.307 profile 1.35 0.87 ..."], for a log line: how a new area's
    signature is measured. *)

val measured : (string * signature) list
(** The areas with a measured signature, by name as the English game writes it;
    another language reads none of them. *)

val max_width_gap : float
(** 0.015: how far a name's width may read from its measured one. *)

val max_profile_gap : float
(** 0.3: how far each part of a name's profile may read from its measured one.
*)

val area : Effects.measurements -> string option
(** The measured area whose signature the banner shows now. *)

val shows : string -> (Effects.measurements -> bool, string) result
(** Whether the banner shows that area's name; [Error] for an area with no
    measured signature. *)
