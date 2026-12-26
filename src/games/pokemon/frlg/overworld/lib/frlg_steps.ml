open Grid_maps
open Grid_geometry
open Grid_planning
module W = Warp_steps

type costs = {
  grass : int;
  warp : int;
  wander : int;
  trainer_line : int;
  thin_ice : int;
}

let default_costs =
  { grass = 3; warp = 10; wander = 8; trainer_line = 100; thin_ice = 50 }

type world = {
  maps : Connected_maps.t;
  hidden : Map_features.map_object -> bool;
  costs : costs;
  edge_stalls : bool;
  rock_stairs : Rock_stairs.t;
  cut : Gate_state.t;
  walked_up : Connected_maps.place list;
  boulders : Moved_boulders.t;
  landings : Warp_steps.landings;
  avoid_holes : bool;
}

let world ?(hidden = fun _ -> false) ?(edge_stalls = true)
    ?(rock_stairs = Rock_stairs.none) maps =
  {
    maps;
    hidden;
    costs = default_costs;
    edge_stalls;
    rock_stairs;
    cut = Gate_state.new_game;
    walked_up = [];
    boulders = Moved_boulders.none;
    landings = Warp_steps.landings maps;
    avoid_holes = true;
  }

let with_avoid_holes w ~avoid_holes = { w with avoid_holes }
let with_walked_up w places = { w with walked_up = places @ w.walked_up }

let walked_up_to w (place : Connected_maps.place) =
  List.exists (fun p -> Connected_maps.compare_place p place = 0) w.walked_up

let map_of w (place : Connected_maps.place) =
  Connected_maps.map w.maps place.map

let tile_at (map : Map_data.t) pos = Grid.find map.tiles pos

let cut_open w (map : Map_data.t) pos =
  match Gate_tiles.gate_at map pos with
  | Some gate -> Gate_tiles.gate_is_open map w.cut gate
  | None -> false

