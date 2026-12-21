(* On a 1920x1080 capture, x = 2 and x = 6 put the west wall's edge at 699
   and 283 pixels, a tile (104 pixels) apart. Each probe is a small box in one
   screen column, two rows above the player. *)

let first_column = 0
let last_column = 6
let columns = List.init (last_column - first_column + 1) (( + ) first_column)

(* Map x = -1 (black) shows in screen column 6 - x: the player stands in
   screen column 7. *)
let x_of_last_dark c = last_column - c
let column_id c = Printf.sprintf "downstairs_column.c%d" c
let room_width = 15
let tile_share = 1. /. float_of_int room_width
let box_share = 0.02
let wall_row = 0.36

let box c : Wire.box =
  {
    x = ((float_of_int c +. 0.5) *. tile_share) -. (box_share /. 2.);
    y = wall_row;
    w = box_share;
    h = box_share;
  }

let probes =
  List.map (fun c -> Solid_color.probe ~id:(column_id c) (box c)) columns

let dark_max_sum = 120.
let light_min_sum = 300.

type look = Dark | Light | Unclear

let look m c =
  match Solid_color.read m (column_id c) with
  | None -> Unclear
  | Some s ->
      let sum = Solid_color.sum s.mean in
      if sum <= dark_max_sum then Dark
      else if sum >= light_min_sum then Light
      else Unclear

(* Dark columns from the picture's left edge, then light ones to column 6,
   at least one of each. *)
let rec last_dark c = function
  | [] -> None
  | Dark :: rest -> (
      match rest with
      | Light :: _ -> if List.for_all (( = ) Light) rest then Some c else None
      | _ -> last_dark (c + 1) rest)
  | Light :: _ | Unclear :: _ -> None

let player_x m =
  let looks = List.map (look m) columns in
  Option.map x_of_last_dark (last_dark first_column looks)
