type purpose =
  | South_wall
  | West_wall
  | Half_lane
  | Lane_north of int
  | Lane_south of int
  | Next_lane of int

type stop = Wall | Timed

type leg = {
  purpose : purpose;
  heading_deg : float;
  hold_ms : int;
  stop : stop;
}

let wall_ms = 8000
let north = 0.
let east = 90.
let south = 180.
let west = 270.
let half = 2
let offset ~sweep = sweep mod half = 0

let to_wall purpose heading_deg =
  { purpose; heading_deg; hold_ms = wall_ms; stop = Wall }

let east_for purpose hold_ms =
  { purpose; heading_deg = east; hold_ms; stop = Timed }

let lane ~lanes ~lane_ms n =
  let up_and_back =
    [ to_wall (Lane_north n) north; to_wall (Lane_south n) south ]
  in
  if n + 1 < lanes then up_and_back @ [ east_for (Next_lane n) lane_ms ]
  else up_and_back

let legs ~lanes ~lane_ms ~offset =
  let corner = [ to_wall South_wall south; to_wall West_wall west ] in
  let shift = if offset then [ east_for Half_lane (lane_ms / half) ] else [] in
  corner @ shift @ List.concat (List.init lanes (lane ~lanes ~lane_ms))

let purpose_name = function
  | South_wall -> "south wall"
  | West_wall -> "west wall"
  | Half_lane -> "half a lane east"
  | Lane_north n -> Printf.sprintf "lane %d north" (n + 1)
  | Lane_south n -> Printf.sprintf "lane %d south" (n + 1)
  | Next_lane n -> Printf.sprintf "lane %d east" (n + 1)

type tally = {
  number : int;
  started_ms : float;
  first_wool : int option;
  last_wool : int;
  lane_started_ms : float;
  lane_wool : int;
}

let ms_per_s = 1000.

let start_tally ~number ~now =
  {
    number;
    started_ms = now;
    first_wool = None;
    last_wool = 0;
    lane_started_ms = now;
    lane_wool = 0;
  }

let name t =
  Printf.sprintf "sweep %d%s" t.number
    (if offset ~sweep:t.number then " (half a lane east)" else "")

let lane_started t ~now ~wool =
  let first_wool = Some (Option.value t.first_wool ~default:wool) in
  { t with first_wool; lane_started_ms = now; lane_wool = wool }

let lane_ended t ~now ~lane ~wool =
  ( { t with last_wool = wool },
    Printf.sprintf "SwSh herd %s, lane %d: %.1f s, wool %d -> %d." (name t)
      (lane + 1)
      ((now -. t.lane_started_ms) /. ms_per_s)
      t.lane_wool wool )

let sweep_line t ~now =
  Printf.sprintf "SwSh herd %s: %.1f s, wool %d -> %d." (name t)
    ((now -. t.started_ms) /. ms_per_s)
    (Option.value t.first_wool ~default:0)
    t.last_wool
