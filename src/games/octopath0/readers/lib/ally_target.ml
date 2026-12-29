let id = "octopath0.ally_target"
let box : Switch.Native_box.t = { x = 1455; y = 40; w = 260; h = 490 }

let size : White_hand.size =
  {
    narrowest = 20.;
    widest = 30.;
    shortest = 14.;
    tallest = 21.;
    least_area = 150.;
  }

let whiter_than = 180
let probes ~picture = White_hand.probe ~picture ~id ~whiter_than size box

(* The hand's left edge in each column, its top in the first row, the rows'
   pitch, and how far off it may be. *)
type grid = {
  front_x : float;
  back_x : float;
  first_y : float;
  pitch : float;
  reach : float;
}

let grid =
  { front_x = 1480.; back_x = 1685.; first_y = 73.; pitch = 135.; reach = 8. }

let near a b = Float.abs (a -. b) <= grid.reach

let place_at (x, y) : Party_member.place option =
  let r = Float.round ((y -. grid.first_y) /. grid.pitch) in
  let row = int_of_float r in
  if not (near y (grid.first_y +. (r *. grid.pitch)) && row >= 0 && row < 4)
  then None
  else if near x grid.front_x then Some { row; side = Front }
  else if near x grid.back_x then Some { row; side = Back }
  else None

let read m =
  match List.filter_map place_at (White_hand.read m id) with
  | [ place ] -> Some place
  | _ -> None
