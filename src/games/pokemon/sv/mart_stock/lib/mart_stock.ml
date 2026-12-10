module F = Json_field
module Order = Sv_rules.Mart_order

type stock_item = Shop_order.stock_item = { item : string; price : int }
type entry = { badges : int; stock : stock_item list }
type t = entry list

let format = "gamepilot-sv-mart-stock/1"
let asset = "src/games/pokemon/sv/mart_stock/pokecenter_stock.json"
let ( let* ) = F.( let* )
let known_fields = Engine_plan_format.Plan_fields.known_fields_only

let stock_item ~where obj =
  let* () = known_fields ~where [ "item"; "price" ] obj in
  let* item = F.string ~where "item" obj in
  let* price = F.int ~where "price" obj in
  if price < 1 then F.error "%sprice must be at least 1." where
  else Ok { item; price }

let entry ~where obj =
  let* () = known_fields ~where [ "badges"; "note"; "stock" ] obj in
  let* badges = F.int ~where "badges" obj in
  let* _note = F.string_opt ~where "note" obj in
  let* stock = F.records ~where "stock" obj stock_item in
  if badges < 0 then F.error "%sbadges must be at least 0." where
  else if stock = [] then F.error "%sstock is empty." where
  else Ok { badges; stock }

let parse ~source json =
  let where = source ^ ": " in
  let* top = F.as_object where json in
  let* () = known_fields ~where [ "format"; "game"; "note"; "stocks" ] top in
  let* written = F.string ~where "format" top in
  if written <> format then
    F.error "%sformat is %S, not %S." where written format
  else F.records ~where "stocks" top entry

let read () =
  Result.bind
    (Repo_io.Repo_files.read_json asset)
    (parse ~source:"pokecenter_stock.json")

let loaded = lazy (read ())
let load () = Lazy.force loaded

let latest ~badges t =
  List.fold_left
    (fun best e ->
      match best with
      | Some b when b.badges >= e.badges -> best
      | _ when e.badges <= badges -> Some e
      | _ -> best)
    None t

let stock t ~badges =
  match latest ~badges t with
  | None -> F.error "no Pokémon Center stock is known for %d badges." badges
  | Some e -> Ok e.stock

type line = Shop_order.line = { line_item : string; quantity : int }

let buy stock (l : line) =
  match Shop_order.buy stock l with
  | None ->
      Error
        (Name_suggestion.unknown ~what:"Pokémon Center item" l.line_item
           (List.map (fun (s : stock_item) -> s.item) stock))
  | Some _ when l.quantity < 1 || l.quantity > Order.max_quantity ->
      F.error "quantity of %s is %d, not 1-%d." l.line_item l.quantity
        Order.max_quantity
  | Some b -> Ok b

let order stock ~badges ~budget lines =
  match budget with
  | Some b when b < 0 -> F.error "budget must be at least 0."
  | _ when lines = [] -> F.error "items is empty."
  | _ ->
      let* buys = F.map_list (buy stock) lines in
      Ok { Order.badges; budget; buys = Shop_order.cut ~budget buys }
