(** Where a plan's [fly] moves the map's cursor: the region's map to fly to, and
    the cursor's move from where it starts to the place, as stick pulses. Pure:
    the places come from SV's fly places table
    ([Sv_fly_places.Fly_place_table]), in px of the map at its default zoom in a
    640-wide frame. A fly within one region starts at its [from] place; after a
    switch, at the region's anchor. The move is one hold along x then one along
    y: the cursor keeps one speed however long the stick is held. *)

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

(** The icon a fly's last step puts the cursor on, as the fork's fly does
    (Programs/PokemonSV_WorldNavigation.cpp). *)
type flypoint =
  | Pokecenter  (** A Pokémon Center's icon. *)
  | Fast_travel
      (** A fast-travel icon, a blue disc with a white wing, for a flypoint with
          no Center. *)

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

type hold_model = {
  px_per_ms : float;
      (** 0.30: map px per ms held at default zoom, the same from 100 ms to 3 s
          holds (console, 110 holds); zoomed out one step, 2.4 times as many. *)
  step_px : float;
      (** 10: the cursor moves in steps of this, one game frame's move. *)
}
(** How far a held stick moves the map's cursor. *)

val hold_model : hold_model
(** The measured model. *)

val moved_px : hold_ms:int -> float
(** How far a hold of [hold_ms] moves the cursor: [px_per_ms] times it, in whole
    steps. *)

val hold_ms : px:float -> int
(** The hold that moves the cursor [px] (either way): whole steps, none under
    half a step. *)

val pulses : east_px:float -> north_px:float -> pulse list
(** The pulses that move the cursor [east_px] east and [north_px] north, in map
    px: one east or west, then one north or south ({!hold_ms} each). *)

val plan : from:place -> to_:place -> anchor:place option -> (t, string) result
(** The fly from [from] to [to_]. Within one region the cursor starts on [from];
    across regions it starts on [anchor], the target region's anchor, and the
    map is switched to [to_]'s region. The move is [to_]'s point less the
    start's, in pulses. An [Error] names the place (or the missing anchor) with
    no measured point. *)

val to_string : t -> string
(** ["map paldea, cursor -52 px east, -321 px north (1 x 167 ms west, 1 x 1067
     ms south)"], the map left out when it stays. *)
