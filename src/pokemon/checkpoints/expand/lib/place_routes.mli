(** Route targets that name a place ([args.target] [{"place": NAME}]), expanded
    into plain events when a plan is loaded, before it is decoded
    (Programs-As-Goals section 3). A pure rewrite of the plan's JSON
    ({!Plan_json}), so the runner, logs and watch page see plain events. The
    game gives its places and its rides (a lift to another floor); a place route
    needs where the player stands known, reckoned along the plan. *)

open Engine_expand

type spot = {
  map : string;
  tile : Grid_geometry.Tile_pos.t;
  facing : Grid_geometry.Direction.t option;
      (** [None]: any way, or not known. *)
}
(** Where the player stands, or where a route ends. *)

type ride = {
  start : spot;  (** Where the walk to the ride ends (below a lift door). *)
  event : Plan_json.fields;
      (** The ride's event but its id, why and [declared_after]: its kind,
          action and args. *)
  suffix : string;  (** The ride's id is the route's id, a dot, this. *)
  why : string;
  arrival : spot;  (** Where the ride lets the player out. *)
}
(** A ride a walk takes on the way: walk to [start], take the ride, walk on. *)

type game = {
  place : string -> (spot, string) result;
      (** The spot of the place of that name; an error says why there is none
          (an unknown name, with the nearest). *)
  ride : at:spot -> spot -> (ride option, string) result;
      (** The ride a walk from [at] to the spot takes, if it takes one. *)
}
(** What the expansion asks the game. *)

val expand :
  game -> source:string -> Yojson.Safe.t -> (Yojson.Safe.t, string) result
(** The plan with every place route expanded; a plan with none comes back as it
    was. Errors name [source] (the file) and the event: the game's, or an
    unknown position. *)
