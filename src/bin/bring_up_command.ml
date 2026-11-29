(* gamepilot bring-up [--daemon PATH] [--serial PORT] (--capture DEVICE |
     --replay VIDEO) [--program ID | --viewport V] [--runs-dir DIR]

   The Switch's bring-up checks (docs/switch-bring-up.md) as a run of their
   own: the daemon's --board-check (the board's mode), the game resumed when
   the console was parked on HOME (Console_park_command), and --capture-check
   (one frame and where the game picture sits: the viewport of the program
   --program ID names (Program_registry), else --viewport V, else the daemon's
   default, the GBA picture; a --viewport that differs from the program's is
   an error), each run to its end, in a run folder
   (<date>-switch-bring-up-<n>, Run_record) with run.json (kind bring-up),
   both checks' output in daemon.out, the frame (frame.png, also
   $GAMEPILOT_RUNS/bring-up-frame.png), summary.txt and the RESULTS.tsv row.
   A failed capture check keeps its frame as failure.png. Without --serial the
   board check runs on the daemon's fake board; --replay in place of
   --capture checks a video's first frame: a dry run
   (run/run_checkpoints_on_switch.sh). Exit 1 when a check fails. *)

type flags = {
  daemon : string;
  serial : string option;
  frames : Daemon_process.frames option;
  program : string option;  (** a registry id: its viewport *)
  viewport : string option;  (** the daemon's --viewport (nso-gba, native) *)
  runs_dir : string;
}

let usage =
  "  gamepilot bring-up [--daemon PATH] [--serial PORT] (--capture DEVICE | \
   --replay VIDEO) [--program ID | --viewport V] [--runs-dir DIR]\n"

let rec parse f = function
  | [] -> Ok f
  | "--daemon" :: v :: rest -> parse { f with daemon = v } rest
  | "--serial" :: v :: rest -> parse { f with serial = Some v } rest
  | "--capture" :: v :: rest ->
      parse { f with frames = Some (Daemon_process.Capture v) } rest
  | "--replay" :: v :: rest ->
      parse { f with frames = Some (Daemon_process.Replay v) } rest
  | "--program" :: v :: rest -> parse { f with program = Some v } rest
  | "--viewport" :: v :: rest -> parse { f with viewport = Some v } rest
  | "--runs-dir" :: v :: rest -> parse { f with runs_dir = v } rest
  | a :: _ -> Error ("unknown argument " ^ a)

(* One check: the daemon run to its end, its output appended to [out];
   whether it exited 0. *)
let check ~daemon ~out args =
  print_endline ("[Bring-up] " ^ String.concat " " args);
  let fd =
    Unix.openfile out [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_APPEND ] 0o644
  in
  let argv = Array.of_list (daemon :: "--backend" :: "switch" :: args) in
  let status =
    match Unix.create_process daemon argv Unix.stdin fd fd with
    | pid -> snd (Unix.waitpid [] pid)
    | exception Unix.Unix_error (e, _, _) ->
        prerr_endline (daemon ^ ": " ^ Unix.error_message e);
        Unix.WEXITED 127
  in
  Unix.close fd;
  status = Unix.WEXITED 0

(* The console parked on HOME (Console_park_command) is back in the game
   before the capture check, which needs the game picture. A daemon of its
   own, its output in the run folder. It fails on the capture card's
   no-signal colour bars (Switch.No_signal), which the capture check's
   brightness test alone would pass. *)
let resume f target ~dir =
  print_endline "[Bring-up] resume the game if HOME is on screen";
  Console_park_command.with_daemon ~daemon:f.daemon ~target ~log_dir:dir
    `Resume

let ending ~board ~resumed ~capture : Run_record.ending =
  match (board, resumed, capture) with
  | true, Ok (), true -> { result = "pass"; at = ""; reason = "" }
  | false, _, _ ->
      { result = "fail"; at = "board"; reason = "the board check failed" }
  | true, Error e, _ -> { result = "fail"; at = "resume"; reason = e }
  | true, Ok (), false ->
      { result = "fail"; at = "capture"; reason = "the capture check failed" }

let summary (e : Run_record.ending) =
  if e.result = "pass" then "PASS bring-up: the board and one frame"
  else Printf.sprintf "FAIL bring-up at %s: %s (daemon.out)" e.at e.reason

let keep_frame (run : Run_record.run) ~runs_dir ~passed =
  let frame = Run_record.path run.record "frame.png" in
  if Sys.file_exists frame then (
    Run_record.copy_file ~src:frame
      ~dst:(Filename.concat runs_dir "bring-up-frame.png");
    if not passed then
      Run_record.copy_file ~src:frame
        ~dst:(Run_record.path run.record "failure.png"))

(* The capture check's --viewport: the program's, a --viewport given checked
   against it. *)
let viewport f =
  match Option.map (fun id -> (id, Program_registry.find id)) f.program with
  | Some (id, None) -> Error ("unknown program " ^ id ^ " (gamepilot programs)")
  | Some (_, p) -> Program_registry.check_viewport p f.viewport
  | None -> Ok f.viewport

(* The board, the resume and the capture, in the run's folder. *)
let checks f frames target ~viewport (run : Run_record.run) =
  let out = Run_record.path run.record "daemon.out" in
  print_endline ("[Bring-up] " ^ run.record.dir);
  let serial =
    Option.fold ~none:[] ~some:(fun s -> [ "--serial"; s ]) f.serial
  in
  let board = check ~daemon:f.daemon ~out (serial @ [ "--board-check" ]) in
  let resumed =
    if board then resume f target ~dir:run.record.dir
    else Error "not tried (the board check failed)"
  in
  let capture =
    Result.is_ok resumed
    && check ~daemon:f.daemon ~out
         (Daemon_process.frames_args frames
         @ Option.fold ~none:[] ~some:(fun v -> [ "--viewport"; v ]) viewport
         @ [ "--capture-check"; Run_record.path run.record "frame.png" ])
  in
  let e = ending ~board ~resumed ~capture in
  keep_frame run ~runs_dir:f.runs_dir ~passed:(e.result = "pass");
  print_endline ("[Bring-up] " ^ summary e);
  Run_record.finish ~runs_dir:f.runs_dir run ~summary:(summary e) e;
  if e.result = "pass" then 0 else 1

let run f frames ~viewport target =
  let info : Run_record.info =
    {
      kind = Bring_up;
      program = [];
      from_id = "";
      to_id = "";
      backend = "switch";
      options = [];
    }
  in
  Result.map
    (checks f frames target ~viewport)
    (Run_record.start ~runs_dir:f.runs_dir info ~checkpoint:"switch"
       ~mode:"bring-up")

let main args =
  let defaults =
    {
      daemon = Repo_io.Repo_files.default_daemon ();
      serial = None;
      frames = None;
      program = None;
      viewport = None;
      runs_dir = Run_record.default_runs_dir ();
    }
  in
  let ( let* ) = Result.bind in
  let* f = parse defaults args in
  let* viewport = viewport f in
  match f.frames with
  | Some frames ->
      (* The claim for all three checks: the board, the resume and the
         capture each start a daemon of their own on the console. *)
      Result.join
        (Console_hold.with_target
           (Daemon_process.Switch { serial = f.serial; frames })
           ~kind:Console_claim.Claim_record.Run
           ~id:(Console_hold.run_id "bring-up")
           ~busy:(fun e -> Ok (Console_hold.busy_exit e))
           (run f frames ~viewport))
  | None -> Error "--capture DEVICE or --replay VIDEO is required"
