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

let release_view views console =
  Option.iter (fun v -> Console_view.release v console) views

(* Each route that starts or resumes a run asks [admit] (Run_gate.admit for
   the request's starter) before it spawns it. *)
let handle_post_run ?views st ~admit body =
  let run =
    let* json = map_err http_bad_request (Repo_io.Json_file.of_string body) in
    let* req = map_err http_bad_request (Ui_api.decode_launch json) in
    if not req.preflight then release_view views req.console_id;
    Run_manager.spawn st ~admit req
  in
  match run with
  | Ok j -> json_resp http_created j
  | Error (code, msg) -> err_resp code msg

let handle_post_sequence ?views st ~admit body =
  let run =
    let* json = map_err http_bad_request (Repo_io.Json_file.of_string body) in
    let* req = map_err http_bad_request (Sequence_api.decode_launch json) in
    release_view views req.console_id;
    Run_manager.spawn_argv st ~console_id:req.console_id
      ~build:(fun ~gamepilot ~console ->
        Sequence_api.build_launch_argv ~gamepilot
          ?listen:(Run_manager.listen st) ~runs_dir:(Run_manager.runs_dir st)
          ~console req)
      ~admit
  in
  match run with
  | Ok j -> json_resp http_created j
  | Error (code, msg) -> err_resp code msg

let resume_builder st seq_id req ~gamepilot ~console =
  let listen = Run_manager.listen st and runs_dir = Run_manager.runs_dir st in
  let argv =
    Sequence_api.build_resume_argv ~gamepilot ?listen ~runs_dir ~console ~seq_id
      req
  in
  Result.map (fun args -> ("sequence:" ^ seq_id, args)) argv

let handle_resume_sequence ?views st ~admit seq_id body =
  let run =
    let* json = map_err http_bad_request (Repo_io.Json_file.of_string body) in
    let* req = map_err http_bad_request (Sequence_api.decode_resume json) in
    release_view views req.console_id;
    Run_manager.spawn_argv st ~console_id:req.console_id
      ~build:(resume_builder st seq_id req)
      ~admit
  in
  match run with
  | Ok j -> json_resp http_created j
  | Error (code, msg) -> err_resp code msg

let with_disk_floor st = function
  | `Assoc fields ->
      let disk =
        Console_status.disk_floor_for_runs_dir (Run_manager.runs_dir st)
      in
      `Assoc (fields @ [ ("disk_floor", disk) ])
  | other -> other

let handle_get_consoles st =
  let ext = Run_manager.detect_external () in
  let path = Run_manager.config_path st in
  let root = Run_manager.claims_root st in
  match
    Ui_api.consoles_json ~path ~occupants:Console_occupant.probe
      ~slot:(Console_status.slot_of_console ~root)
      ~active_run:(Run_manager.active_for_console st ext)
      ~claim:(Run_manager.claim st)
      ~keepawake:(Keepawake_api.in_force ~root)
      ()
  with
  | Ok j -> json_resp http_ok (with_disk_floor st j)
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

(* POST /api/consoles/<id>/keepawake?on=1|0: the hub acts as the OS user. *)
let handle_keepawake st (console, on) =
  of_result
    (Keepawake_api.toggle
       ~root:(Run_manager.claims_root st)
       ~owner:(Console_claim.Owner.current ())
       console ~on)

(* GET /api/keepawake?watch_port=N: a watch page's console. *)
let handle_keepawake_lookup st watch_port =
  of_result
    (let* consoles =
       map_err http_server_error
         (Console_config.load ~path:(Run_manager.config_path st) ())
     in
     Keepawake_api.find_by_watch_port
       ~root:(Run_manager.claims_root st)
       consoles ~watch_port)

(* POST /api/consoles/<id>/view/<action>: anyone who may open the hub, since
   viewing sends nothing to the console. *)
let handle_view views console action =
  match views with
  | Some v -> of_result (Console_view.handle v console action)
  | None -> err_resp http_not_found "viewing is off"

let handle_post st ?manual ?views ~admit caller path body =
  match
    ( Manual_control.action_of_path path,
      Console_view.action_of_path path,
      Keepawake_api.toggle_of_path path,
      Sequence_api.resume_id_of_path path )
  with
  | Some (console, action), _, _, _ ->
      if action = Manual_control.Start then release_view views console;
      handle_manual manual caller console action body
  | None, Some (console, action), _, _ -> handle_view views console action
  | None, None, Some toggle, _ -> handle_keepawake st toggle
  | None, None, None, Some seq_id ->
      handle_resume_sequence ?views st ~admit seq_id body
  | None, None, None, None -> handle_stop st path

let handle_get st path =
  match Keepawake_api.watch_port_of_path path with
  | Some port -> handle_keepawake_lookup st port
  | None -> err_resp http_not_found ("not found: GET " ^ path)

(* The hub's page, with the person token its run requests send back. *)
let index_page gate () =
  Result.map (Run_gate.embed_token gate) (Ui_page.index_html ())

let route ?manual ?views ?(caller = Manual_access.nobody)
    ?(gate = Run_gate.refusing) ?(header = fun _ -> None) st meth path body =
  let admit = Run_gate.admit gate (Run_gate.starter gate ~header) in
  Run_manager.reap_all st;
  Option.iter Manual_control.sweep manual;
  Option.iter Console_view.sweep views;
  match (meth, path) with
  | "GET", ("/" | "/index.html") ->
      serve_asset "text/html; charset=utf-8" (index_page gate)
  | "GET", "/style.css" ->
      serve_asset "text/css; charset=utf-8" Ui_page.style_css
  | "GET", "/app.js" ->
      serve_asset "application/javascript; charset=utf-8" Ui_page.app_js
  | "GET", "/manual.js" ->
      serve_asset "application/javascript; charset=utf-8" Ui_page.manual_js
  | "GET", "/view.js" ->
      serve_asset "application/javascript; charset=utf-8" Ui_page.view_js
  | "GET", "/sequences.js" ->
      serve_asset "application/javascript; charset=utf-8" Ui_page.sequences_js
  | "GET", "/queues.js" ->
      serve_asset "application/javascript; charset=utf-8" Ui_page.queues_js
  | "GET", "/api/programs" -> json_resp http_ok (Ui_api.programs_json ())
  | "GET", "/api/sequences" ->
      json_resp http_ok
        (Sequence_api.list_json ~runs_dir:(Run_manager.runs_dir st))
  | "GET", "/api/queues" ->
      json_resp http_ok
        (Queue_api.list_json ~runs_dir:(Run_manager.runs_dir st)
           ~claims_root:(Run_manager.claims_root st))
  | "POST", "/api/sequences" -> handle_post_sequence ?views st ~admit body
  | "GET", "/api/devices" -> json_resp http_ok (Ui_api.devices_json ())
  | "GET", "/api/consoles" -> handle_get_consoles st
  | "POST", "/api/consoles" -> handle_post_console st body
  | "GET", "/api/runs" -> json_resp http_ok (Run_manager.all_runs_json st)
  | "GET", "/api/history" -> handle_get_history st
  | "POST", "/api/runs" -> handle_post_run ?views st ~admit body
  | "GET", "/api/manual" ->
      json_resp http_ok (Manual_control.status_json manual caller)
  | "POST", p -> handle_post st ?manual ?views ~admit caller p body
  | "GET", p -> handle_get st p
  | _ -> err_resp http_not_found ("not found: " ^ meth ^ " " ^ path)
