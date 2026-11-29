(* gamepilot stop RUN_ID | --console ID [--force] [--owner NAME]: stops what
   holds a console (docs/design/Console-Control.md, "Stopping"), as the watch
   page's and the hub's Stop do: the claim's stop request, the daemon's Stop
   (the buttons released at once), and force if the holder has not exited
   10 s later, or at once with --force. *)

module Claim = Console_claim.Claim

let usage = "  gamepilot stop RUN_ID | --console ID [--force] [--owner NAME]\n"

type flags = {
  run : string option;
  console : string option;
  force : bool;
  owner : string option;
}

let rec parse f = function
  | [] -> Ok f
  | "--console" :: v :: rest -> parse { f with console = Some v } rest
  | "--force" :: rest -> parse { f with force = true } rest
  | "--owner" :: v :: rest -> parse { f with owner = Some v } rest
  | id :: rest when f.run = None && not (String.starts_with ~prefix:"-" id) ->
      parse { f with run = Some id } rest
  | a :: _ -> Error ("unknown argument " ^ a)

(* The console's key: the one given, or the one whose claim names the run. *)
let key ~root f =
  match (f.run, f.console) with
  | None, Some id -> Claim.key_of_console id
  | Some id, None ->
      Option.fold
        ~none:(Error ("no running run " ^ id ^ " (gamepilot console status)"))
        ~some:(fun (v : Claim.view) -> Ok v.key)
        (Claim.find_run ~root id)
  | _ -> Error "stop: a run ID or --console ID, not both"

let main args =
  let ( let* ) = Result.bind in
  let* f =
    parse { run = None; console = None; force = false; owner = None } args
  in
  let root = Claim.default_root () in
  let* key = key ~root f in
  let owner = Console_claim.Owner.current ?flag:f.owner () in
  let* outcome =
    Console_stop.stop ~root key ~owner ~force:f.force ~log:print_endline
  in
  print_endline
    (match outcome with
    | Console_stop.Exited -> "[Stop] stopped"
    | Console_stop.Forced -> "[Stop] stopped (forced)");
  Ok 0
