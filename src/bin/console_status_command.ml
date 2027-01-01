(* gamepilot console status [--console ID] [--history N]: who holds each
   console (docs/design/Console-Control.md, "The console's claim"): every
   console in consoles.json, free or held, and any other console a claim
   names, with its daemon and the last N lines of its history. A console with
   a free claim whose serial port an app outside GamePilot has open (the
   Pokémon Automation app) reads occupied (Ui_hub.Console_occupant). *)

module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let usage = "  gamepilot console status [--console ID] [--history N]\n"
let default_history = 0

type flags = { cli : Console_cli.t; history : int }

let rec parse f = function
  | [] -> Ok f
  | "--history" :: v :: rest ->
      Result.bind (Console_cli.parse_nonneg ~flag:"--history" v) (fun history ->
          parse { f with history } rest)
  | args -> (
      match Console_cli.step ~console:true f.cli args with
      | Some (cli, rest) -> parse { f with cli } rest
      | None -> Console_cli.unknown_arg args)

let clock ms =
  let t = Unix.localtime (float_of_int ms /. 1000.) in
  Printf.sprintf "%02d:%02d:%02d" t.tm_hour t.tm_min t.tm_sec

let event_text (l : R.line) = clock l.t_ms ^ " " ^ R.describe l.event
let last n l = List.filteri (fun i _ -> i >= List.length l - n) l

module Access = Console_claim.Console_access

let date_time = Access.date_time

let off_line (o : Access.off) =
  Printf.sprintf "off since %s (by %s): %s" (date_time o.at_ms) o.by o.note

let reserved_line (r : Access.reservation) =
  Printf.sprintf "reserved for %s since %s (by %s): %s" r.for_owner
    (date_time r.at_ms) r.by r.note

(* A line when set, one saying so when its file cannot be read. *)
let line_of name text = function
  | Ok (Some v) -> [ text v ]
  | Ok None -> []
  | Error e -> [ name ^ " unreadable: " ^ e ]

let keepawake_line (t : Console_claim.Keepawake_toggle.toggled) =
  Printf.sprintf "keep-awake %s since %s (by %s), until the next run"
    (Console_claim.Keepawake_toggle.describe t.setting)
    (date_time t.at_ms) t.by

(* Off, the reservation and the keep-awake toggle, a line each when set. *)
let access_lines ~root key =
  line_of "off.json" off_line (Access.off ~root key)
  @ line_of "reserve.json" reserved_line (Access.reservation ~root key)
  @ line_of "console.json" keepawake_line
      (Console_claim.Keepawake_toggle.read ~root key)

let print_console ~root ~history ~occupant key =
  let status =
    Ui_hub.Console_status.describe_state ?occupant:(occupant key)
      ?slot:(Ui_hub.Console_status.read_slot ~root key)
      (Claim.read ~root key)
  in
  Printf.printf "%s: %s\n" key status;
  List.iter (fun l -> print_endline ("  " ^ l)) (access_lines ~root key);
  if history > 0 then
    match Claim.history ~root key with
    | Ok lines ->
        List.iter
          (fun l -> print_endline ("  " ^ event_text l))
          (last history lines)
    | Error e -> print_endline ("  history unreadable: " ^ e)

(* The configured consoles in order, then any other claimed or slotted key. *)
let keys ~root (consoles : Console_config.t) =
  let configured =
    List.map (fun (c : Console_config.console) -> c.id) consoles
  in
  let extra =
    List.map fst (Claim.list ~root) @ List.map fst (Run_slot.list ~root)
    |> List.sort_uniq String.compare
  in
  configured @ List.filter (fun k -> not (List.mem k configured)) extra

let print_disk_floor_banner () =
  if not (Run_record.Disk_floor.is_disabled ()) then
    let status =
      Run_record.Disk_floor.status_of (Run_record.default_runs_dir ())
    in
    Option.iter print_endline (Ui_hub.Console_status.disk_floor_line status)

let main args =
  let ( let* ) = Result.bind in
  let* f = parse { cli = Console_cli.empty; history = default_history } args in
  let* consoles = Console_config.load () in
  let root = Console_cli.claim_root () in
  let* chosen_opt = Console_cli.resolve_console_key_opt f.cli in
  print_disk_floor_banner ();
  let chosen =
    match chosen_opt with Some k -> [ k ] | None -> keys ~root consoles
  in
  if chosen = [] then print_endline "no consoles configured or claimed";
  let holders = Ui_hub.Console_occupant.probe consoles in
  let occupant id =
    Option.bind
      (Console_config.find consoles id)
      (Ui_hub.Console_occupant.outside holders)
  in
  List.iter (print_console ~root ~history:f.history ~occupant) chosen;
  Ok 0
