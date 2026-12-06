type purpose =
  | South_wall
  | West_wall
  | Anchor_north
  | Start_row
  | Half_lane
  | Lane_north of int
  | Lane_south of int
  | Next_lane of int

type stop = Wall | Timed | Mirror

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

let leg purpose heading_deg hold_ms stop =
  { purpose; heading_deg; hold_ms; stop }

let to_wall purpose heading_deg = leg purpose heading_deg wall_ms Wall

let lane ~south_wall ~lanes ~lane_ms n =
  let back = if south_wall then Wall else Mirror in
  let up_and_back =
    [ to_wall (Lane_north n) north; leg (Lane_south n) south wall_ms back ]
  in
  if n + 1 < lanes then up_and_back @ [ leg (Next_lane n) east lane_ms Timed ]
  else up_and_back

let corner ~south_wall ~start_row_ms =
  match (south_wall, start_row_ms) with
  | true, _ -> [ to_wall South_wall south; to_wall West_wall west ]
  | false, None -> [ to_wall West_wall west ]
  | false, Some ms ->
      [
        to_wall West_wall west;
        to_wall Anchor_north north;
        leg Start_row south ms Timed;
      ]

let legs ~south_wall ~start_row_ms ~lanes ~lane_ms ~offset =
  let shift =
    if offset then [ leg Half_lane east (lane_ms / half) Timed ] else []
  in
  corner ~south_wall ~start_row_ms
  @ shift
  @ List.concat (List.init lanes (lane ~south_wall ~lanes ~lane_ms))

(* The stall detector's window (Walk_monitor's default): the player stands at
   the wall this long before the walk ends. *)
let wall_stop_lag_ms = 300.
let back_ms ~walked_ms = max 0 (int_of_float (walked_ms -. wall_stop_lag_ms))
let at_start_row = function South_wall | Start_row -> true | _ -> false

let purpose_name = function
  | South_wall -> "south wall"
  | West_wall -> "west wall"
  | Anchor_north -> "north by the west wall"
  | Start_row -> "back to the start row"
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

let leg_line t leg ~hold_ms ~took_ms =
  Printf.sprintf "SwSh herd %s: %s, %.0f deg, %d ms asked, %.1f s." (name t)
    (purpose_name leg.purpose) leg.heading_deg hold_ms (took_ms /. ms_per_s)
