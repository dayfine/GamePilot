(* gamepilot stop RUN_ID | --console ID [--force] [--owner NAME]: stops what
   holds a console (docs/design/Console-Control.md, "Stopping"), as the watch
   page's and the hub's Stop do: the claim's stop request, the daemon's Stop
   (the buttons released at once), and force if the holder has not exited
   10 s later, or at once with --force. *)

module Claim = Console_claim.Claim

let usage = "  gamepilot stop RUN_ID | --console ID [--force] [--owner NAME]\n"

type flags = { cli : Console_cli.t; run : string option; force : bool }

let rec parse f = function
  | [] -> Ok f
  | "--force" :: rest -> parse { f with force = true } rest
  | id :: rest when f.run = None && not (String.starts_with ~prefix:"-" id) ->
      parse { f with run = Some id } rest
  | args -> (
      match Console_cli.step ~console:true ~owner:true f.cli args with
      | Some (cli, rest) -> parse { f with cli } rest
      | None -> Console_cli.unknown_arg args)

(* The console's key: the one given, or the one whose claim names the run. *)
let key ~root f =
  match (f.run, f.cli.console) with
  | None, Some id -> Console_cli.console_key id
  | Some id, None ->
      Option.fold
        ~none:(Error ("no running run " ^ id ^ " (gamepilot console status)"))
        ~some:(fun (v : Claim.view) -> Ok v.key)
        (Claim.find_run ~root id)
  | _ -> Error "stop: a run ID or --console ID, not both"

let main args =
  let ( let* ) = Result.bind in
  let* f = parse { cli = Console_cli.empty; run = None; force = false } args in
  let root = Console_cli.claim_root () in
  let* key = key ~root f in
  let owner = Console_cli.resolve_owner f.cli in
  let* outcome =
    Console_stop.stop ~root key ~owner ~force:f.force ~log:print_endline
  in
  print_endline
    (match outcome with
    | Console_stop.Exited -> "[Stop] stopped"
    | Console_stop.Forced -> "[Stop] stopped (forced)");
  Ok 0
