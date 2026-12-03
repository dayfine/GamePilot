module M = Waypoint_map
module SMap = Map.Make (String)
module SSet = Set.Make (String)

let full_circle_deg = 360.0
let half_circle_deg = 180.0
let zero_deg = 0.0
let ms_per_sec = 1000.0
let default_wall_slide_bias_deg = 12.0
let default_stop_safety_margin = 1.5
let zero_cost = 0.0

type config = { wall_slide_bias_deg : float; stop_safety_margin : float }

let default_config =
  {
    wall_slide_bias_deg = default_wall_slide_bias_deg;
    stop_safety_margin = default_stop_safety_margin;
  }

type leg = {
  from_node : string;
  to_node : string;
  heading_deg : float;
  duration_ms : int;
  stop : M.stop_mode;
  wall_slide : M.wall_slide;
  grass : bool;
  expected_distance : float;
}

type directed_edge = {
  from_node : string;
  to_node : string;
  stop : M.stop_mode;
  wall_slide : M.wall_slide;
  grass : bool;
  camera_yaw_deg : float option;
  duration_scale : float;
  heading_override : float option;
  expected_distance : float;
  weight : float;
}

let normalize_deg deg =
  let rem = Float.rem deg full_circle_deg in
  let pos = if rem < zero_deg then rem +. full_circle_deg else rem in
  if pos = zero_deg || pos >= full_circle_deg then zero_deg else pos

let base_heading_deg ~from_pos ~to_pos =
  let dx = to_pos.M.x -. from_pos.M.x in
  let dy = to_pos.M.y -. from_pos.M.y in
  let deg = Float.atan2 dx (-.dy) *. half_circle_deg /. Float.pi in
  normalize_deg deg

let build_node_index (map : M.t) =
  List.fold_left
    (fun acc (node : M.node) -> SMap.add node.id node acc)
    SMap.empty map.nodes

let forward_directed ~dist (edge : M.edge) =
  {
    from_node = edge.from_node;
    to_node = edge.to_node;
    stop = edge.stop;
    wall_slide = edge.wall_slide;
    grass = edge.grass;
    camera_yaw_deg = edge.camera_yaw_deg;
    duration_scale = edge.duration_scale;
    heading_override = edge.heading_override;
    expected_distance = dist;
    weight = dist *. edge.duration_scale;
  }

let reverse_directed ~dist (edge : M.edge) =
  let rev = edge.reverse in
  let pick f = Option.bind rev f in
  let stop = Option.value (pick (fun r -> r.M.stop)) ~default:edge.stop in
  let wall_slide =
    match pick (fun r -> r.M.wall_slide) with
    | Some ws -> ws
    | None -> M.flip_wall_slide edge.wall_slide
  in
  let camera_yaw_deg =
    match pick (fun r -> r.M.camera_yaw_deg) with
    | Some yaw -> Some yaw
    | None -> edge.camera_yaw_deg
  in
  let duration_scale =
    Option.value
      (pick (fun r -> r.M.duration_scale))
      ~default:edge.duration_scale
  in
  let heading_override = pick (fun r -> r.M.heading_override) in
  {
    from_node = edge.to_node;
    to_node = edge.from_node;
    stop;
    wall_slide;
    grass = edge.grass;
    camera_yaw_deg;
    duration_scale;
    heading_override;
    expected_distance = dist;
    weight = dist *. duration_scale;
  }

let add_adj adj (de : directed_edge) =
  let prev = Option.value (SMap.find_opt de.from_node adj) ~default:[] in
  SMap.add de.from_node (de :: prev) adj

let build_adjacency nodes (map : M.t) =
  let step adj (edge : M.edge) =
    match
      (SMap.find_opt edge.from_node nodes, SMap.find_opt edge.to_node nodes)
    with
    | Some from_n, Some to_n ->
        let dist = M.distance from_n.M.pos to_n.M.pos in
        let adj = add_adj adj (forward_directed ~dist edge) in
        if edge.reversible then add_adj adj (reverse_directed ~dist edge)
        else adj
    | _ -> adj
  in
  List.fold_left step SMap.empty map.edges |> SMap.map List.rev

