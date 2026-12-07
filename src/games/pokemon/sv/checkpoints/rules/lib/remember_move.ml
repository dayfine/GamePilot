type t = { row : int option; move_type : Move_type.t; forget_slot : int option }

let to_string { row; move_type; forget_slot } =
  Printf.sprintf "%s %s%s"
    (match row with
    | Some row -> Printf.sprintf "row %d" row
    | None -> "first row")
    (Move_type.name move_type)
    (match forget_slot with
    | None -> ""
    | Some slot -> Printf.sprintf " over slot %d" slot)
