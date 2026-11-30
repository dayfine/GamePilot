module J = Json_field
module L = Frlg_actions.Census_ledger

let ( let* ) = Result.bind
let file_name = "needs.json"
let format = "gamepilot-dex-needs/1"
let path ~plan_dir = Filename.concat (Filename.dirname plan_dir) file_name
let slug s = String.lowercase_ascii (String.trim s)

let entry ~where acc (i, json) =
  let* lines = acc in
  let where = J.item_where where "needs" i in
  let* fields = J.as_object where json in
  let* species = J.string ~where "species" fields in
  let* wanted = J.int ~where "wanted" fields in
  let* also = J.list_opt ~where "also" fields in
  let* also =
    J.strings (where ^ "also") (`List (Option.value also ~default:[]))
  in
  let species = slug species in
  if wanted < 1 then J.error "%swanted is %d, not at least 1" where wanted
  else if List.exists (fun (l : L.line) -> l.species = species) lines then
    J.error "%s%s is listed twice" where species
  else Ok ({ L.species; wanted; also = List.map slug also } :: lines)

let decode_lines ~where json =
  let* fields = J.as_object where json in
  let* f = J.string ~where "format" fields in
  if f <> format then J.error "%sformat is %S, not %S" where f format
  else
    let* needs = J.list_opt ~where "needs" fields in
    let needs =
      List.mapi (fun i j -> (i, j)) (Option.value needs ~default:[])
    in
    Result.map List.rev (List.fold_left (entry ~where) (Ok []) needs)

let wanted_of lines = List.map (fun (l : L.line) -> (l.species, l.wanted)) lines
let decode ~where json = Result.map wanted_of (decode_lines ~where json)

let load_lines ~plan_dir =
  let file = path ~plan_dir in
  if not (Sys.file_exists file) then Ok []
  else
    let* json = Repo_io.Json_file.read file in
    decode_lines ~where:(file ^ ": ") json

let load ~plan_dir = Result.map wanted_of (load_lines ~plan_dir)
