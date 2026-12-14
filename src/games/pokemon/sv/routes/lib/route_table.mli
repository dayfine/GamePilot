(** SV's routes table (src/games/pokemon/sv/routes/routes.json): the long ride
    routes a plan's walk names (["route": "levincia_north_to_ridge"]) instead of
    listing their waypoints, most cut by dev/maps/sv_route_plan.py from a
    least-cost path on a colour map.

    Each route has the reference [map] its points are on, where it goes [from]
    and [to] (a place of [Sv_fly_places.Fly_place_table] or an [[x, y]] on
    [map]), the [avoid] areas the planner went round ([[x, y, rx, ry]] each),
    the [planner] command that made it, an optional [note], and its [points],
    one [[name, x, y, radius]] each, with an optional fifth item: an object of
    the waypoint's own fields (["aim": true], ...), which the walk's decoder
    reads. A point is in px of [map]. *)

(** Where a route goes from or to. *)
type place =
  | Fly_place of string  (** A place of the fly places table, by name. *)
  | Map_point of float * float  (** An [[x, y]] on the route's map. *)

type point = {
  name : string;
  x : float;
  y : float;
  radius : float;
  fields : (string * Yojson.Safe.t) list;
      (** The waypoint's own fields after [name], [to] and [radius]. *)
}
(** One waypoint of a route, in the table's order. *)

type route = {
  name : string;
  map : string;
  from : place;
  to_ : place;
  avoid : (float * float * float * float) list;
  planner : string;
  points : point list;
}
(** One route of the table. *)

type t
(** The loaded table: its routes by name. *)

val format : string
(** ["gamepilot-sv-routes/1"]. *)

val asset : string
(** The table's path from the repo root. *)

val parse :
  source:string -> fly_places:string list -> Yojson.Safe.t -> (t, string) result
(** The table in the JSON, each [from] and [to] name one of [fly_places]; errors
    name [source] and the field. *)

val load : unit -> (t, string) result
(** The table in {!asset}, its places checked against
    [Sv_fly_places.Fly_place_table], read once. *)

val routes : t -> route list
(** In the file's order. *)

val find : t -> string -> (route, string) result
(** The route of that name; an unknown name's error suggests the nearest. *)

val waypoints_json : route -> Yojson.Safe.t
(** The route's points as a plan lists them inline:
    [{"name", "to": [x, y], "radius", ...fields}] each, whole numbers as JSON
    integers. *)
