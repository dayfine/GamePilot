module F = Json_field

let ( let* ) = Result.bind

type t = { checkpoint_id : string; title : string }

let format = "gamepilot-checkpoint/1"
let game = "octopath0"
let action = "farm_money"

let check_event ~where obj =
  let* id = F.string ~where "id" obj in
  let* kind = F.string ~where "kind" obj in
  let* act = F.string ~where "action" obj in
  let* args = F.object_opt ~where "args" obj in
  if kind <> "game_action" || act <> action then
    Error (id ^ ": the money farm's plans name only " ^ action)
  else if Option.value ~default:[] args <> [] then
    Error (id ^ ": " ^ action ^ " takes no args: its goal comes from --options")
  else Ok ()

let decode_checkpoint ~where cp =
  let* checkpoint_id = F.string ~where "id" cp in
  let* title = F.string ~where "title" cp in
  let* events = F.records ~where "events" cp check_event in
  match events with
  | [ () ] -> Ok { checkpoint_id; title }
  | _ -> Error (checkpoint_id ^ ": not one " ^ action ^ " event")

let decode json =
  let where = "money farm plan: " in
  let* top = F.as_object where json in
  let* given = F.string ~where "format" top in
  let* for_game = F.string ~where "game" top in
  if given <> format then F.error "%sformat is %S, not %S" where given format
  else if for_game <> game then
    F.error "%sgame is %S, not %S" where for_game game
  else
    let* cp_json = F.field ~where "checkpoint" top in
    let* cp = F.as_object (where ^ "checkpoint.") cp_json in
    decode_checkpoint ~where:(where ^ "checkpoint.") cp

let load path = Result.bind (Repo_io.Json_file.read path) decode
