module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let opt_json f = Option.fold ~none:`Null ~some:f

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

let status ?(occupied = false) ~(claim : Claim.state) ~ready ~active () =
  match claim with
  | Held { holder = { kind = Run; _ }; _ } -> "running"
  | Held { holder = { kind = Session; _ }; _ } -> "session"
  | Held_unread _ -> "held"
  | Free when active -> "running"
  | Free when occupied -> "occupied"
  | Free -> if ready then "ready" else "offline"

let health (c : Console_config.console) =
  match c.backend with
  | Switch { serial = Some port; capture } ->
      let ok = Sys.win32 || Sys.file_exists port in
      let msg =
        if ok then Printf.sprintf "serial %s, capture %s" port capture
        else Printf.sprintf "serial port %s not connected" port
      in
      (ok, msg)
  | Switch { serial = None; capture } ->
      (true, Printf.sprintf "capture %s (no serial)" capture)
  | Mgba { port } -> (true, Printf.sprintf "mGBA bridge port %d" port)

let backend_fields (c : Console_config.console) =
  match c.backend with
  | Switch { serial; capture } ->
      [
        ("backend", `String "switch");
        ("capture", `String capture);
        ("serial", opt_json (fun s -> `String s) serial);
      ]
  | Mgba { port } -> [ ("backend", `String "mgba"); ("mgba_port", `Int port) ]

let json ~active_run ~claim ~keepawake ?(occupant = fun _ -> None)
    (c : Console_config.console) =
  let ready, detail = health c and active = active_run c and held = claim c in
  let outside = occupant c in
  let status =
    status ~occupied:(outside <> None) ~claim:held ~ready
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
       ("occupant", opt_json Console_occupant.to_json outside);
       ("keepawake", Keepawake_api.toggled_json (keepawake c));
     ]
    @ backend_fields c)
