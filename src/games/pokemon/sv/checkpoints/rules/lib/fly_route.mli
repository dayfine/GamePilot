(** Where a plan's [fly] moves the map's cursor, from the places it names: the
    map of the region to fly to, and the cursor's move from where it starts to
    the place, as short stick pulses. Pure: the places come from SV's fly places
    table ([Sv_fly_places.Fly_place_table]).

    A place's point is in pixels of the map at its default zoom in a 640-wide
    frame (a third of 1080p's), where the map is centred on the cursor: the
    map's own coordinates are not known. The map opens on the player's region
    with the cursor on the player, so a fly within one region starts at the
    plan's [from] place; after a switch to another region's map the cursor sits
    on that region's anchor (Paldea's Great Crater), so the fly starts there
    instead.

    The cursor speeds up on a long hold, so one long hold misses a far place.
    The move is cut instead into pulses along x then y, each held at most 150 ms
    and released before the next, so each starts from rest; a short hold of [ms]
    moves the map [7 + 0.27 * ms] px. An axis's pulses are equal, as many as
    keep each under 150 ms; an axis under 3 px gets none. *)

(** One of SV's three maps; R on the map cycles Blueberry, Paldea, Kitakami. *)
type region =
  | Paldea  (** Paldea, the base game's map. *)
  | Kitakami  (** Kitakami (The Teal Mask). *)
  | Blueberry  (** Blueberry Academy's Terarium (The Indigo Disk). *)

val region_name : region -> string
(** ["paldea"], ["kitakami"] or ["blueberry"], as the table writes it. *)

val region_of_name : string -> region option
(** {!region_name} read back. *)

type point = { x : float; y : float }
(** A point on a region's map in px at default zoom (640-wide frame); [x] grows
    east, [y] north. *)

(** The icon a fly's last step puts the cursor on, as the fork's [FlyPoint]
    (Programs/PokemonSV_WorldNavigation.cpp). *)
type flypoint =
  | Pokecenter  (** A Pokémon Center's icon ([FlyPoint::POKECENTER]). *)
  | Fast_travel
      (** A fast-travel icon, a blue disc with a white wing, for a flypoint with
          no Center ([FlyPoint::FAST_TRAVEL]). *)

val flypoint_name : flypoint -> string
(** ["pokecenter"] or ["fast_travel"], as the table writes it. *)

val flypoint_of_name : string -> flypoint option
(** {!flypoint_name} read back. *)

type place = {
  name : string;  (** The table's name for it (["naranja_uva_academy"]). *)
  region : region;  (** The map it is on. *)
  at : point option;  (** Its point, when measured. *)
  flypoint : flypoint;
      (** The icon its flypoint shows ([Pokecenter] unless the table says). *)
}
(** A fly place as the table holds it. *)

type pulse = {
  stick : float * float;
      (** The left stick's unit tilt along one axis ([x] right, [y] up). *)
  hold_ms : int;  (** How long the stick is held. *)
}
(** One stick pulse on the map. *)

type t = {
  switch_to : region option;
      (** The region's map to switch to before moving; [None] to stay on the map
          the app opens on. *)
  east_px : float;  (** The cursor's move east, in map px (west below 0). *)
  north_px : float;  (** The cursor's move north, in map px. *)
  pulses : pulse list;
      (** The move's pulses: east or west, then north or south. *)
  snap_to : flypoint;  (** The kind of icon the cursor ends on: [to_]'s. *)
}
(** The map's region and the cursor's move for one fly. *)

val pulses : east_px:float -> north_px:float -> pulse list
(** The pulses that move the cursor [east_px] east and [north_px] north, in map
    px: east or west, then north or south, as {!plan} cuts a move. *)

val plan : from:place -> to_:place -> anchor:place option -> (t, string) result
(** The fly from [from] to [to_]. Within one region the cursor starts on [from];
    across regions it starts on [anchor], the target region's anchor, and the
    map is switched to [to_]'s region. The move is [to_]'s point less the
    start's, in pulses. An [Error] names the place (or the missing anchor) with
    no measured point. *)

val to_string : t -> string
(** ["map paldea, cursor -52 px east, -321 px north (2 x 70 ms west, 7 x 144 ms
     south)"], the map left out when it stays. *)
