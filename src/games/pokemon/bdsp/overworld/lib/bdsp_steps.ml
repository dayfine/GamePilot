open Grid_maps
open Grid_geometry
open Grid_planning

type costs = { grass : int; wander : int }

let default_costs = { grass = 4; wander = 3 }

(* The fork's leg costs: a tile 1, a leg 8, a stop not at a wall 50. *)
let leg_costs =
  { Leg_costs.default with per_tile = 1; per_turn = 8; per_open_stop = 50 }

type world = { maps : Connected_maps.t; costs : costs }

let world maps = { maps; costs = default_costs }

let map_of w (place : Connected_maps.place) =
  Connected_maps.map w.maps place.map

let tile w (place : Connected_maps.place) =
  Grid.find (map_of w place).tiles place.tile

(* Who stands still on the tile: a person or an item; a wanderer does not. *)
let occupant w (place : Connected_maps.place) =
  List.find_opt
    (fun (o : Map_features.map_object) ->
      Option.is_none o.wander && Tile_pos.equal o.object_pos place.tile)
    (map_of w place).objects

let in_box (box : Map_features.tile_box) (pos : Tile_pos.t) =
  pos.x >= box.top_left.x
  && pos.x <= box.bottom_right.x
  && pos.y >= box.top_left.y
  && pos.y <= box.bottom_right.y

let wandering_hazard w (place : Connected_maps.place) =
  List.exists
    (fun (o : Map_features.map_object) ->
      match o.wander with Some box -> in_box box place.tile | None -> false)
    (map_of w place).objects

let standable w place =
  match tile w place with
  | Some (Open | Tall_grass) -> Option.is_none (occupant w place)
  | _ -> false

let costed w (from : Connected_maps.place) (next : Connected_maps.place) d =
  let grass = tile w next = Some Tall_grass in
  {
    (Leg.plain_step next d) with
    wild = grass;
    connection = next.map <> from.map;
    extra_cost =
      ((if grass then w.costs.grass else 0)
      + if wandering_hazard w next then w.costs.wander else 0);
  }

(* A ledge hop is one press that moves two tiles: one tile's more cost. *)
let hopped step = { step with Leg.extra_cost = step.Leg.extra_cost + 1 }

(* Over a ledge on [next] walked its way, onto the tile past it. *)
let hop w place next d =
  match Connected_maps.neighbour w.maps next d with
  | Some landing when standable w landing ->
      Some (hopped (costed w place landing d))
  | _ -> None

let hoppable w next d =
  tile w next = Some (Ledge d) && Option.is_none (occupant w next)

let press w place d =
  match Connected_maps.neighbour w.maps place d with
  | None -> None
  | Some next when standable w next -> Some (costed w place next d)
  | Some next when hoppable w next d -> hop w place next d
  | Some _ -> None

let held_at w place d =
  match Connected_maps.neighbour w.maps place d with
  | None -> false
  | Some next -> (
      match (tile w next, occupant w next) with
      | Some Door, _ -> false
      | _, Some { kind = Npc; _ } -> false
      | _ -> Option.is_none (press w place d))

let model w =
  Step_model.simple ~compare_state:Connected_maps.compare_place ~press:(press w)
    ~held_at:(held_at w)
