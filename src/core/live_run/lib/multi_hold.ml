(* Deadlock-free multi-console claim acquisition (Multi_hold.mli). *)

module Claim = Console_claim.Claim

let ( let* ) = Result.bind

type slot_request = { slot : string; backend : Daemon_process.backend }

type held_slot = {
  slot : string;
  claim_key : string option;
  target : Daemon_process.target;
}

type hold = Held_claim of Claim.held | Held_slot of Daemon_process.attached
type acquired = { key : string; hold : hold }

type acquire_env = {
  root : string;
  consoles : Console_config.t;
  attach : bool;
  keep_session : bool;
  steps : Console_hold.session_steps;
  args : string list option;
  kind : Console_claim.Claim_record.kind;
  id : string;
  owner : string;
  override : bool;
}

let interrupted = 130

let canonical_order consoles requests =
  requests
  |> List.filter_map (fun req ->
         Option.map (fun k -> (k, req)) (Console_hold.key consoles req.backend))
  |> List.sort (fun (k1, _) (k2, _) -> String.compare k1 k2)

let check_duplicates ordered =
  let rec go = function
    | (k1, _) :: (k2, _) :: _ when k1 = k2 ->
        Error
          (Printf.sprintf "duplicate console %s requested by multiple slots" k1)
    | _ :: rest -> go rest
    | [] -> Ok ()
  in
  go ordered

let any_stop_requested slots =
  List.exists (fun s -> Daemon_process.stop_asked s.target) slots

let ask_all_stop ~owner slots =
  List.iter (fun s -> Daemon_process.ask_stop s.target ~owner) slots

let release_one = function
  | Held_claim h -> Claim.release h
  | Held_slot s -> Run_slot.release s.slot

let release_all acquired_rev =
  List.iter (fun a -> release_one a.hold) acquired_rev

let slot_busy_message key (info : Run_slot.info) =
  match info.kind with
  | Run_slot.Run ->
      Printf.sprintf "console %s is busy: run %s (by %s, PID %d)" key info.id
        info.owner info.pid
  | Run_slot.Hand ->
      Printf.sprintf "console %s is driven by %s (%s, PID %d)" key info.owner
        info.id info.pid

let acquire_slot ~root key ~id ~owner =
  match Run_slot.acquire ~root key ~kind:Run_slot.Run ~id ~owner () with
  | Ok slot -> Ok slot
  | Error (Run_slot.Busy info) -> Error (slot_busy_message key info)
  | Error (Run_slot.Io e) -> Error e

let is_configured_switch consoles (backend : Daemon_process.backend) =
  match (Console_hold.console_id consoles backend, backend) with
  | Some _, Switch { serial = Some _; frames = Capture _ } -> true
  | _ -> false

let take_claim env key =
  let* () =
    Console_claim.Console_access.admit ~root:env.root key ~owner:env.owner
      ~override:env.override
  in
  let* held =
    Claim.take ?args:env.args ~root:env.root key ~kind:env.kind ~id:env.id
      ~owner:env.owner
  in
  Ok { key; hold = Held_claim held }

let take_attached env key =
  let* () =
    Console_claim.Console_access.admit ~root:env.root key ~owner:env.owner
      ~override:env.override
  in
  let* slot = acquire_slot ~root:env.root key ~id:env.id ~owner:env.owner in
  match
    Stale_session.ensure_daemon ~root:env.root ~steps:env.steps
      ~keep_session:env.keep_session ~owner:env.owner key
  with
  | Ok d ->
      let attached : Daemon_process.attached =
        {
          slot;
          port = d.port;
          watch_port = d.watch_port;
          watch_token = d.watch_token;
        }
      in
      Ok { key; hold = Held_slot attached }
  | Error e ->
      Run_slot.release slot;
      Error e

let take_one env (key, (req : slot_request)) =
  let should_attach =
    env.attach
    && env.kind = Console_claim.Claim_record.Run
    && is_configured_switch env.consoles req.backend
  in
  if should_attach then take_attached env key else take_claim env key

let acquire_one env acc entry =
  match take_one env entry with
  | Ok item -> Ok (item :: acc)
  | Error e ->
      release_all acc;
      Error e

let acquire_all env ordered =
  let step acc entry = Result.bind acc (fun rev -> acquire_one env rev entry) in
  List.fold_left step (Ok []) ordered

