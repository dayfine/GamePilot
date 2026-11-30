let ( let* ) = Result.bind
let http_ok = 200
let http_created = 201
let http_bad_request = 400
let http_not_found = 404
let http_server_error = 500

let json_resp code json =
  (code, "application/json; charset=utf-8", Yojson.Safe.to_string json)

let err_resp code msg = json_resp code (`Assoc [ ("error", `String msg) ])
let map_err code = Result.map_error (fun e -> (code, e))

let upsert_console st body =
  let path = Run_manager.config_path st in
  let* json = map_err http_bad_request (Repo_io.Json_file.of_string body) in
  let* c = map_err http_bad_request (Ui_api.decode_console_upsert json) in
  let* existing = map_err http_server_error (Console_config.load ~path ()) in
  let updated = Console_config.upsert existing c in
  map_err http_server_error (Console_config.save ~path updated)

let handle_post_console st body =
  match upsert_console st body with
  | Ok () -> json_resp http_ok (`Assoc [ ("ok", `Bool true) ])
  | Error (code, msg) -> err_resp code msg

let handle_post_run st body =
  let run =
    let* json = map_err http_bad_request (Repo_io.Json_file.of_string body) in
    let* req = map_err http_bad_request (Ui_api.decode_launch json) in
    Run_manager.spawn st req
  in
  match run with
  | Ok j -> json_resp http_created j
  | Error (code, msg) -> err_resp code msg

let handle_get_consoles st =
  let ext = Run_manager.detect_external () in
  let path = Run_manager.config_path st in
  match
    Ui_api.consoles_json ~path
      ~active_run:(Run_manager.active_for_console st ext)
      ~claim:(Run_manager.claim st) ()
  with
  | Ok j -> json_resp http_ok j
  | Error e -> err_resp http_server_error e

let of_result = function
  | Ok j -> json_resp http_ok j
  | Error (code, msg) -> err_resp code msg

(* POST /api/runs/<id>/stop, or /api/consoles/<id>/stop[?force=1]. *)
let handle_stop st path =
  match
    (Ui_api.stop_id_of_path path, Console_stop_path.console_of_path path)
  with
  | Some id, _ -> of_result (Run_manager.stop st id)
  | None, Some (console, force) ->
      of_result (Run_manager.stop_console st console ~force)
  | None, None -> err_resp http_not_found ("not found: POST " ^ path)

let handle_get_history st =
  let runs_dir = Run_manager.runs_dir st in
  let entries = Run_history.load ~runs_dir () in
  json_resp http_ok (Run_history.to_json ~runs_dir entries)

let serve_asset ctype load =
  match load () with
  | Ok body -> (http_ok, ctype, body)
  | Error e -> err_resp http_server_error e

(* POST /api/consoles/<id>/manual/<action>, when the caller may. *)
let handle_manual manual caller console action body =
  let access = Option.map Manual_control.access manual in
  let result =
    let* () = Manual_access.check access caller in
    match manual with
    | Some m -> Manual_control.handle m console action ~body
    | None -> Error (http_not_found, "manual control is off")
  in
  of_result result

let handle_post st ?manual caller path body =
  match Manual_control.action_of_path path with
  | Some (console, action) -> handle_manual manual caller console action body
  | None -> handle_stop st path

let route ?manual ?(caller = Manual_access.nobody) st meth path body =
  Run_manager.reap_all st;
  Option.iter Manual_control.sweep manual;
  match (meth, path) with
  | "GET", ("/" | "/index.html") ->
      serve_asset "text/html; charset=utf-8" Ui_page.index_html
  | "GET", "/style.css" ->
      serve_asset "text/css; charset=utf-8" Ui_page.style_css
  | "GET", "/app.js" ->
      serve_asset "application/javascript; charset=utf-8" Ui_page.app_js
  | "GET", "/manual.js" ->
      serve_asset "application/javascript; charset=utf-8" Ui_page.manual_js
  | "GET", "/api/programs" -> json_resp http_ok (Ui_api.programs_json ())
  | "GET", "/api/devices" -> json_resp http_ok (Ui_api.devices_json ())
  | "GET", "/api/consoles" -> handle_get_consoles st
  | "POST", "/api/consoles" -> handle_post_console st body
  | "GET", "/api/runs" -> json_resp http_ok (Run_manager.all_runs_json st)
  | "GET", "/api/history" -> handle_get_history st
  | "POST", "/api/runs" -> handle_post_run st body
  | "GET", "/api/manual" ->
      json_resp http_ok (Manual_control.status_json manual caller)
  | "POST", p -> handle_post st ?manual caller p body
  | _ -> err_resp http_not_found ("not found: " ^ meth ^ " " ^ path)
