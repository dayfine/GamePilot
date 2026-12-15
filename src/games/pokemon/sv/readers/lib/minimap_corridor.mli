(** Reader: how far the player stands from the centre line of the light green
    band (a valley floor, a path between cliffs) the minimap shows around the
    player, from a line fitted through each sampled row's green run nearest the
    minimap's centre. The minimap turns with the camera, so {!ratio} holds
    whichever way it faces. With no such band (a town, the sea) a reading means
    nothing: a walk asks for it only on a corridor. GamePilot's own. *)

type t = {
  offset_px : float;
      (** The player's distance right of the band's centre line (negative:
          left), 1080p pixels. *)
  half_width_px : float;  (** The band's half width there, 1080p pixels. *)
}
(** Where the player stands across the band. *)

val ratio : t -> float
(** [offset_px /. half_width_px]: 0 on the centre line, 1 (or -1) at the band's
    edge. *)

val id : int -> string
(** The probe id of the row [k] rows of 3 pixels below the minimap's centre
    (above when negative): ["sv.minimap_corridor.<k>"]. *)

val green : Wire.Line_shares.test
(** The band's light green: green over red by 5 and over blue by 50, red over
    blue by 40, green 110 or more. The camera's yellow cone and the menus'
    greens fail it, also with a capture card's colours shifted. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One [core.line_shares@1] probe per sampled row: 1 pixel tall, 324 wide,
    centred on the minimap's centre ({!Minimap_gym_icon.centre}), every 3rd row
    from 105 above it to 105 below it, but the 12 rows above and below the
    centre where the player's arrow sits. *)

val rows_read : Effects.measurements -> int
(** How many sampled rows hold a green run 12 pixels wide or more: {!read} reads
    a band from 8. *)

val read : Effects.measurements -> t option
(** The offset and half width, or [None] when fewer than 8 rows hold a green run
    12 pixels wide or more. *)
