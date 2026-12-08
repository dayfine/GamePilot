(* gamepilot console off|on|reserve|release --console ID [--note TEXT]
   [--for OWNER] [--owner NAME]: takes a console out (Off) or lends it to one
   owner (docs/design/Console-Control.md, "Sessions and manual work",
   "Reservations"). Off refuses every run and ctl until on again; a
   reservation refuses anyone but its owner unless they pass --override. *)

module Access = Console_claim.Console_access

let usage =
  "  gamepilot console off --console ID [--note TEXT] [--owner NAME]\n\
  \  gamepilot console on --console ID [--owner NAME]\n\
  \  gamepilot console reserve --console ID --for OWNER [--note TEXT] [--owner \
   NAME]\n\
  \  gamepilot console release --console ID [--owner NAME]\n\
  \  (--override on run or ctl uses a console reserved for someone else)\n"

type flags = { cli : Console_cli.t; note : string; for_owner : string option }

let rec parse f = function
  | [] -> Ok f
  | "--note" :: v :: rest -> parse { f with note = v } rest
  | "--for" :: v :: rest -> parse { f with for_owner = Some v } rest
  | args -> (
      match Console_cli.step ~console:true ~owner:true f.cli args with
      | Some (cli, rest) -> parse { f with cli } rest
      | None -> Console_cli.unknown_arg args)

let act ~root key ~owner f = function
  | "off" -> Access.turn_off ~root key ~owner ~note:f.note
  | "on" -> Access.turn_on ~root key ~owner
  | "release" -> Access.end_reservation ~root key ~owner
  | _ -> (
      match f.for_owner with
      | Some for_owner ->
          Access.reserve ~root key ~for_owner ~owner ~note:f.note
      | None -> Error "reserve: --for OWNER is required")

let done_text key = function
  | "off" -> "console " ^ key ^ " is off"
  | "on" -> "console " ^ key ^ " is on"
  | "release" -> "console " ^ key ^ "'s reservation ended"
  | _ -> "console " ^ key ^ " is reserved"

let main action args =
  let ( let* ) = Result.bind in
  let* f =
    parse { cli = Console_cli.empty; note = ""; for_owner = None } args
  in
  let* key, owner = Console_cli.require_console_owner ~cmd:action f.cli in
  let* () = act ~root:(Console_cli.claim_root ()) key ~owner f action in
  print_endline (done_text key action);
  Ok 0
