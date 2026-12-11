module C = Gift_catalog
module F = Json_field

let ( let* ) = Result.bind
let path = "src/games/pokemon/plza/gift_catalog/gifts.json"
let format = "gamepilot-gifts/1"
let where = "gifts.json: "

(* A gift:
   { "id": "xerneas-30th", "name": "Shiny Xerneas", "how": "code",
     "code": "CELEBRATE30TH", "expires": "2026-12-31",
     "home_boxes": [165, 164], "home_order": "left_to_right",
     "source": "https://www.nintendolife.com/..." } *)
let fields =
  [
    "id";
    "name";
    "how";
    "code";
    "expires";
    "home_boxes";
    "home_scan_from";
    "home_order";
    "source";
  ]

let ( let+ ) = F.( let+ )

(* Each record's fields are read last field first, the order in which the
   decoder that raised read them, so a gift with two bad fields reports the
   same one. *)

let known_fields ~where obj =
  F.iter_list
    (fun (k, _) ->
      if not (List.mem k fields) then F.error "%s%s is not a field" where k
      else Ok ())
    obj

let how ~where = function
  | "code" -> Ok C.Code
  | "internet" -> Ok C.Internet
  | "home" -> Ok C.Home
  | s -> F.error "%show is %S, not code, internet or home" where s

let date ~where obj =
  let* expires = F.string ~where "expires" obj in
  match C.date_of_string expires with
  | Ok d -> Ok d
  | Error e -> F.error "%sexpires: %s" where e

let home_order ~where = function
  | "left_to_right" -> Ok Pokemon_home.Box_view.Left_to_right
  | "right_to_left" -> Ok Pokemon_home.Box_view.Right_to_left
  | s ->
      F.error "%shome_order is %S, not left_to_right or right_to_left" where s

let home_boxes ~where obj =
  let* boxes = F.list_opt ~where "home_boxes" obj in
  F.map_list
    (function
      | `Int b -> Ok b | _ -> F.error "%shome_boxes holds box numbers" where)
    (Option.value ~default:[] boxes)

let home_scan_from ~where obj =
  match F.find "home_scan_from" obj with
  | None | Some `Null -> Ok None
  | Some (`Int b) -> Ok (Some b)
  | Some _ -> F.error "%shome_scan_from must be a box number" where

let pokemon_of ~where obj =
  let* order = F.string ~where "home_order" obj in
  let* home_order = home_order ~where order in
  let* home_scan_from = home_scan_from ~where obj in
  let+ home_boxes = home_boxes ~where obj in
  Some { C.home_boxes; home_scan_from; home_order }

let pokemon ~where obj =
  let has_boxes = F.has "home_boxes" obj in
  let has_scan = F.has "home_scan_from" obj in
  let has_order = F.has "home_order" obj in
  match (has_boxes || has_scan, has_order) with
  | false, false -> Ok None
  | true, true -> pokemon_of ~where obj
  | _ -> F.error "%shome_boxes and home_order go together" where

let gift ~where obj : (C.gift, string) result =
  let* () = known_fields ~where obj in
  let* source = F.string ~where "source" obj in
  let* pokemon = pokemon ~where obj in
  let* expires = date ~where obj in
  let* code = F.string_opt ~where "code" obj in
  let* how_name = F.string ~where "how" obj in
  let* how = how ~where how_name in
  let* name = F.string ~where "name" obj in
  let+ id = F.string ~where "id" obj in
  { C.id; name; how; code; expires; pokemon; source }

let decode json =
  let* top = F.as_object where json in
  let* given = F.string ~where "format" top in
  if given <> format then F.error "%sformat is %S, not %S" where given format
  else F.records ~where "gifts" top gift

(* The checks no one field shows: each id once, short and lower case; a code
   of letters and digits; slots 1 to 30 of a box from 1, each slot once; HOME
   boxes 1 to 300; a source on one of [sources]. *)
let max_slot = 30
let home_box_most = 300
let max_id = 40
let id_char c = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c = '-'
let code_char c = (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')

let sources =
  [ "dittobase.com/"; "nintendolife.com/"; "videogameschronicle.com/" ]

let on_source url =
  List.exists
    (fun host ->
      String.starts_with ~prefix:("https://" ^ host) url
      || String.starts_with ~prefix:("https://www." ^ host) url)
    sources

let check_id (g : C.gift) =
  if g.id <> "" && String.length g.id <= max_id && String.for_all id_char g.id
  then Ok ()
  else Error "the id is 1 to 40 of a-z, 0-9 and -"

let check_code (g : C.gift) =
  match (g.how, g.code) with
  | Code, Some c when c <> "" && String.for_all code_char c -> Ok ()
  | Code, Some _ -> Error "the code is upper-case letters and digits"
  | Code, None -> Error "a code gift needs its code"
  | (Internet | Home), Some _ -> Error "only a code gift has a code"
  | (Internet | Home), None -> Ok ()

let valid_box b = b >= 1 && b <= home_box_most

let check_home (g : C.gift) =
  match g.pokemon with
  | Some { home_boxes; home_scan_from; _ } ->
      let scan_ok = Option.fold ~none:true ~some:valid_box home_scan_from in
      let has_dest = home_boxes <> [] || Option.is_some home_scan_from in
      if has_dest && List.for_all valid_box home_boxes && scan_ok then Ok ()
      else Error "home_boxes is some of 1 to 300"
  | None -> Ok ()

let check_source (g : C.gift) =
  if on_source g.source then Ok ()
  else Error "the source is a Dittobase, Nintendo Life or VGC page"

let check_gift (g : C.gift) =
  Result.map_error
    (fun e -> Printf.sprintf "%sgift %s: %s" where g.id e)
    (List.fold_left
       (fun acc check -> Result.bind acc (fun () -> check g))
       (Ok ())
       [ check_id; check_code; check_home; check_source ])

let twice what keys =
  let sorted = List.sort compare keys in
  let rec first = function
    | a :: (b :: _ as rest) -> if a = b then Some a else first rest
    | [] | [ _ ] -> None
  in
  match first sorted with
  | Some k -> Error (Printf.sprintf "%s%s %s is given twice" where what k)
  | None -> Ok ()

let check (catalog : C.t) =
  let* () =
    List.fold_left
      (fun acc g -> Result.bind acc (fun () -> check_gift g))
      (Ok ()) catalog
  in
  let* () = twice "id" (List.map (fun (g : C.gift) -> g.id) catalog) in
  let pokemon_count =
    List.length (List.filter (fun (g : C.gift) -> g.pokemon <> None) catalog)
  in
  if pokemon_count > max_slot then
    Error
      (Printf.sprintf "%sat most %d Pokémon gifts fit in Box 1 (got %d)" where
         max_slot pokemon_count)
  else Ok ()

let of_json json =
  let* catalog = decode json in
  let* () = check catalog in
  Ok catalog