let restore_keepawake = function
  | None -> ()
  | Some port ->
      ignore (Daemon_keepawake.set ~port Daemon_run.default_keepawake)

let end_toggle ?session_port ~root key (kind : Console_claim.Claim_record.kind)
    =
  match kind with
  | Session -> ()
  | Run ->
      let had_toggle =
        match Console_claim.Keepawake_toggle.read ~root key with
        | Ok (Some _) -> true
        | Ok None | Error _ -> false
      in
      (match Console_claim.Keepawake_toggle.clear ~root key with
      | Ok () -> ()
      | Error e ->
          prerr_endline ("[Console] keep-awake toggle not cleared: " ^ e));
      if had_toggle then restore_keepawake session_port

let prepare_one ~root ~kind ~id a =
  Printf.printf "[Console] %s: %s %s (stop: gamepilot stop %s)\n%!" a.key
    (Console_claim.Claim_record.kind_name kind)
    id id;
  match a.hold with
  | Held_claim h ->
      Left_daemon.end_left h;
      end_toggle ~root a.key kind
  | Held_slot s -> end_toggle ~session_port:s.port ~root a.key kind

let prepare_acquired ~root ~kind ~id acquired_order =
  List.iter (prepare_one ~root ~kind ~id) acquired_order

let dry_run_target = function
  | Daemon_process.Switch { frames; _ } -> Daemon_process.dry_run frames
  | Daemon_process.Mgba _ -> Daemon_process.dry_run (Daemon_process.Replay "")

let target_of_hold backend = function
  | Held_claim h -> Daemon_process.claimed h backend
  | Held_slot s -> Daemon_process.attached s backend

let held_slot_of consoles by_key req =
  match Console_hold.key consoles req.backend with
  | Some key ->
      let hold = List.assoc key by_key in
      {
        slot = req.slot;
        claim_key = Some key;
        target = target_of_hold req.backend hold;
      }
  | None ->
      { slot = req.slot; claim_key = None; target = dry_run_target req.backend }

let build_held_slots consoles acquired_rev requests =
  let by_key = List.map (fun a -> (a.key, a.hold)) acquired_rev in
  List.map (held_slot_of consoles by_key) requests

let on_ctrl_c slots ~owner =
  Sys.Signal_handle
    (fun _ ->
      if any_stop_requested slots then exit interrupted
      else (
        ask_all_stop ~owner:(owner ^ " (Ctrl-C)") slots;
        prerr_endline "[Console] stopping; Ctrl-C again to end at once"))

let run_held ~owner acquired_rev slots body =
  let previous = Sys.signal Sys.sigint (on_ctrl_c slots ~owner) in
  Fun.protect
    ~finally:(fun () ->
      Sys.set_signal Sys.sigint previous;
      release_all acquired_rev)
    (fun () ->
      Live.with_run_stop
        ~requested:(fun () -> any_stop_requested slots)
        ~request:(fun () -> ask_all_stop ~owner:"the watch page" slots)
        (fun () -> body slots))

let run_ordered env requests ordered ~busy body =
  match acquire_all env ordered with
  | Error e -> Ok (busy e)
  | Ok acquired_rev ->
      prepare_acquired ~root:env.root ~kind:env.kind ~id:env.id
        (List.rev acquired_rev);
      let slots = build_held_slots env.consoles acquired_rev requests in
      Ok (run_held ~owner:env.owner acquired_rev slots body)

let with_targets ?root ?consoles ?(attach = false) ?daemon
    ?(keep_session = false) ?session_steps ?args requests ~kind ~id ~busy body =
  let root = Option.value root ~default:(Claim.default_root ()) in
  let* consoles =
    Option.fold ~none:(Console_config.load ()) ~some:Result.ok consoles
  in
  let ordered = canonical_order consoles requests in
  let* () = check_duplicates ordered in
  if ordered = [] then Ok (body (build_held_slots consoles [] requests))
  else
    let owner = Console_claim.Owner.current () in
    let override = Console_claim.Console_access.override_requested () in
    let steps =
      Option.value session_steps
        ~default:(Stale_session.session_steps_for ?daemon ())
    in
    let env =
      {
        root;
        consoles;
        attach;
        keep_session;
        steps;
        args;
        kind;
        id;
        owner;
        override;
      }
    in
    run_ordered env requests ordered ~busy body
