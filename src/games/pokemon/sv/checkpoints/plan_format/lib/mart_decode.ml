open Engine_plan_format.Plan_fields
module F = Json_field

let ( let* ) = F.( let* )

module Stock = Sv_mart_stock.Mart_stock

let mart_line ~where obj =
  let* () = known_fields_only ~where [ "item"; "quantity" ] obj in
  let* line_item = F.string ~where "item" obj in
  let* quantity = F.int ~where "quantity" obj in
  Ok { Stock.line_item; quantity }

let budget ~where args =
  match List.assoc_opt "budget" args with
  | None -> Ok None
  | Some (`Int b) -> Ok (Some b)
  | Some _ -> F.error "%sbudget must be an integer." where

let mart ~where args =
  let* () = known_fields_only ~where [ "badges"; "items"; "budget" ] args in
  let* badges = F.int ~where "badges" args in
  let* lines = F.records ~where "items" args mart_line in
  let* budget = budget ~where args in
  let* table = Stock.load () in
  let order =
    let* stock = Stock.stock table ~badges in
    Stock.order stock ~badges ~budget lines
  in
  match order with
  | Ok order -> Ok (Sv_rules.Action.Mart order)
  | Error e -> F.error "%s%s" where e
