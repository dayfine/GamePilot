module J = Json_field

type stock_item = { item : string; price : int }
type stocks = (string * stock_item list) list

let empty = []
let asset = "src/games/pokemon/frlg/assets/kanto_mart_stocks.json"
let source = "kanto_mart_stocks.json: "
let ( let* ) = J.( let* )
let ( let+ ) = J.( let+ )

(* Fields are read in the order the decoder that raised read them (a record's
   or a tuple's last first), so a file with two bad fields reports the same
   one. *)
let stock_item ~where obj =
  let* price = J.int ~where "price" obj in
  let+ item = J.string ~where "item" obj in
  { item; price }

let mart ~where obj =
  let* stock = J.records ~where "stock" obj stock_item in
  let+ map = J.string ~where "map" obj in
  (map, stock)

let parse json =
  let* obj = J.as_object source json in
  J.records ~where:source "marts" obj mart

let read () = Result.bind (Repo_io.Repo_files.read_json asset) parse
let loaded = lazy (read ())
let load () = Lazy.force loaded
let stock stocks map = List.assoc_opt map stocks

type line = { line_item : string; quantity : int }
type t = { map : string; lines : line list; budget : int option }

let max_quantity = 99
let split_chunk = 50

let rec split_quantity n =
  if n <= 0 then []
  else if n <= max_quantity then [ n ]
  else split_chunk :: split_quantity (n - split_chunk)

let apply_option_line options (seen, acc) (l : line) =
  match Run_options.int options l.line_item with
  | None -> (seen, l :: acc)
  | Some _ when List.mem l.line_item seen -> (seen, acc)
  | Some n ->
      let expanded =
        List.rev_map
          (fun quantity -> { line_item = l.line_item; quantity })
          (split_quantity n)
      in
      (l.line_item :: seen, expanded @ acc)

let apply_options options plan =
  let _, rev_lines =
    List.fold_left (apply_option_line options) ([], []) plan.lines
  in
  { plan with lines = List.rev rev_lines }

let line stock ~where obj =
  let* line_item = J.string ~where "item" obj in
  let* quantity = J.int ~where "quantity" obj in
  if not (List.exists (fun s -> s.item = line_item) stock) then
    J.error "%sitem %s is not sold here." where line_item
  else if quantity < 1 || quantity > max_quantity then
    J.error "%squantity is %d, not 1-%d." where quantity max_quantity
  else Ok { line_item; quantity }

let budget ~where args =
  match J.find "budget" args with
  | Some (`Int b) -> Ok (Some b)
  | None -> Ok None
  | Some _ -> J.error "%sbudget is not an int." where

let of_args stocks ~where args =
  let* map = J.string ~where "map" args in
  let* stock =
    match stock stocks map with
    | Some s -> Ok s
    | None -> J.error "%smap %s is no Mart we know the stock of." where map
  in
  let* lines = J.records ~where "items" args (line stock) in
  if lines = [] then J.error "%sitems is empty." where
  else
    let+ budget = budget ~where args in
    { map; lines; budget }

type buy = { row : int; buy_item : string; buy_quantity : int; cost : int }

let row_of stock item =
  Option.get (List.find_index (fun s -> s.item = item) stock)

let cut_to left (b : buy) =
  match left with
  | None -> (b, None)
  | Some money ->
      let price = b.cost / b.buy_quantity in
      let n = min b.buy_quantity (money / price) in
      ({ b with buy_quantity = n; cost = n * price }, Some (money - (n * price)))

let buys stock plan =
  let full (l : line) =
    let row = row_of stock l.line_item in
    let price = (List.nth stock row).price in
    {
      row;
      buy_item = l.line_item;
      buy_quantity = l.quantity;
      cost = l.quantity * price;
    }
  in
  let _, cut =
    List.fold_left
      (fun (left, acc) l ->
        let b, left = cut_to left (full l) in
        (left, if b.buy_quantity > 0 then b :: acc else acc))
      (plan.budget, []) plan.lines
  in
  List.rev cut

let quantity_presses = Quantity_box.presses_from_one

let buy_to_string b =
  Printf.sprintf "%d %s (row %d, $%d)" b.buy_quantity b.buy_item b.row b.cost

let buys_to_string = function
  | [] -> "nothing"
  | bs -> String.concat "; " (List.map buy_to_string bs)
