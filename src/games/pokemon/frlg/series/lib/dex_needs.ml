module J = Json_field

let ( let* ) = Result.bind
let file_name = "needs.json"
let format = "gamepilot-dex-needs/1"
let path ~plan_dir = Filename.concat (Filename.dirname plan_dir) file_name

let entry ~where acc (i, json) =
  let* wanted = acc in
  let where = J.item_where where "needs" i in
  let* fields = J.as_object where json in
  let* species = J.string ~where "species" fields in
  let* count = J.int ~where "wanted" fields in
  let species = String.lowercase_ascii (String.trim species) in
  if count < 1 then J.error "%swanted is %d, not at least 1" where count
  else if List.mem_assoc species wanted then
    J.error "%s%s is listed twice" where species
  else Ok ((species, count) :: wanted)

let decode ~where json =
  let* fields = J.as_object where json in
  let* f = J.string ~where "format" fields in
  if f <> format then J.error "%sformat is %S, not %S" where f format
  else
    let* needs = J.list_opt ~where "needs" fields in
    let needs =
      List.mapi (fun i j -> (i, j)) (Option.value needs ~default:[])
    in
    Result.map List.rev (List.fold_left (entry ~where) (Ok []) needs)

let load ~plan_dir =
  let file = path ~plan_dir in
  if not (Sys.file_exists file) then Ok []
  else
    let* json = Repo_io.Json_file.read file in
    decode ~where:(file ^ ": ") json
