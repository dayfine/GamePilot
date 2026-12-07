type t = { row : int; move_type : Move_type.t; forget_slot : int option }

let to_string { row; move_type; forget_slot } =
  Printf.sprintf "row %d %s%s" row (Move_type.name move_type)
    (match forget_slot with
    | None -> ""
    | Some slot -> Printf.sprintf " over slot %d" slot)
