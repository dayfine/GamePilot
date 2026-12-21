(* Before an agent's run on a console touches it, gamepilot asks the
   scarce-run gate (Scarce_gate decides who asks, Scarce_verify asks) and
   stops when the gate refuses; when the gate cannot be asked the run goes on
   with one line saying so. No policy here. A person's run is not asked, and
   marks itself (SCARCE_RUN_HUMAN=1) so the runs it starts in the background
   (--detach) are a person's too. *)

(* gamepilot's exit for a refused run, as the gate's own refusal. *)
let refused_exit = 3

let way_in =
  "gamepilot: an agent starts a run on a console through the scarce-run gate: \
   sh dev/scarce/console_run.sh --kind K -- ARGS (gamepilot run), or sh \
   dev/lib/scarce-run.sh run --target T --kind K --resource R -- COMMAND"

let context () : Scarce_gate.context =
  {
    consoles = Result.value (Console_config.load ()) ~default:[];
    stdin_is_terminal = Unix.isatty Unix.stdin;
    getenv = Sys.getenv_opt;
  }

let unasked why =
  prerr_endline
    ("gamepilot: could not ask the scarce-run gate (" ^ why
   ^ "), so the run goes on unchecked");
  true

(* Whether the run may go on. The script's answer goes to stderr: gamepilot's
   stdout stays the run's. *)
let allowed ~command resource =
  match Scarce_verify.ask ~command resource with
  | Allowed -> true
  | Refused why ->
      prerr_endline why;
      prerr_endline way_in;
      false
  | Unasked why -> unasked why

let guard ?implicit_console ~command flags body =
  match Scarce_gate.decide ?implicit_console (context ()) flags with
  | Ok Not_a_console_run -> body ()
  | Ok Human ->
      Unix.putenv Scarce_gate.human_env "1";
      body ()
  | Ok (Ask resource) ->
      if allowed ~command resource then body () else Ok refused_exit
  | Error e ->
      prerr_endline ("gamepilot: refused: " ^ e);
      prerr_endline way_in;
      Ok refused_exit

(* A single plan (--plan) attaches to a running daemon: only its --console
   names a console. *)
let guard_run (args : Run_args.t) body =
  let implicit_console =
    match args.target with
    | Plan _ -> false
    | Program _ | Plan_folder _ | Sequence _ | Resume_sequence _ -> true
  in
  guard ~implicit_console ~command:"gamepilot run" args.flags body
