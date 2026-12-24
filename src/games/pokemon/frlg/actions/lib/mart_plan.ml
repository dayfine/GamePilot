module J = Json_field

type stock_item = Shop_order.stock_item = { item : string; price : int }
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

(* A Mart's name in the table: its map, and the clerk where a map has two. *)
let mart_name ~where obj =
  let* clerk = J.string_opt ~where "clerk" obj in
  let+ map = J.string ~where "map" obj in
  Option.fold ~none:map ~some:(fun c -> map ^ " " ^ c) clerk

let mart ~where obj =
  let* stock = J.records ~where "stock" obj stock_item in
  let+ map = mart_name ~where obj in
  (map, stock)

let parse json =
  let* obj = J.as_object source json in
  J.records ~where:source "marts" obj mart

let read () = Result.bind (Repo_io.Repo_files.read_json asset) parse
let loaded = lazy (read ())
let load () = Lazy.force loaded
let stock stocks map = List.assoc_opt map stocks

type line = Shop_order.line = { line_item : string; quantity : int }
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
  let* map = mart_name ~where args in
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

type buy = Shop_order.buy = {
  row : int;
  item : string;
  quantity : int;
  price : int;
}

let buys stock plan =
  Shop_order.cut ~budget:plan.budget
    (List.filter_map (Shop_order.buy stock) plan.lines)

let quantity_presses = Quantity_box.presses_from_one
let buys_to_string = Shop_order.buys_to_string