(* The tile for walking: a cut tree's gate as {!cut} has it. *)
let walk_tile w (map : Map_data.t) pos =
  match tile_at map pos with
  | Some Gate -> Some (Gate_tiles.resolved_tile map w.cut pos)
  | kind -> kind

(* A shut gate's cut tree on its tile; a pushed boulder where it went. *)
let object_at w (map : Map_data.t) pos =
  List.find_opt
    (fun (o : Map_features.map_object) ->
      Moved_boulders.object_tile w.boulders map o = Some pos
      && (not (w.hidden o))
      && not (cut_open w map pos))
    map.objects

let cut_gate w (place : Connected_maps.place) =
  let map = map_of w place in
  match Gate_tiles.gate_at map place.tile with
  | Some { control = Flag { opener = Cut; _ }; gate_id; _ } ->
      Some (Gate_state.gate_key ~map:map.name ~gate:gate_id)
  | Some _ | None -> None

let with_tree_cut w place =
  Option.map
    (fun key ->
      {
        w with
        cut = { w.cut with opened = Gate_state.Names.add key w.cut.opened };
      })
    (cut_gate w place)

let trees_regrown w = { w with cut = Gate_state.new_game }

let with_boulder_pushed w (place : Connected_maps.place) d tiles =
  let map = (map_of w place).name in
  {
    w with
    boulders = Moved_boulders.pushed w.boulders ~map ~player:place.tile d tiles;
  }

let boulders_back w =
  { w with boulders = Moved_boulders.back w.boulders w.maps }

let wander_at w = People_reach.wander_at ~hidden:w.hidden

let may_wander_onto w (place : Connected_maps.place) =
  wander_at w (map_of w place) place.tile

let in_trainer_line w = People_reach.in_trainer_line ~hidden:w.hidden

(* Whether a tile can be stepped onto moving [d], on foot. *)
let enterable kind d =
  match (kind : Tile_kind.t) with
  | Open | Tall_grass | Stop_spin | Strength_button -> true
  | Fall_hole | Ice | Thin_ice -> true
  | Closed_side side -> side <> Direction.opposite d
  | Wall | Water | Ledge _ | Door | Sign | Outside | Spin _ | Gate -> false

let leaves kind d =
  match (kind : Tile_kind.t) with Closed_side side -> side <> d | _ -> true

(* Where an arrival leaves the player and their facing, pressing [d]: a drop
   lands them on its tile facing south (GetAdjustedInitialDirection); a door or
   cave mouth walks them a tile south; an exit mat faces them away from it. *)
let arrive w ~fell (arrival : Connected_maps.place) d =
  let map = Connected_maps.map w.maps arrival.map in
  if fell then (arrival, Direction.South)
  else if W.walks_out w.landings map arrival.tile then
    ({ arrival with tile = Tile_pos.next arrival.tile South }, Direction.South)
  else
    match W.warp_at w.landings map arrival.tile with
    | Some { enter = Walk way; _ } -> (arrival, Direction.opposite way)
    | _ -> (arrival, d)

let warp_step w (next, facing) d =
  let step = Leg.plain_step next d in
  {
    step with
    warped = true;
    ends_leg = true;
    facing;
    extra_cost = w.costs.warp;
  }

let take_warp w (warp : Map_features.warp) d =
  Connected_maps.warp_arrival w.maps warp
  |> Option.map (fun a -> warp_step w (arrive w ~fell:warp.one_way a d) d)

let on_water w (place : Connected_maps.place) =
  Surf_tiles.on_water (map_of w place) place.tile

let on_wild w (place : Connected_maps.place) =
  tile_at (map_of w place) place.tile = Some Tall_grass || on_water w place

let costed w (place : Connected_maps.place) (next : Connected_maps.place) d =
  let map = map_of w next in
  let water = on_water w next in
  let kind = tile_at map next.tile in
  let grass = kind = Some Tall_grass in
  let step = Leg.plain_step next d in
  {
    step with
    wild = grass || water;
    (* Surfing off onto land ends the leg. *)
    ends_leg = on_water w place && not water;
    connection = next.map <> place.map;
    extra_cost =
      ((if grass then w.costs.grass else 0)
      + (if wander_at w map next.tile then w.costs.wander else 0)
      + (if kind = Some Thin_ice then w.costs.thin_ice else 0)
      + if in_trainer_line w map next.tile then w.costs.trainer_line else 0);
  }

(* Where a step onto [target] (on [place]'s map or across its edge) lands:
   over a ledge walked into its way (not surfing), two tiles on. Walls, signs,
   shut gates, objects, boulders and levels stop it; so does water, on foot. *)
let landing w ~surfing d (target : Connected_maps.place) =
  let map = map_of w target in
  let free (p : Connected_maps.place) =
    match walk_tile w map p.tile with
    | Some kind ->
        Surf_tiles.enters ~surfing map p.tile ~on_foot:(enterable kind d)
        && (not (Level_change.step_blocked ~surfing map d target.tile p.tile))
        && Option.is_none (object_at w map p.tile)
        && not (walked_up_to w p)
    | None -> false
  in
  match tile_at map target.tile with
  | Some (Ledge way) when way = d && not surfing ->
      let beyond = { target with tile = Tile_pos.next target.tile d } in
      if free beyond then Some beyond else None
  | _ -> if free target then Some target else None

let on_ice w (p : Connected_maps.place) = tile_at (map_of w p) p.tile = Some Ice

(* Where a step onto [p] stops: on over ice (Ice_floor). *)
let slid w d p =
  Ice_floor.slide_end ~on_ice:(on_ice w) p ~ahead:(fun p ->
      landing w ~surfing:false d { p with tile = Tile_pos.next p.tile d })

(* The step onto [target], taking a warp the player lands on (a ladder or cave
   mouth warps after the step); none onto a hole while the world avoids them.
   A step onto ice slides on, a leg of its own. *)
let step_onto w place d target =
  Option.bind
    (landing w ~surfing:(on_water w place) d target)
    (fun (onto : Connected_maps.place) ->
      let p = slid w d onto in
      match W.warp_at w.landings (map_of w p) p.tile with
      | _ when w.avoid_holes && W.hole_at w.landings (map_of w p) p.tile -> None
      | Some warp when W.warps_on_step warp -> take_warp w warp d
      | _ when on_ice w onto ->
          Some { (costed w place p d) with starts_leg = true; ends_leg = true }
      | _ -> Some (costed w place p d))

let press w (place : Connected_maps.place) d =
  let map = map_of w place in
  let ahead = Tile_pos.next place.tile d in
  (* An exit mat walked off its way, or a door ahead going north, warps with no
     step. *)
  match
    (W.exit_mat w.landings map place.tile d, W.door_ahead w.landings map ahead d)
  with
  | Some warp, _ | None, Some warp -> take_warp w warp d
  | None, None ->
      let here =
        Option.value (walk_tile w map place.tile) ~default:Tile_kind.Open
      in
      if not (leaves here d) then None
      else if Grid.contains map.tiles ahead then
        step_onto w place d { place with tile = ahead }
      else
        Option.bind
          (Connected_maps.across_edge w.maps place d)
          (step_onto w place d)

let sign_read map ahead d =
  tile_at map ahead = Some Tile_kind.Sign
  && (d = Direction.North || d = Direction.South)

let stands_still (o : Map_features.map_object) =
  Option.is_none o.wander && Option.is_none o.trainer
  && not (Come_and_go_people.listed o || Moved_boulders.is_boulder o)

let edge_leads_on (map : Map_data.t) d =
  List.exists (fun (c : Map_features.connection) -> c.side = d) map.connections

(* Whether what stands ahead keeps a held player where they are: never a hole,
   which a held press drops through even when the walk avoids it. *)
let holds_ahead w (place : Connected_maps.place) (map : Map_data.t) ahead d =
  match tile_at map ahead with
  | Some (Ledge _) -> false
  | Some _ when W.hole_at w.landings map ahead -> false
  | Some _ ->
      (not (walked_up_to w { place with tile = ahead }))
      && Option.fold ~none:true ~some:stands_still (object_at w map ahead)
  | None -> not (edge_leads_on map d)

let held_at w (place : Connected_maps.place) d =
  let map = map_of w place in
  let ahead = Tile_pos.next place.tile d in
  Option.is_none (press w place d)
  && (not (W.off_maps w.landings w.maps map place.tile d))
  && (not (sign_read map ahead d))
  && holds_ahead w place map ahead d

let sign_ahead w (place : Connected_maps.place) d =
  sign_read (map_of w place) (Tile_pos.next place.tile d) d

let walked_out_onto w (place : Connected_maps.place) =
  let map = map_of w place in
  let doorway = Tile_pos.next place.tile North in
  Grid.contains map.tiles doorway && W.walks_out w.landings map doorway

let on_rock_stair w (place : Connected_maps.place) =
  Rock_stairs.on w.rock_stairs ~map:(map_of w place).name place.tile

let slow_step w place (d : Direction.t) next =
  match d with
  | North -> on_rock_stair w place
  | South -> on_rock_stair w next
  | East | West -> false

let hop_tiles w (place : Connected_maps.place) d =
  let map = map_of w place in
  match tile_at map (Tile_pos.next place.tile d) with
  | Some (Ledge way) when way = d -> 2
  | _ -> 1

let slide_tiles w (place : Connected_maps.place) d =
  match press w place d with
  | Some { next; warped = false; _ }
    when next.map = place.map
         && on_ice w { place with tile = Tile_pos.next place.tile d } ->
      Some (abs (next.tile.x - place.tile.x) + abs (next.tile.y - place.tile.y))
  | _ -> None

let model w =
  Step_model.simple ~compare_state:Connected_maps.compare_place ~press:(press w)
    ~held_at:(held_at w)
