module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

type outcome = Exited | Forced
type timing = { grace_s : float; kill_after_s : float; poll_s : float }

let timing = { grace_s = 10.; kill_after_s = 5.; poll_s = 0.2 }

(* The holder [pid] still holds the console. *)
let still_held ~root key pid =
  match Claim.read ~root key with
  | Claim.Held v -> v.holder.pid = pid
  | Claim.Held_unread _ -> true
  | Claim.Free -> false

let rec wait_until deadline ~poll_s gone =
  if gone () then true
  else if Unix.gettimeofday () > deadline then false
  else (
    Unix.sleepf poll_s;
    wait_until deadline ~poll_s gone)

let within t s gone =
  wait_until (Unix.gettimeofday () +. s) ~poll_s:t.poll_s gone

let signal pid s = ignore (Repo_io.File_io.result (fun () -> Unix.kill pid s))

(* SIGTERM, and SIGKILL if [gone] is still false [kill_after_s] later. On
   Windows, OCaml's Unix.kill emulates only SIGKILL (TerminateProcess), so it
   is sent at once. *)
let term_then_kill t ~gone pid =
  signal pid Sys.sigterm;
  if not (within t t.kill_after_s gone) then signal pid Sys.sigkill

let kill t ~gone pid =
  if Sys.win32 then signal pid Sys.sigkill else term_then_kill t ~gone pid

let alive pid () =
  Result.is_ok (Repo_io.File_io.result (fun () -> Unix.kill pid 0))

let end_process ?(timing = timing) pid =
  kill timing ~gone:(fun () -> not (alive pid ())) pid

let force t ~root key ~owner ~log (h : R.holder) =
  log
    (Printf.sprintf "[Stop] forcing %s %s (PID %d)" (R.kind_name h.kind) h.id
       h.pid);
  kill t ~gone:(fun () -> not (still_held ~root key h.pid)) h.pid;
  Option.iter
    (fun (d : R.daemon) ->
      log (Printf.sprintf "[Stop] stopping its daemon (PID %d)" d.pid);
      kill t ~gone:(fun () -> Sys.win32 || not (alive d.pid ())) d.pid)
    h.daemon;
  ignore (Claim.record_forced ~root key ~id:h.id ~owner);
  Forced

(* The daemon's Stop: the buttons released at once, the program told. *)
let release_buttons ~log (h : R.holder) =
  match h.daemon with
  | Some { watch_port = Some port; watch_token = Some token; _ } -> (
      match Watch_request.post_stop ~port ~token with
      | Ok true -> log "[Stop] buttons released, program told"
      | Ok false -> log "[Stop] buttons released (no program connected)"
      | Error e -> log ("[Stop] the daemon's Stop failed: " ^ e))
  | Some _ -> log "[Stop] its daemon has no watch page: the buttons wait for it"
  | None -> log "[Stop] no daemon running"

let gone ~root key (h : R.holder) () = not (still_held ~root key h.pid)

let end_holder timing ~root key ~owner ~force:now ~log (h : R.holder) =
  log
    (Printf.sprintf "[Stop] %s %s on console %s" (R.kind_name h.kind) h.id key);
  release_buttons ~log h;
  if (not now) && within timing timing.grace_s (gone ~root key h) then Exited
  else force timing ~root key ~owner ~log h

let find_run_key ~root id =
  match Run_slot.find_run ~root id with
  | Some (key, _) -> Some key
  | None -> Option.map (fun (v : Claim.view) -> v.key) (Claim.find_run ~root id)

let slot_still_held ~root key pid =
  match Run_slot.read ~root key with
  | Some (s : Run_slot.info) -> s.pid = pid
  | None -> false

let slot_gone ~root key (s : Run_slot.info) () =
  not (slot_still_held ~root key s.pid)

let force_slot t ~root key ~owner ~log (s : Run_slot.info) =
  log
    (Printf.sprintf "[Stop] forcing %s %s (PID %d)"
       (Run_slot.kind_name s.kind)
       s.id s.pid);
  kill t ~gone:(slot_gone ~root key s) s.pid;
  ignore (Claim.record_forced ~root key ~id:s.id ~owner);
  Forced

let release_claim_buttons ~root key ~log =
  match Claim.read ~root key with
  | Claim.Held { holder; _ } -> release_buttons ~log holder
  | Claim.Free | Claim.Held_unread _ -> ()

let hand_not_released timing key (s : Run_slot.info) =
  Printf.sprintf
    "console %s is driven by %s (PID %d): did not release within %.0f s" key
    s.owner s.pid timing.grace_s

(* A Hand slot's PID is the hub serving every console, so stop waits for it to
   release on slot.stop and never kills its process. *)
let finish_hand_slot timing ~root key (s : Run_slot.info) =
  if within timing timing.grace_s (slot_gone ~root key s) then Ok Exited
  else Error (hand_not_released timing key s)

let finish_run_slot timing ~root key ~owner ~force:now ~log (s : Run_slot.info)
    =
  if (not now) && within timing timing.grace_s (slot_gone ~root key s) then
    Ok Exited
  else Ok (force_slot timing ~root key ~owner ~log s)

let finish_slot timing ~root key ~owner ~force ~log (s : Run_slot.info) =
  match s.kind with
  | Run_slot.Hand -> finish_hand_slot timing ~root key s
  | Run_slot.Run -> finish_run_slot timing ~root key ~owner ~force ~log s

let end_slot timing ~root key ~owner ~force:now ~log (s : Run_slot.info) =
  log
    (Printf.sprintf "[Stop] %s %s on console %s"
       (Run_slot.kind_name s.kind)
       s.id key);
  ignore (Claim.record ~root key (R.Stop_asked { id = s.id; owner }));
  release_claim_buttons ~root key ~log;
  finish_slot timing ~root key ~owner ~force:now ~log s

let stop ?(timing = timing) ~root key ~owner ~force ~log =
  match Run_slot.read ~root key with
  | Some _ ->
      Result.bind
        (Run_slot.request_stop ~root key ~owner)
        (end_slot timing ~root key ~owner ~force ~log)
  | None ->
      Result.map
        (end_holder timing ~root key ~owner ~force ~log)
        (Claim.request_stop ~root key ~owner)