let pop_min_unvisited dists visited =
  SMap.fold
    (fun id cost best ->
      if SSet.mem id visited then best
      else
        match best with
        | None -> Some (id, cost)
        | Some (_, best_cost) when cost < best_cost -> Some (id, cost)
        | Some _ -> best)
    dists None

let relax_neighbors adj u u_cost dists prev =
  let outgoing = Option.value (SMap.find_opt u adj) ~default:[] in
  List.fold_left
    (fun (dists, prev) (de : directed_edge) ->
      let cand = u_cost +. de.weight in
      let better =
        match SMap.find_opt de.to_node dists with
        | None -> true
        | Some cur -> cand < cur
      in
      if better then
        (SMap.add de.to_node cand dists, SMap.add de.to_node de prev)
      else (dists, prev))
    (dists, prev) outgoing

let reconstruct_path ~from_node ~to_node prev =
  let rec loop cur acc =
    if String.equal cur from_node then Ok acc
    else
      match SMap.find_opt cur prev with
      | None -> Error "unreachable"
      | Some (de : directed_edge) -> loop de.from_node (de :: acc)
  in
  loop to_node []

let shortest_edges adj ~from_node ~to_node =
  let rec loop dists prev visited =
    match pop_min_unvisited dists visited with
    | None -> Error "unreachable"
    | Some (u, _) when String.equal u to_node ->
        reconstruct_path ~from_node ~to_node prev
    | Some (u, u_cost) ->
        let visited = SSet.add u visited in
        let dists, prev = relax_neighbors adj u u_cost dists prev in
        loop dists prev visited
  in
  loop (SMap.singleton from_node zero_cost) SMap.empty SSet.empty

let slide_bias_deg config = function
  | M.Left -> -.config.wall_slide_bias_deg
  | M.Right -> config.wall_slide_bias_deg
  | M.None -> zero_deg

let compile_leg config (map : M.t) nodes (de : directed_edge) =
  let from_pos =
    match SMap.find_opt de.from_node nodes with
    | Some n -> n.M.pos
    | None -> { M.x = zero_deg; y = zero_deg }
  in
  let to_pos =
    match SMap.find_opt de.to_node nodes with
    | Some n -> n.M.pos
    | None -> { M.x = zero_deg; y = zero_deg }
  in
  let heading_deg =
    match de.heading_override with
    | Some h -> normalize_deg h
    | None ->
        let base = base_heading_deg ~from_pos ~to_pos in
        let yaw = Option.value de.camera_yaw_deg ~default:map.camera_yaw_deg in
        let bias = slide_bias_deg config de.wall_slide in
        normalize_deg (base -. yaw +. bias)
  in
  let raw_ms =
    de.expected_distance /. map.units_per_sec *. ms_per_sec *. de.duration_scale
  in
  let scaled_ms =
    match de.stop with
    | M.Time -> raw_ms
    | M.Wall | M.Dialog | M.Door | M.Trainer_pan ->
        raw_ms *. config.stop_safety_margin
  in
  {
    from_node = de.from_node;
    to_node = de.to_node;
    heading_deg;
    duration_ms = int_of_float (Float.round scaled_ms);
    stop = de.stop;
    wall_slide = de.wall_slide;
    grass = de.grass;
    expected_distance = de.expected_distance;
  }

let compile_path config (map : M.t) nodes ~from_node ~to_node =
  let adj = build_adjacency nodes map in
  match shortest_edges adj ~from_node ~to_node with
  | Error _ ->
      Error
        (Printf.sprintf "No route from %S to %S in %s." from_node to_node
           map.area)
  | Ok edges -> Ok (List.map (compile_leg config map nodes) edges)

let compile ?(config = default_config) (map : M.t) ~from_node ~to_node =
  let nodes = build_node_index map in
  match (SMap.mem from_node nodes, SMap.mem to_node nodes) with
  | false, _ ->
      Error (Printf.sprintf "Unknown start node %S in %s." from_node map.area)
  | _, false ->
      Error (Printf.sprintf "Unknown target node %S in %s." to_node map.area)
  | true, true when String.equal from_node to_node -> Ok []
  | true, true -> compile_path config map nodes ~from_node ~to_node
