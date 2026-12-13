module E = Frlg_actions.Box_census_steps
module J = Json_field

let ( let* ) = Result.bind
let format = "gamepilot-living-dex-borrowed/1"

type where = Daycare | Party
type t = (string * where) list

let where_to_string = function Daycare -> "daycare" | Party -> "party"

let where_of_string = function
  | "daycare" -> Ok Daycare
  | "party" -> Ok Party
  | s -> Error (Printf.sprintf "%S is not daycare or party" s)

let sorted t = List.sort (fun (a, _) (b, _) -> String.compare a b) t
let give_back species t = List.remove_assoc species t
let borrow species where t = sorted ((species, where) :: give_back species t)

let in_party entries species =
  List.exists
    (fun (e : E.entry) ->
      e.box < 0 && e.species = Some species && e.shiny = Some true)
    entries

let settle ~filled entries t =
  List.filter_map
    (fun (species, where) ->
      if filled species then None
      else if in_party entries species then Some (species, Party)
      else Some (species, where))
    t

let to_json t =
  `Assoc
    [
      ("format", `String format);
      ( "borrowed",
        `Assoc (List.map (fun (s, w) -> (s, `String (where_to_string w))) t) );
    ]

let entry ~where acc (species, json) =
  let* acc = acc in
  match json with
  | `String w ->
      let* w =
        Result.map_error
          (fun e -> where ^ species ^ ": " ^ e)
          (where_of_string w)
      in
      Ok ((species, w) :: acc)
  | _ -> J.error "%sborrowed.%s is not a string" where species

let of_json ~where json =
  let* fields = J.as_object where json in
  let* f = J.string ~where "format" fields in
  if f <> format then J.error "%sformat is %S, not %S" where f format
  else
    let* borrowed = J.field ~where "borrowed" fields in
    let* borrowed = J.as_object (where ^ "borrowed: ") borrowed in
    let* t = List.fold_left (entry ~where) (Ok []) borrowed in
    Ok (sorted t)

let default_dir () =
  Filename.concat
    (Repo_io.Repo_files.data_dir Census_cache.config_env "frlg")
    "dex"

let path ?dir save =
  let dir = Option.value dir ~default:(default_dir ()) in
  Filename.concat dir (Census_cache.key save ^ ".borrowed.json")

let load ?dir save =
  let file = path ?dir save in
  if not (Sys.file_exists file) then Ok []
  else
    let* json = Repo_io.Json_file.read file in
    of_json ~where:(file ^ ": ") json

let store ?dir save t =
  let file = path ?dir save in
  let* () = Census_cache.ensure_dir (Filename.dirname file) in
  Repo_io.Json_file.write file (to_json t)
