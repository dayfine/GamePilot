(** Where a plan's [fly] moves the map's cursor, from the places it names: the
    map of the region to fly to, and a straight stick tilt from where the cursor
    starts to the place. Pure: the places come from SV's fly places table
    ([Sv_fly_places.Fly_place_table]).

    A place's point is in "ms of full stick tilt at the map's default zoom": the
    map's own coordinates are not known, and the cursor's speed was measured
    only as stick time (about 0.91 px per ms at that zoom on console A). The map
    opens on the player's region with the cursor on the player, so a fly within
    one region starts at the plan's [from] place; after a switch to another
    region's map the cursor sits on that region's anchor (Paldea's Great
    Crater), so the fly starts there instead. *)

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
(** A point on a region's map in ms of full stick tilt at default zoom; [x]
    grows east, [y] north. *)

type place = {
  name : string;  (** The table's name for it (["naranja_uva_academy"]). *)
  region : region;  (** The map it is on. *)
  at : point option;  (** Its point, when measured. *)
}
(** A fly place as the table holds it. *)

type t = {
  switch_to : region option;
      (** The region's map to switch to before moving; [None] to stay on the map
          the app opens on. *)
  stick : float * float;
      (** The left stick's unit tilt ([x] right, [y] up), [(0., 0.)] when the
          cursor already sits on the place. *)
  hold_ms : int;  (** How long the stick is held. *)
}
(** The map's region and the cursor's move for one fly. *)

val plan : from:place -> to_:place -> anchor:place option -> (t, string) result
(** The fly from [from] to [to_]. Within one region the cursor starts on [from];
    across regions it starts on [anchor], the target region's anchor, and the
    map is switched to [to_]'s region. The stick points from the start to
    [to_]'s point, held for their distance rounded to the ms. An [Error] names
    the place (or the missing anchor) with no measured point. *)

val to_string : t -> string
(** ["map paldea, stick (-0.16, -0.99) 1075ms"], the map left out when it stays.
*)
