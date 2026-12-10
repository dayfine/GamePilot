type buy = Shop_order.buy = {
  row : int;
  item : string;
  quantity : int;
  price : int;
}

type t = { badges : int; budget : int option; buys : buy list }

let max_quantity = 999
let cost = Shop_order.cost

let to_string t =
  let budget =
    Option.fold ~none:"" ~some:(Printf.sprintf ", budget $%d") t.budget
  in
  Printf.sprintf "mart (%d badges%s): %s" t.badges budget
    (Shop_order.buys_to_string t.buys)
