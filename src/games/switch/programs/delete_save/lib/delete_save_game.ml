module F = Json_field

let ( let* ) = Result.bind

type plan = { checkpoint_id : string; title : string }

type game_steps = {
  delete : unit -> (Switch.Delete_save.outcome, string) result;
  log : string -> unit;
}

let format = "gamepilot-checkpoint/1"
let action = "delete_save"

let live_game_steps ~log ~picture ~tile game : game_steps =
  {
    delete = (fun () -> Switch.Delete_save.delete ~log ~picture tile game);
    log;
  }

let check_event ~where obj =
  let* id = F.string ~where "id" obj in
  let* kind = F.string ~where "kind" obj in
  let* act = F.string ~where "action" obj in
  let* args = F.object_opt ~where "args" obj in
  if kind <> "game_action" || act <> action then
    Error (id ^ ": delete-save's plans name only " ^ action)
  else if Option.value ~default:[] args <> [] then
    Error
      (id ^ ": " ^ action
     ^ " takes no args: the target game comes from --options game=GAME")
  else Ok ()

let decode_checkpoint ~where cp =
  let* checkpoint_id = F.string ~where "id" cp in
  let* title = F.string ~where "title" cp in
  let* events = F.records ~where "events" cp check_event in
  if events = [] then Error (checkpoint_id ^ ": no " ^ action ^ " event")
  else Ok { checkpoint_id; title }

let decode_plan json =
  let where = "delete-save plan: " in
  let* top = F.as_object where json in
  let* given = F.string ~where "format" top in
  let* game = F.string ~where "game" top in
  if given <> format then F.error "%sformat is %S, not %S" where given format
  else if game <> "switch" then
    F.error "%sgame is %S, not \"switch\"" where game
  else
    let* cp_json = F.field ~where "checkpoint" top in
    let* cp = F.as_object (where ^ "checkpoint.") cp_json in
    decode_checkpoint ~where:(where ^ "checkpoint.") cp

let load_plan path = Result.bind (Repo_io.Json_file.read path) decode_plan

let run steps =
  match steps.delete () with
  | Ok Switch.Delete_save.Deleted ->
      steps.log "Save data deleted; on Switch HOME.";
      Ok ()
  | Ok Not_in_list ->
      steps.log "No save data listed for this game; on Switch HOME.";
      Ok ()
  | Error e -> Error ("delete_save_failed", e)
