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

type flags = {
  console : string option;
  note : string;
  for_owner : string option;
  owner : string option;
}

let rec parse f = function
  | [] -> Ok f
  | "--console" :: v :: rest -> parse { f with console = Some v } rest
  | "--note" :: v :: rest -> parse { f with note = v } rest
  | "--for" :: v :: rest -> parse { f with for_owner = Some v } rest
  | "--owner" :: v :: rest -> parse { f with owner = Some v } rest
  | a :: _ -> Error ("unknown argument " ^ a)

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
    parse { console = None; note = ""; for_owner = None; owner = None } args
  in
  let* id =
    Option.to_result ~none:(action ^ ": --console ID is required") f.console
  in
  let* key = Console_claim.Claim.key_of_console id in
  let owner = Console_claim.Owner.current ?flag:f.owner () in
  let* () =
    act ~root:(Console_claim.Claim.default_root ()) key ~owner f action
  in
  print_endline (done_text key action);
  Ok 0
