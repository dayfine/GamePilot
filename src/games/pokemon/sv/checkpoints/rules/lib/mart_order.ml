type buy = { row : int; item : string; quantity : int; price : int }
type t = { badges : int; budget : int option; buys : buy list }

let max_quantity = 999
let cost b = b.quantity * b.price

let buy_to_string b =
  Printf.sprintf "%d %s (row %d, $%d)" b.quantity b.item b.row (cost b)

let to_string t =
  let budget =
    Option.fold ~none:"" ~some:(Printf.sprintf ", budget $%d") t.budget
  in
  let buys =
    match t.buys with
    | [] -> "nothing"
    | bs -> String.concat "; " (List.map buy_to_string bs)
  in
  Printf.sprintf "mart (%d badges%s): %s" t.badges budget buys
