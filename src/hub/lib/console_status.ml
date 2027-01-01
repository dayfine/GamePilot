module Claim = Console_claim.Claim
module R = Console_claim.Claim_record
module Slot = Live_run.Run_slot

type slot = { info : Slot.info; stop_asked_by : string option }

let opt_json f = Option.fold ~none:`Null ~some:f
let ms_per_s = 1000.

let read_slot ~root key =
  Option.map
    (fun info -> { info; stop_asked_by = Slot.stop_owner ~root key })
    (Slot.read ~root key)

let slot_of_console ~root (c : Console_config.console) =
  match Claim.key_of_console c.id with
  | Ok key -> read_slot ~root key
  | Error _ -> None

let held_json (h : R.holder) stop_asked_by =
  let watch_port = Option.bind h.daemon (fun (d : R.daemon) -> d.watch_port) in
  `Assoc
    [
      ("state", `String "held");
      ("kind", `String (R.kind_name h.kind));
      ("id", `String h.id);
      ("owner", `String h.owner);
      ("since_ms", `Int h.since_ms);
      ("stop_asked_by", opt_json (fun o -> `String o) stop_asked_by);
      ("watch_port", opt_json (fun p -> `Int p) watch_port);
    ]

let claim_json : Claim.state -> Yojson.Safe.t = function
  | Free -> `Assoc [ ("state", `String "free") ]
  | Held_unread e ->
      `Assoc [ ("state", `String "unreadable"); ("error", `String e) ]
  | Held { holder; stop_asked_by; _ } -> held_json holder stop_asked_by

let slot_entry_json { info; stop_asked_by } =
  `Assoc
    [
      ("kind", `String (Slot.kind_name info.kind));
      ("id", `String info.id);
      ("owner", `String info.owner);
      ("pid", `Int info.pid);
      ("run_folder", opt_json (fun s -> `String s) info.run_folder);
      ("since", `String info.since);
      ("stop_asked_by", opt_json (fun o -> `String o) stop_asked_by);
    ]

let slot_json = opt_json slot_entry_json

let slot_busy (info : Slot.info) =
  match info.kind with
  | Slot.Run -> Printf.sprintf "held by run %s (%s)" info.id info.owner
  | Slot.Hand -> "driven by " ^ info.owner

let claim_busy : Claim.state -> string option = function
  | Free -> None
  | Held { holder = h; _ } ->
      Some
        (Printf.sprintf "held by %s %s (%s)" (R.kind_name h.kind) h.id h.owner)
  | Held_unread e -> Some ("held: " ^ e)

let busy_reason ?slot claim =
  match slot with
  | Some { info; _ } -> Some (slot_busy info)
  | None -> claim_busy claim

let clock ms =
  let t = Unix.localtime (float_of_int ms /. ms_per_s) in
  Printf.sprintf "%02d:%02d:%02d" t.tm_hour t.tm_min t.tm_sec

let daemon_text (d : R.daemon) =
  Printf.sprintf ", daemon port %d%s" d.port
    (Option.fold ~none:""
       ~some:(Printf.sprintf ", watch http://127.0.0.1:%d/")
       d.watch_port)

let stop_text = Option.fold ~none:"" ~some:(( ^ ) ", stop asked by ")

let slot_text ~daemon { info; stop_asked_by } =
  let d = Option.fold ~none:"" ~some:daemon_text daemon in
  let stop = stop_text stop_asked_by in
  match info.kind with
  | Slot.Run ->
      let folder =
        Option.fold ~none:"" ~some:(( ^ ) ", folder ") info.run_folder
      in
      Printf.sprintf "run %s, owner %s, since %s%s%s%s" info.id info.owner
        info.since folder d stop
  | Slot.Hand ->
      Printf.sprintf "driven by %s, since %s%s%s" info.owner info.since d stop

let holder_text ~slot (v : Claim.view) =
  let h = v.holder in
  let d = Option.fold ~none:"" ~some:daemon_text h.daemon in
  let stop = stop_text v.stop_asked_by in
  match (h.kind, slot) with
  | R.Session, Some s -> slot_text ~daemon:h.daemon s
  | R.Session, None ->
      Printf.sprintf "session, idle (%s, owner %s, since %s)%s%s" h.id h.owner
        (clock h.since_ms) d stop
  | R.Run, _ ->
      Printf.sprintf "run %s, owner %s, since %s%s%s" h.id h.owner
        (clock h.since_ms) d stop

