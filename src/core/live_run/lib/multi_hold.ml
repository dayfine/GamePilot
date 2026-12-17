(* Deadlock-free multi-console claim acquisition (Multi_hold.mli). *)

module Claim = Console_claim.Claim

let ( let* ) = Result.bind

type slot_request = { slot : string; backend : Daemon_process.backend }

type held_slot = {
  slot : string;
  claim_key : string option;
  target : Daemon_process.target;
}

type acquired = {
  key : string;
  held : Claim.held;
  stopped : Session_handover.session option;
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
  List.iter
    (fun s ->
      Option.iter
        (fun held -> Claim.ask_stop held ~owner)
        (Daemon_process.target_claim s.target))
    slots

let release_all handover acquired_rev =
  List.iter (fun a -> Claim.release a.held) acquired_rev;
  List.iter
    (fun a -> Session_handover.give_back handover a.stopped)
    acquired_rev

let take_one ?args ~root ~handover ~kind ~id ~owner ~override key =
  let* () = Console_claim.Console_access.admit ~root key ~owner ~override in
  let* held, stopped =
    Session_handover.take handover ?args ~root key ~kind ~id ~owner
  in
  Ok { key; held; stopped }

let acquire_one ?args ~root ~handover ~kind ~id ~owner ~override acc (key, _) =
  match take_one ?args ~root ~handover ~kind ~id ~owner ~override key with
  | Ok item -> Ok (item :: acc)
  | Error e ->
      release_all handover acc;
      Error e

let acquire_all ?args ~root ~handover ~kind ~id ~owner ~override ordered =
  let step acc entry =
    Result.bind acc (fun rev ->
        acquire_one ?args ~root ~handover ~kind ~id ~owner ~override rev entry)
  in
  List.fold_left step (Ok []) ordered

let end_toggle ~root key (kind : Console_claim.Claim_record.kind) =
  match kind with
  | Session -> ()
  | Run -> (
      match Console_claim.Keepawake_toggle.clear ~root key with
      | Ok () -> ()
      | Error e ->
          prerr_endline ("[Console] keep-awake toggle not cleared: " ^ e))

let prepare_acquired ~root ~kind ~id acquired_order =
  List.iter
    (fun a ->
      Printf.printf "[Console] %s: %s %s (stop: gamepilot stop %s)\n%!" a.key
        (Console_claim.Claim_record.kind_name kind)
        id id;
      Left_daemon.end_left a.held;
      end_toggle ~root a.key kind)
    acquired_order

let dry_run_target = function
  | Daemon_process.Switch { frames; _ } -> Daemon_process.dry_run frames
  | Daemon_process.Mgba _ -> Daemon_process.dry_run (Daemon_process.Replay "")

let held_slot_of consoles by_key req =
  match Console_hold.key consoles req.backend with
  | Some key ->
      let held = List.assoc key by_key in
      {
        slot = req.slot;
        claim_key = Some key;
        target = Daemon_process.claimed held req.backend;
      }
  | None ->
      { slot = req.slot; claim_key = None; target = dry_run_target req.backend }

let build_held_slots consoles acquired_rev requests =
  let by_key = List.map (fun a -> (a.key, a.held)) acquired_rev in
  List.map (held_slot_of consoles by_key) requests

let on_ctrl_c slots ~owner =
  Sys.Signal_handle
    (fun _ ->
      if any_stop_requested slots then exit interrupted
      else (
        ask_all_stop ~owner:(owner ^ " (Ctrl-C)") slots;
        prerr_endline "[Console] stopping; Ctrl-C again to end at once"))

let run_held ~handover ~owner acquired_rev slots body =
  let previous = Sys.signal Sys.sigint (on_ctrl_c slots ~owner) in
  Fun.protect
    ~finally:(fun () ->
      Sys.set_signal Sys.sigint previous;
      release_all handover acquired_rev)
    (fun () ->
      Live.with_run_stop
        ~requested:(fun () -> any_stop_requested slots)
        ~request:(fun () -> ask_all_stop ~owner:"the watch page" slots)
        (fun () -> body slots))

let with_targets ?root ?consoles ?handover ?args requests ~kind ~id ~busy body =
  let root = Option.value root ~default:(Claim.default_root ()) in
  let handover =
    Option.value handover ~default:(Session_handover.console_steps ~root)
  in
  let* consoles =
    Option.fold ~none:(Console_config.load ()) ~some:Result.ok consoles
  in
  let ordered = canonical_order consoles requests in
  let* () = check_duplicates ordered in
  match ordered with
  | [] -> Ok (body (build_held_slots consoles [] requests))
  | _ -> (
      let owner = Console_claim.Owner.current () in
      let override = Console_claim.Console_access.override_requested () in
      match
        acquire_all ?args ~root ~handover ~kind ~id ~owner ~override ordered
      with
      | Error e -> Ok (busy e)
      | Ok acquired_rev ->
          prepare_acquired ~root ~kind ~id (List.rev acquired_rev);
          let slots = build_held_slots consoles acquired_rev requests in
          Ok (run_held ~handover ~owner acquired_rev slots body))
