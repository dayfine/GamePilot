(* The Pokémon grid rules' own flags: gamepilot run --plan's, which a series'
   runs share, and the series' --make-room; parsed through
   Run_flags' game hooks. *)

type checkpoint_flags = {
  state : string option;
  port : int;
  log_file : string option;
  party : string;
  center : string option;
  walk : bool;
  end_check_only : bool;
  grind_cap : int option;
}

let checkpoint_defaults =
  {
    state = None;
    port = Live.default_port;
    log_file = None;
    party = "";
    center = None;
    walk = false;
    end_check_only = false;
    grind_cap = None;
  }

type series = {
  common : checkpoint_flags;
  make_room : string option;
  full_party_read : bool;
}

type flags = series Run_flags.flags

let common_flag f c = { f with common = c f.common }

let switch f = function
  | "--walk" -> Some (common_flag f (fun c -> { c with walk = true }))
  | "--full-party-read" -> Some { f with full_party_read = true }
  | "--end-check-only" ->
      Some (common_flag f (fun c -> { c with end_check_only = true }))
  | _ -> None

let valued f name v : series Run_flags.valued_flag =
  match name with
  | "--party" -> Parsed (common_flag f (fun c -> { c with party = v }))
  | "--grind-battles" -> (
      match int_of_string_opt v with
      | Some n when n > 0 ->
          Parsed (common_flag f (fun c -> { c with grind_cap = Some n }))
      | _ -> Bad_value ("bad --grind-battles " ^ v))
  | "--make-room" -> Parsed { f with make_room = Some v }
  | "--center" -> Parsed (common_flag f (fun c -> { c with center = Some v }))
  | _ -> Not_game_flag

let series : series Run_flags.game_flags =
  {
    game_defaults =
      {
        common = { checkpoint_defaults with port = 0 };
        make_room = None;
        full_party_read = false;
      };
    game_switch = switch;
    game_valued = valued;
  }

let defaults = Run_flags.defaults series
let parse = Run_flags.parse series

let usage =
  "  gamepilot run PROGRAM|DIR/PLANS --from ID --to ID --mode \
   testing|verification\n\
  \      [--runs N] [--states DIR] [--runs-dir DIR] [--daemon PATH]\n\
  \      [--mgba-port N] [--port N] [--party SPECIES,...] [--center TOWN] \
   [--walk]\n\
  \      [--end-check-only] [--grind-battles N] [--max-rounds N]\n\
  \      [--watch|--no-watch]   (on by default for a live Switch run)\n\
  \      [--detach]   (in the background: prints its run ID and how to stop it)\n\
  \      [--watch-port N] [--listen ADDR]\n\
  \      [--backend mgba|switch --serial PORT --capture DEVICE]\n\
  \      [--replay VIDEO]\n\
  \      [--save-after-pass|--no-save-after-pass]   (save in the game after a \
   pass; on by default, mGBA and Switch)\n\
  \      [--close-game]   (Switch: return to HOME and close the game after a \
   pass)\n\
  \      [--keep-session]   (Switch: do not restart a stale watch session)\n\
  \      [--record|--no-record] [--record-every-ms MS] [--record-width W]\n\
  \      [--keepawake SECONDS] [--speed S] [--make-room MAP]\n\
  \      [--full-party-read]   (read every party member, not the console \
   save's kept party)\n\
  \      [--viewport nso-gba|native|x,y,w,h]   (Switch: where the game picture \
   sits; the program's by default)\n\
  \      [--from-event ID|N [--to-event ID|N]]   (mGBA, testing, one checkpoint)\n\
  \      [--options KEY=VALUE]...   (the program's own choices, one pair each; \
   gamepilot programs lists its keys)\n\
  \  gamepilot run PROGRAM|DIR/PLANS --preflight --from ID [--backend ...]\n\
  \      (a plan folder is a path with a /, or --plan-dir DIR; a bare name is \
   a program id)\n"
