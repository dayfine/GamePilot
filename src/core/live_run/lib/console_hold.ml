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

let key consoles backend =
  match place consoles backend with Console k -> Some k | Dry_run _ -> None

(* Unix.tm counts years from 1900. *)
let tm_year_base = 1900

let run_id label =
  let t = Unix.localtime (Unix.gettimeofday ()) in
  Printf.sprintf "%s-%04d%02d%02d-%02d%02d%02d" label (t.tm_year + tm_year_base)
    (t.tm_mon + 1) t.tm_mday t.tm_hour t.tm_min t.tm_sec

let series_label (info : Run_record.info) =
  match List.assoc_opt "program" info.program with
  | Some name -> name
  | None -> info.from_id ^ ".." ^ info.to_id

let held_body held backend body =
  Fun.protect
    ~finally:(fun () -> Claim.release held)
    (fun () -> body (Daemon_process.claimed held backend))

let busy_exit e =
  print_endline ("[Console] " ^ e);
  1

let announce k kind id =
  Printf.printf "[Console] %s: %s %s (stop: gamepilot stop %s)\n%!" k
    (Console_claim.Claim_record.kind_name kind)
    id id

let on_console ~root k backend ~kind ~id ~busy body =
  let owner = Console_claim.Owner.current () in
  match Claim.take ~root k ~kind ~id ~owner with
  | Ok held ->
      announce k kind id;
      held_body held backend body
  | Error e -> busy e

let with_target ?root ?consoles backend ~kind ~id ~busy body =
  let root = Option.value root ~default:(Claim.default_root ()) in
  let* consoles =
    Option.fold ~none:(Console_config.load ()) ~some:Result.ok consoles
  in
  match place consoles backend with
  | Dry_run frames -> Ok (body (Daemon_process.dry_run frames))
  | Console k -> Ok (on_console ~root k backend ~kind ~id ~busy body)
