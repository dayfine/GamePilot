type stock_item = { item : string; price : int }
type line = { line_item : string; quantity : int }
type buy = { row : int; item : string; quantity : int; price : int }

let cost b = b.quantity * b.price

let buy (stock : stock_item list) (l : line) =
  Option.map
    (fun row ->
      let price = (List.nth stock row).price in
      { row; item = l.line_item; quantity = l.quantity; price })
    (List.find_index (fun (s : stock_item) -> s.item = l.line_item) stock)

let cut_to left (b : buy) =
  match left with
  | None -> (b, None)
  | Some money ->
      let b = { b with quantity = min b.quantity (money / b.price) } in
      (b, Some (money - cost b))

let cut ~budget buys =
  let _, kept =
    List.fold_left
      (fun (left, acc) b ->
        let b, left = cut_to left b in
        (left, if b.quantity > 0 then b :: acc else acc))
      (budget, []) buys
  in
  List.rev kept

let buy_to_string (b : buy) =
  Printf.sprintf "%d %s (row %d, $%d)" b.quantity b.item b.row (cost b)

let buys_to_string = function
  | [] -> "nothing"
  | bs -> String.concat "; " (List.map buy_to_string bs)
