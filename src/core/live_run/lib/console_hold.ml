module Claim = Console_claim.Claim

let ( let* ) = Result.bind

(* What a backend drives: a console, by its claim key, or nothing (a dry run's
   frames on the daemon's fake board). *)
type place = Console of string | Dry_run of Daemon_process.frames

let configured consoles (backend : Daemon_process.backend) =
  let same (c : Console_config.console) =
    match (backend, c.backend) with
    | Switch { serial = Some s; _ }, Switch { serial = Some s'; _ } -> s = s'
    | Mgba { port }, Mgba { port = p } -> port = p
    | _ -> false
  in
  List.find_opt same consoles

let place consoles (backend : Daemon_process.backend) =
  match (configured consoles backend, backend) with
  | Some c, _ -> Console c.id
  | None, Switch { serial = Some s; _ } -> Console (Claim.key_of_serial s)
  | None, Mgba { port } -> Console ("mgba-" ^ string_of_int port)
  | None, Switch { serial = None; frames } -> Dry_run frames

let console_id consoles backend =
  Option.map
    (fun (c : Console_config.console) -> c.id)
    (configured consoles backend)

let key consoles backend =
  match place consoles backend with Console k -> Some k | Dry_run _ -> None

(* Unix.tm counts years from 1900. *)
let tm_year_base = 1900

let run_id label =
  match Sys.getenv_opt Detach.run_id_env with
  | Some id when id <> "" -> id
  | _ ->
      let t = Unix.localtime (Unix.gettimeofday ()) in
      Printf.sprintf "%s-%04d%02d%02d-%02d%02d%02d" label
        (t.tm_year + tm_year_base) (t.tm_mon + 1) t.tm_mday t.tm_hour t.tm_min
        t.tm_sec

let series_label (info : Run_record.info) =
  match List.assoc_opt "program" info.program with
  | Some name -> name
  | None -> info.from_id ^ ".." ^ info.to_id

(* The exit code of a run stopped by a second Ctrl-C (128 + SIGINT). *)
let interrupted = 130

(* Ctrl-C in the holder's terminal: the first asks the holder to stop, as
   gamepilot stop does; the second ends the process at once. *)
let on_ctrl_c held ~owner =
  Sys.Signal_handle
    (fun _ ->
      if Claim.stop_requested held then exit interrupted
      else (
        Claim.ask_stop held ~owner:(owner ^ " (Ctrl-C)");
        prerr_endline "[Console] stopping; Ctrl-C again to end at once"))

(* The claim's stop is checked at every wait of the program's session, and a
   Stop from the watch page becomes the claim's, so the series ends too. *)
let held_body held ~owner backend body =
  let previous = Sys.signal Sys.sigint (on_ctrl_c held ~owner) in
  Fun.protect
    ~finally:(fun () ->
      Sys.set_signal Sys.sigint previous;
      Claim.release held)
    (fun () ->
      Live.with_run_stop
        ~requested:(fun () -> Claim.stop_requested held)
        ~request:(fun () -> Claim.ask_stop held ~owner:"the watch page")
        (fun () -> body (Daemon_process.claimed held backend)))

let busy_exit e =
  print_endline ("[Console] " ^ e);
  1

let announce k kind id =
  Printf.printf "[Console] %s: %s %s (stop: gamepilot stop %s)\n%!" k
    (Console_claim.Claim_record.kind_name kind)
    id id

(* A run applies its own keep-awake default again: the toggle a person put in
   force holds only until the next run (Console-Control.md, "Keep-awake"). *)
let end_toggle ~root k (kind : Console_claim.Claim_record.kind) =
  match kind with
  | Session -> ()
  | Run -> (
      match Console_claim.Keepawake_toggle.clear ~root k with
      | Ok () -> ()
      | Error e ->
          prerr_endline ("[Console] keep-awake toggle not cleared: " ^ e))

(* Off and a reservation for someone else refuse the console as a holder
   does: [busy], with who and why. *)
let on_console ~root k backend ~kind ~id ~busy body =
  let owner = Console_claim.Owner.current () in
  let override = Console_claim.Console_access.override_requested () in
  match
    Result.bind (Console_claim.Console_access.admit ~root k ~owner ~override)
      (fun () -> Claim.take ~root k ~kind ~id ~owner)
  with
  | Ok held ->
      announce k kind id;
      end_toggle ~root k kind;
      held_body held ~owner backend body
  | Error e -> busy e

let with_target ?root ?consoles backend ~kind ~id ~busy body =
  let root = Option.value root ~default:(Claim.default_root ()) in
  let* consoles =
    Option.fold ~none:(Console_config.load ()) ~some:Result.ok consoles
  in
  match place consoles backend with
  | Dry_run frames -> Ok (body (Daemon_process.dry_run frames))
  | Console k -> Ok (on_console ~root k backend ~kind ~id ~busy body)
