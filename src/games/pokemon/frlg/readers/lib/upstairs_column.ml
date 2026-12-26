(* On a 1920x1080 capture, x = 9, 10 and 11 put the edge at 1532, 1428 and
   1324 pixels, a tile (104 pixels) apart. Each probe is a small box in one
   screen column, on the floor's row. *)

let first_column = 8
let last_column = 14
let columns = List.init (last_column - first_column + 1) (( + ) first_column)

(* The screen column where the right edge shows when the player stands on map
   x: the player's own column plus the tiles left to the room's edge. *)
let player_screen_column = 7
let room_width = 15
let x_of_edge_column c = room_width + player_screen_column - c
let column_id c = Printf.sprintf "upstairs_column.c%d" c
let tile_share = 1. /. float_of_int room_width
let box_share = 0.02
let floor_row = 0.6

let box c : Wire.box =
  {
    x = ((float_of_int c +. 0.5) *. tile_share) -. (box_share /. 2.);
    y = floor_row;
    w = box_share;
    h = box_share;
  }

let probes =
  List.map (fun c -> Solid_color.probe ~id:(column_id c) (box c)) columns

let dark_max_sum = 120.
let light_min_sum = 300.

(* The floor is cream (244, 244, 178), the east wall blue (92, 144, 198); the
   Trade Center's steps (82, 108, 138) are neither. *)
let floor_min_red_over_blue = 30.
let wall_min_blue_over_red = 75.

type look = Dark | Light | Unclear

let room_color (mean : Wire.rgb) =
  mean.r -. mean.b >= floor_min_red_over_blue
  || mean.b -. mean.r >= wall_min_blue_over_red

let look m c =
  match Solid_color.read m (column_id c) with
  | None -> Unclear
  | Some s ->
      let sum = Solid_color.sum s.mean in
      if sum <= dark_max_sum then Dark
      else if sum >= light_min_sum && room_color s.mean then Light
      else Unclear

(* Light columns, then dark ones to the end, at least one of each. *)
let rec edge_of seen_light c = function
  | [] -> None
  | Light :: rest -> edge_of true (c + 1) rest
  | Dark :: rest when seen_light && List.for_all (( = ) Dark) rest -> Some c
  | Dark :: _ | Unclear :: _ -> None

let player_x m =
  let looks = List.map (look m) columns in
  Option.map x_of_edge_column (edge_of false first_column looks)
