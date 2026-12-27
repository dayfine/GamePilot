(** Where the walkable ground ends ahead, by screen sector: a drop (a ledge or
    cliff edge fallen over) or a wall (rock slid along), as a ground reader of
    the walking camera would give it, turned into ground not to run on for
    {!Sv_avoid.Pokemon_dodge.seen_rocks}. GamePilot's own: a person running on
    Area Zero's open grass steers away from the side where the grass ends.

    Distances are seconds of running from the player. *)

(** What ends the ground in a sector. *)
type what =
  | Open  (** grass as far as the sector is read *)
  | Drop  (** the ground falls away *)
  | Wall  (** rock stands up *)

type sector = {
  what : what;
  ahead : float;  (** to where the ground ends; unused when [Open] *)
}
(** One sector's reading. *)

type t = { left : sector; centre : sector; right : sector }
(** The three sectors of the walking camera's view, left to right. *)

val open_ground : t
(** Nothing ahead. *)

val bearing_deg : float
(** 20: the left and right sectors' middles, either side of the camera's view.
*)

val half_width_deg : float
(** 10: each sector spans its middle plus or minus this. *)

val reach : float
(** 3: farther than this a sector reads [Open]. *)

val sector_of : float -> [ `Left | `Centre | `Right ] option
(** The sector a bearing (degrees, > 0 right of the view) falls in; [None]
    outside the view's three sectors. *)

val rocks : t -> Sv_avoid.Overworld_camera.pokemon list
(** Points along the end of the ground across each sector that is not [Open], at
    its distance, a quarter second apart. *)

val text : t -> string
(** The reading, for the log: ["L drop 1.2 C open R wall 0.8"]. *)
