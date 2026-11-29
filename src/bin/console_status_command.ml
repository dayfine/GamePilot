(* gamepilot console status [--console ID] [--history N]: who holds each
   console (docs/design/Console-Control.md, "The console's claim"): every
   console in consoles.json, free or held, and any other console a claim
   names, with its daemon and the last N lines of its history. *)

module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let usage = "  gamepilot console status [--console ID] [--history N]\n"
let default_history = 0

type flags = { console : string option; history : int }

let rec parse f = function
  | [] -> Ok f
  | "--console" :: v :: rest -> parse { f with console = Some v } rest
  | "--history" :: v :: rest -> (
      match int_of_string_opt v with
      | Some n when n >= 0 -> parse { f with history = n } rest
      | _ -> Error ("bad --history " ^ v))
  | a :: _ -> Error ("unknown argument " ^ a)

let clock ms =
  let t = Unix.localtime (float_of_int ms /. 1000.) in
  Printf.sprintf "%02d:%02d:%02d" t.tm_hour t.tm_min t.tm_sec

let daemon_text (d : R.daemon) =
  Printf.sprintf ", daemon port %d%s" d.port
    (Option.fold ~none:""
       ~some:(Printf.sprintf ", watch http://127.0.0.1:%d/")
       d.watch_port)

let holder_text (v : Claim.view) =
  let h = v.holder in
  Printf.sprintf "%s %s, owner %s, since %s%s%s" (R.kind_name h.kind) h.id
    h.owner (clock h.since_ms)
    (Option.fold ~none:"" ~some:daemon_text h.daemon)
    (Option.fold ~none:"" ~some:(( ^ ) ", stop asked by ") v.stop_asked_by)

let state_text = function
  | Claim.Free -> "free"
  | Claim.Held v -> holder_text v
  | Claim.Held_unread e -> "held (claim unreadable: " ^ e ^ ")"

let event_text (l : R.line) =
  clock l.t_ms ^ " "
  ^
  match l.event with
  | R.Taken h ->
      Printf.sprintf "taken by %s %s (%s)" (R.kind_name h.kind) h.id h.owner
  | R.Released h -> Printf.sprintf "released by %s %s" (R.kind_name h.kind) h.id
  | R.Stop_asked { id; owner } ->
      Printf.sprintf "stop of %s asked by %s" id owner
  | R.Forced { id; owner } -> Printf.sprintf "%s forced by %s's stop" id owner

let last n l = List.filteri (fun i _ -> i >= List.length l - n) l

let print_console ~root ~history key =
  Printf.printf "%s: %s\n" key (state_text (Claim.read ~root key));
  if history > 0 then
    match Claim.history ~root key with
    | Ok lines ->
        List.iter
          (fun l -> print_endline ("  " ^ event_text l))
          (last history lines)
    | Error e -> print_endline ("  history unreadable: " ^ e)

(* The configured consoles in order, then any other claimed key. *)
let keys ~root (consoles : Console_config.t) =
  let configured =
    List.map (fun (c : Console_config.console) -> c.id) consoles
  in
  configured
  @ List.filter_map
      (fun (k, _) -> if List.mem k configured then None else Some k)
      (Claim.list ~root)

let main args =
  let ( let* ) = Result.bind in
  let* f = parse { console = None; history = default_history } args in
  let* consoles = Console_config.load () in
  let root = Claim.default_root () in
  let* chosen =
    match f.console with
    | Some id -> Result.map (fun k -> [ k ]) (Claim.key_of_console id)
    | None -> Ok (keys ~root consoles)
  in
  if chosen = [] then print_endline "no consoles configured or claimed";
  List.iter (print_console ~root ~history:f.history) chosen;
  Ok 0
