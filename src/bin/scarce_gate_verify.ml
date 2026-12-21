(* The runner's question to the scarce-run gate (Scarce_gate): an agent's run
   on a console goes on only inside an open gate launch (sh
   dev/lib/scarce-run.sh verify, exit 3 = refused). No policy lives here. It
   fails open: a gate that cannot be found, run or understood lets the run go
   on with one line, so a bug here never stops every run on a console. A
   person's run is not asked, and marks itself (SCARCE_RUN_HUMAN=1) so that
   its --detach child is a person's too. *)

let script = "dev/lib/scarce-run.sh"

(* gamepilot's exit for a refused run, as the gate's own refusal. *)
let refused_exit = 3
let gate_refused = 3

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

let status_text = function
  | Unix.WEXITED n -> "exit " ^ string_of_int n
  | WSIGNALED n -> "killed by signal " ^ string_of_int n
  | WSTOPPED n -> "stopped by signal " ^ string_of_int n

(* The script's stdout goes to stderr too: it prints nothing when it allows,
   and gamepilot's stdout stays the run's. *)
let verify path ~command resource =
  let argv =
    [| "sh"; path; "verify"; "--resource"; resource; "--command"; command |]
  in
  Repo_io.File_io.result (fun () ->
      let pid =
        Unix.create_process "sh" argv Unix.stdin Unix.stderr Unix.stderr
      in
      snd (Unix.waitpid [] pid))

(* Whether the run may go on. *)
let allowed ~command resource =
  match Repo_io.Repo_files.locate script with
  | None -> unasked ("no " ^ script ^ " in this folder or above it")
  | Some path -> (
      match verify path ~command resource with
      | Ok (Unix.WEXITED 0) -> true
      | Ok (WEXITED n) when n = gate_refused ->
          prerr_endline way_in;
          false
      | Ok status -> unasked (script ^ " verify: " ^ status_text status)
      | Error e -> unasked e)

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
