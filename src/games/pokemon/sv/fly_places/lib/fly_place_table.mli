(** SV's fly places table (src/games/pokemon/sv/fly_places/fly_places.json): the
    places a plan's [fly] names as [from] and [to], each on a region's map with
    its point there when measured, and each region's anchor, where the map's
    cursor sits after a switch to it ({!Sv_rules.Fly_route}).

    A point is in px of the map at its default zoom in a 640-wide frame, from
    the table's origin (Naranja/Uva Academy). A place's [note] says where its
    point was measured; its optional [flypoint] (["pokecenter"], the default, or
    ["fast_travel"]) which icon the fly's cursor ends on. *)

type t
(** The loaded table: its places by name and each region's anchor. *)

val format : string
(** ["gamepilot-sv-fly-places/2"]. *)

val asset : string
(** The table's path from the repo root. *)

val parse : source:string -> Yojson.Safe.t -> (t, string) result
(** The table in the JSON; errors name [source] and the field. *)

val load : unit -> (t, string) result
(** The table in {!asset}, read once. *)

val places : t -> Sv_rules.Fly_route.place list
(** In the file's order. *)

val find : t -> string -> (Sv_rules.Fly_route.place, string) result
(** The place of that name; an unknown name's error suggests the nearest. *)

val route :
  t -> from:string -> to_:string -> (Sv_rules.Fly_route.t, string) result
(** {!Sv_rules.Fly_route.plan} for the two places named, with [to_]'s region's
    anchor. *)
