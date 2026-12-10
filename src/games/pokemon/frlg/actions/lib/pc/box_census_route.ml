module D = Pc_deposit_steps
module W = Pc_box_walk

type hand = Title | Slot of int

let columns = 6

(* pokefirered: DOWN on the box title puts the hand on the box's third slot. *)
let below_title = 2
let walk_order = List.init W.box_slots W.slot_position

let walk_index p =
  let row = p / columns and col = p mod columns in
  (row * columns) + if row mod 2 = 0 then col else columns - 1 - col

let spoiled = function
  | Title -> []
  | Slot p -> if p >= columns then [ p; p - columns ] else [ p ]

let targets ~grid ~hand =
  match grid with
  | None -> walk_order
  | Some g ->
      let held = List.mapi (fun p o -> (p, o)) g in
      List.filter
        (fun p ->
          List.mem p (spoiled hand) || List.assoc_opt p held = Some true)
        walk_order

let step hand target : D.press * hand =
  match hand with
  | Title -> (Down, Slot below_title)
  | Slot p ->
      let row = p / columns and col = p mod columns in
      let t_row = target / columns and t_col = target mod columns in
      if t_row > row then (Down, Slot (p + columns))
      else if t_row < row then (Up, Slot (p - columns))
      else if t_col > col then (Right, Slot (p + 1))
      else if t_col < col then (Left, Slot (p - 1))
      else (Wait, hand)
