module B = Box_view

type corner = Top_left | Top_right

type t = {
  corner : corner;
  route : Wire.button list;
  selection : Wire.button list;
}

let ring = 2 * B.columns
let last_col = B.columns - 1

let corner_slot pane corner : B.slot =
  {
    pane;
    row = 0;
    col = (match corner with Top_left -> 0 | Top_right -> last_col);
  }

let selection corner =
  let across : Wire.button =
    match corner with Top_left -> Right | Top_right -> Left
  in
  (Wire.A :: List.init last_col (fun _ -> across))
  @ List.init (B.slot_rows - 1) (fun _ -> Wire.Down)
  @ [ Wire.A ]

let ring_place (s : B.slot) =
  (match s.pane with Home_box -> 0 | Game_box -> B.columns) + s.col

let across ~from ~target =
  let right = (((target - from) mod ring) + ring) mod ring in
  let left = (ring - right) mod ring in
  if right <= left then List.init right (fun _ -> Wire.Right)
  else List.init left (fun _ -> Wire.Left)

let to_slot ~(from : B.slot) ~(target : B.slot) =
  let rows = target.row - from.row in
  List.init (abs rows) (fun _ -> if rows < 0 then Wire.Up else Wire.Down)
  @ across ~from:(ring_place from) ~target:(ring_place target)

let route_to (from : B.slot) pane corner =
  List.init from.row (fun _ -> Wire.Up)
  @ across ~from:(ring_place from)
      ~target:(ring_place (corner_slot pane corner))

let plan_for from pane corner =
  { corner; route = route_to from pane corner; selection = selection corner }

let plan ~from ~pane =
  let left = plan_for from pane Top_left
  and right = plan_for from pane Top_right in
  if List.length right.route < List.length left.route then right else left