let describe_state ?occupant ?slot = function
  | Claim.Free -> (
      match (slot, occupant) with
      | Some s, _ -> slot_text ~daemon:None s
      | None, Some o ->
          "occupied outside GamePilot by " ^ Console_occupant.describe o
      | None, None -> "free")
  | Claim.Held v -> holder_text ~slot v
  | Claim.Held_unread e -> "held (claim unreadable: " ^ e ^ ")"

let claim_status ~occupied ~ready ~active : Claim.state -> string = function
  | Held { holder = { kind = Run; _ }; _ } -> "running"
  | Held { holder = { kind = Session; _ }; _ } -> "session"
  | Held_unread _ -> "held"
  | Free when active -> "running"
  | Free when occupied -> "occupied"
  | Free -> if ready then "ready" else "offline"

let status ?(occupied = false) ?slot ~claim ~ready ~active () =
  match slot with
  | Some { info = { kind = Slot.Run; _ }; _ } -> "running"
  | Some { info = { kind = Slot.Hand; _ }; _ } -> "hand"
  | None -> claim_status ~occupied ~ready ~active claim

let health (c : Console_config.console) =
  match c.backend with
  | Switch { serial = Some port; capture; _ } ->
      let ok = Sys.win32 || Sys.file_exists port in
      let msg =
        if ok then Printf.sprintf "serial %s, capture %s" port capture
        else Printf.sprintf "serial port %s not connected" port
      in
      (ok, msg)
  | Switch { serial = None; capture; _ } ->
      (true, Printf.sprintf "capture %s (no serial)" capture)
  | Mgba { port } -> (true, Printf.sprintf "mGBA bridge port %d" port)

let fourcc_fields =
  Option.fold ~none:[] ~some:(fun f -> [ ("capture_fourcc", `String f) ])

let backend_fields (c : Console_config.console) =
  match c.backend with
  | Switch { serial; capture; capture_fourcc } ->
      [
        ("backend", `String "switch");
        ("capture", `String capture);
        ("serial", opt_json (fun s -> `String s) serial);
      ]
      @ fourcc_fields capture_fourcc
  | Mgba { port } -> [ ("backend", `String "mgba"); ("mgba_port", `Int port) ]

let json ~active_run ~claim ?(slot = fun _ -> None) ~keepawake
    ?(occupant = fun _ -> None) (c : Console_config.console) =
  let ready, detail = health c
  and active = active_run c
  and held = claim c
  and held_slot = slot c in
  let outside = occupant c in
  let status =
    status ~occupied:(outside <> None) ?slot:held_slot ~claim:held ~ready
      ~active:(active <> None) ()
  in
  `Assoc
    ([
       ("id", `String c.id);
       ("name", `String c.name);
       ("ready", `Bool ready);
       ("status", `String status);
       ("detail", `String detail);
       ("watch_port", opt_json (fun p -> `Int p) c.watch_port);
       ("active_run", Option.value active ~default:`Null);
       ("claim", claim_json held);
       ("slot", slot_json held_slot);
       ("occupant", opt_json Console_occupant.to_json outside);
       ("keepawake", Keepawake_api.toggled_json (keepawake c));
     ]
    @ backend_fields c)

let disk_floor_line = function
  | Run_record.Disk_floor.Ok _ | Unknown _ -> None
  | Low _ as s -> Some ("WARNING: " ^ Run_record.Disk_floor.message s)
  | Full _ as s -> Some ("DISK FULL: " ^ Run_record.Disk_floor.message s)

let disk_floor_obj ~status ~free_gib ~message =
  `Assoc
    [
      ("status", `String status);
      ("free_gib", opt_json (fun g -> `Float g) free_gib);
      ("message", `String message);
    ]

let disk_floor_json (s : Run_record.Disk_floor.status) =
  let message = Run_record.Disk_floor.message s in
  match s with
  | Ok { free_gib } ->
      disk_floor_obj ~status:"ok" ~free_gib:(Some free_gib) ~message
  | Low { free_gib; _ } ->
      disk_floor_obj ~status:"warn" ~free_gib:(Some free_gib) ~message
  | Full { free_gib; _ } ->
      disk_floor_obj ~status:"refuse" ~free_gib:(Some free_gib) ~message
  | Unknown _ -> disk_floor_obj ~status:"unknown" ~free_gib:None ~message

let disk_floor_for_runs_dir ?free_bytes ?getenv runs_dir =
  if Run_record.Disk_floor.is_disabled ?getenv () then
    disk_floor_obj ~status:"ok" ~free_gib:None
      ~message:"disk floor check disabled"
  else disk_floor_json (Run_record.Disk_floor.status_of ?free_bytes runs_dir)
