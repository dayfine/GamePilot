module J = Json_field

type item = { slug : string; id : int; names : string list }
type t = { items : item list }

let asset = "src/games/pokemon/frlg/assets/ace_presets.json"
let source = "ace_presets.json: "
let boxes = 14
let ( let* ) = J.( let* )
let ( let+ ) = J.( let+ )

(* {"1": name, ...}: the box numbers and their names. *)
let box_names ~where obj =
  J.map_list
    (fun (key, v) ->
      match (int_of_string_opt key, v) with
      | Some b, `String name -> Ok (b, name)
      | _ -> J.error "%s%s is not a box number and a name." where key)
    obj

let check_name ~where (b, name) =
  match Frlg_text.Naming_keyboard.chars name with
  | Error e -> J.error "%sBox %d: %s" where b e
  | Ok cs when cs = [] || List.length cs > Naming_entry.box_name_chars ->
      J.error "%sBox %d: \"%s\" is not 1 to %d characters." where b name
        Naming_entry.box_name_chars
  | Ok cs when List.for_all (fun c -> c = " ") cs ->
      J.error "%sBox %d: \"%s\" is only spaces." where b name
  | Ok _ -> Ok ()

let all_boxes = List.init boxes (fun i -> i + 1)

(* Boxes 1 to 14 named once each, in box order. *)
let ordered ~where named =
  if List.sort compare (List.map fst named) <> all_boxes then
    J.error "%sthe code and the item do not name Boxes 1 to %d once each." where
      boxes
  else
    let+ () = J.iter_list (check_name ~where) named in
    List.map snd (List.sort compare named)

let box_number ~where = function
  | `Int b -> Ok b
  | _ -> J.error "%sitem_boxes holds a non-number." where

let boxes_field ~where obj =
  let* boxes = J.field ~where "boxes" obj in
  let* boxes = J.as_object where boxes in
  box_names ~where boxes

let code_of ~where name code =
  let where = where ^ "codes." ^ name ^ "." in
  let* obj = J.as_object where code in
  let* shared = boxes_field ~where obj in
  let* listed = J.list_opt ~where "item_boxes" obj in
  let+ item_boxes =
    J.map_list (box_number ~where) (Option.value listed ~default:[])
  in
  (shared, item_boxes)

let code_boxes ~where codes name =
  match J.find name codes with
  | None -> J.error "%scode %s is not in codes." where name
  | Some code -> code_of ~where:source name code

let item codes (slug, json) =
  let where = source ^ "items." ^ slug ^ "." in
  let* obj = J.as_object where json in
  let* code = J.string ~where "code" obj in
  let* shared, item_boxes = code_boxes ~where codes code in
  let* own = boxes_field ~where obj in
  if List.sort compare (List.map fst own) <> List.sort compare item_boxes then
    J.error "%sboxes are not its code's item_boxes." where
  else
    let* names = ordered ~where (shared @ own) in
    let+ id = J.int ~where "id" obj in
    { slug; id; names }

let object_field key obj =
  let* value = J.field ~where:source key obj in
  J.as_object source value

let parse json =
  let* obj = J.as_object source json in
  let* codes = object_field "codes" obj in
  let* items = object_field "items" obj in
  let+ items = J.map_list (item codes) items in
  { items }

let read () = Result.bind (Repo_io.Repo_files.read_json asset) parse
let table = lazy (read ())
let load () = Lazy.force table
let slugs t = List.map (fun i -> i.slug) t.items
let find t slug = List.find_opt (fun i -> i.slug = slug) t.items
let box_name item b = List.nth item.names (b - 1)

let known_names t b =
  List.sort_uniq compare
    (Printf.sprintf "BOX%d" b :: List.map (fun i -> box_name i b) t.items)

let item_of t slug =
  Option.to_result ~none:(slug ^ " is not in " ^ asset) (find t slug)
  |> Result.map (fun item -> (t, item))

let run_item options =
  let slug =
    Option.to_result
      ~none:"frlg.ace needs its item option (--options item=<slug>)"
      (Run_options.find options "item")
  in
  Result.bind (load ()) (fun t -> Result.bind slug (item_of t))
