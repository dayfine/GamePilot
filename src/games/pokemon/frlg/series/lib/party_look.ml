open Json_field
module Menu_text = Frlg_readers.Party_menu_text

type t = { look : Menu_text.t; party : Party_cache.t }

let suffix = ".party_look.json"

let box_to_json (b : Menu_text.box) =
  `Assoc
    [
      ("width", `Int b.width);
      ("height", `Int b.height);
      ("pixels", `String (Wire.Base64.encode b.pixels));
    ]

let box_of_json ~where i json =
  let where = item_where where "boxes" i in
  let* o = as_object where json in
  let* width = int ~where "width" o in
  let* height = int ~where "height" o in
  let* text = string ~where "pixels" o in
  match Wire.Base64.decode text with
  | Some pixels
    when width >= 0 && height >= 0 && String.length pixels = width * height ->
      Ok { Menu_text.width; height; pixels }
  | _ -> Error (where ^ "pixels are not width * height base64 bytes.")

let look_to_json look = `List (List.map box_to_json (Menu_text.boxes look))

let look_of_json ~where = function
  | `List boxes ->
      let* parsed = mapi_list (box_of_json ~where) boxes in
      Result.map_error (fun e -> where ^ e) (Menu_text.of_boxes parsed)
  | _ -> Error (where ^ "expected a list of boxes.")

let to_json t =
  `Assoc
    [ ("look", look_to_json t.look); ("party", Party_cache.to_json t.party) ]

let of_json ~where json =
  let* o = as_object where json in
  let* look_json = field ~where "look" o in
  let* party_json = field ~where "party" o in
  let* look = look_of_json ~where:(where ^ "look.") look_json in
  let+ party = Party_cache.of_json ~where:(where ^ "party.") party_json in
  { look; party }

let path ?dir save = Census_cache.beside ?dir save suffix

let store ?dir save t =
  let* () = Census_cache.ensure_folder ?dir () in
  Repo_io.Json_file.write (path ?dir save) (to_json t)

let load ?dir save =
  let file = path ?dir save in
  let* exists = Repo_io.File_io.result (fun () -> Sys.file_exists file) in
  if not exists then Ok None
  else
    let* json = Repo_io.Json_file.read file in
    Result.map Option.some (of_json ~where:(file ^ ": ") json)

let drop ?dir save =
  let file = path ?dir save in
  Repo_io.File_io.result (fun () ->
      if Sys.file_exists file then Sys.remove file)
