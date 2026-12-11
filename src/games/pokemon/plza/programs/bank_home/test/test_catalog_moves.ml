(* Catalog_moves: the gift catalog's Pokémon read into bank-home's moves (the
   shipped gifts.json, and catalogs edited from it) on a fixed day (no clock
   is read): an expired gift skipped as claim-gifts skips it, any other
   moved; and the program's own plan checked (Bank_home_game.check_plan). No
   fakes: pure conversion, the files read from the repo. *)

module C = Plza_gift_catalog.Gift_catalog
module Moves = Plza_bank_home.Catalog_moves
module G = Plza_bank_home.Bank_home_game
module M = Pokemon_home.Box_moves

let case name input expectation = { Table_test.name; input; expectation }

let catalog =
  Result.get_ok
    (Plza_gift_catalog.Gift_catalog_decode.of_json
       (Yojson.Safe.from_file "../../../gift_catalog/gifts.json"))

let order_text = function
  | Pokemon_home.Box_view.Left_to_right -> "left_to_right"
  | Right_to_left -> "right_to_left"

let dest_text (d : M.destination) =
  let boxes = String.concat "," (List.map string_of_int d.boxes) in
  match (boxes, d.scan) with
  | "", Some s -> Printf.sprintf "scan:%d..%d" s.start_box s.max_box
  | b, None -> b
  | b, Some s -> Printf.sprintf "%s+scan:%d..%d" b s.start_box s.max_box

let move_text (m : M.t) =
  Printf.sprintf "%s box %d row %d col %d boxes %s %s" m.name m.source.box
    m.source.row m.source.col (dest_text m.destination)
    (order_text m.destination.order)

let day s = Result.get_ok (C.date_of_string s)

(* A day before every gift's last. *)
let today = day "2026-11-25"

let text = function
  | Ok (t : Moves.t) -> String.concat "; " (List.map move_text t.moves)
  | Error e -> "error: " ^ e

let moves_on d = Moves.of_catalog ~today:(day d) catalog

let skipped_on d =
  match moves_on d with
  | Ok t -> String.concat " " t.skipped
  | Error e -> "error: " ^ e

let nth n =
  text
    (Result.map
       (fun (t : Moves.t) -> { t with moves = [ List.nth t.moves n ] })
       (Moves.of_catalog ~today catalog))

(* Seven live Pokémon gifts: slot 7 lands in row 1 col 0. *)
let seven_pokemon =
  let base = List.hd catalog in
  List.init 7 (fun i -> { base with id = Printf.sprintf "gift-%d" (i + 1) })

(* More than 30 live Pokémon gifts: rejected because Box 1 holds 30. *)
let thirty_one_pokemon =
  let base = List.hd catalog in
  List.init 31 (fun i -> { base with id = Printf.sprintf "gift-%d" (i + 1) })

(* The catalog with the Xerneas a HOME gift, which claim-gifts reports "not
   supported" and never claims. *)
let xerneas_by_home =
  List.map
    (fun (g : C.gift) ->
      if g.id = "xerneas-30th" then { g with how = C.Home; code = None } else g)
    catalog

let items_only = List.filter (fun (g : C.gift) -> g.pokemon = None) catalog

let plan_check () =
  match Plza_engine.Plan_decode.load "../plans/01-bank-gifts.plan.json" with
  | Error e -> "error: " ^ e
  | Ok plan -> (
      match G.check_plan plan with Ok () -> "ok" | Error e -> "error: " ^ e)

let () =
  Table_test.run "catalog_moves"
    [
      case "the catalog's first Pokémon: Vivillon from slot 3"
        (fun () -> nth 0)
        "Vivillon (Poké Ball Pattern) box 1 row 0 col 2 boxes \
         166,167+scan:168..300 right_to_left";
      case "the catalog's second Pokémon: Xerneas from slot 1"
        (fun () -> nth 1)
        "Shiny Xerneas (30th anniversary) box 1 row 0 col 0 boxes \
         165,164+scan:168..300 left_to_right";
      case "the catalog's third Pokémon: Yveltal from slot 2"
        (fun () -> nth 2)
        "Shiny Yveltal (holiday) box 1 row 0 col 1 boxes scan:170..300 \
         left_to_right";
      case "items are not moved"
        (fun () ->
          string_of_int
            (List.length (Result.get_ok (Moves.of_catalog ~today catalog)).moves))
        "3";
      case "a slot in row 2 (7th Pokémon in slot 7) is supported"
        (fun () ->
          let first =
            List.hd
              (Result.get_ok (Moves.of_catalog ~today seven_pokemon)).moves
          in
          move_text first)
        "Vivillon (Poké Ball Pattern) box 1 row 1 col 0 boxes \
         166,167+scan:168..300 right_to_left";
      case "more than 30 Pokémon in Box 1 is rejected"
        (fun () -> text (Moves.of_catalog ~today thirty_one_pokemon))
        "error: gift-1: Box 1 slot 31 is not in Box 1 (slots 1 to 30)";
      case "no Pokémon at all"
        (fun () -> text (Moves.of_catalog ~today items_only))
        "error: the gift catalog has no Pokémon to move";
      case "on the Xerneas' last day: all three moved"
        (fun () -> text (moves_on "2027-01-07"))
        "Vivillon (Poké Ball Pattern) box 1 row 0 col 2 boxes \
         166,167+scan:168..300 right_to_left; Shiny Xerneas (30th anniversary) \
         box 1 row 0 col 0 boxes 165,164+scan:168..300 left_to_right; Shiny \
         Yveltal (holiday) box 1 row 0 col 1 boxes scan:170..300 left_to_right";
      case "the day after: Xerneas skipped, Vivillon and Yveltal shift to 2,1"
        (fun () -> text (moves_on "2027-01-08"))
        "Vivillon (Poké Ball Pattern) box 1 row 0 col 1 boxes \
         166,167+scan:168..300 right_to_left; Shiny Yveltal (holiday) box 1 \
         row 0 col 0 boxes scan:170..300 left_to_right";
      case "past Yveltal's last day too: Vivillon alone shifts to slot 1"
        (fun () -> text (moves_on "2027-02-05"))
        "Vivillon (Poké Ball Pattern) box 1 row 0 col 0 boxes \
         166,167+scan:168..300 right_to_left";
      case "the day after: the skip's log line"
        (fun () -> skipped_on "2027-01-08")
        "Skipping xerneas-30th: its last day was 2027-01-07.";
      case "nothing expired: nothing skipped"
        (fun () -> skipped_on "2026-11-25")
        "";
      case
        "a gift claim-gifts cannot claim, not expired: still moved, so its \
         empty slot fails the bank"
        (fun () -> text (Moves.of_catalog ~today xerneas_by_home))
        "Vivillon (Poké Ball Pattern) box 1 row 0 col 2 boxes \
         166,167+scan:168..300 right_to_left; Shiny Xerneas (30th anniversary) \
         box 1 row 0 col 0 boxes 165,164+scan:168..300 left_to_right; Shiny \
         Yveltal (holiday) box 1 row 0 col 1 boxes scan:170..300 left_to_right";
      case "every Pokémon expired: nothing to move"
        (fun () -> text (moves_on "2027-02-26"))
        "error: every Pokémon gift of the catalog has expired, nothing to \
         move: Skipping vivillon-poke-ball: its last day was 2027-02-25. \
         Skipping xerneas-30th: its last day was 2027-01-07. Skipping \
         yveltal-holiday: its last day was 2027-02-04.";
      case "the program's plan checks" plan_check "ok";
    ]
