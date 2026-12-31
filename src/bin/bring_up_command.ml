(* gamepilot bring-up [--daemon PATH] [--serial PORT] (--capture DEVICE |
     --replay VIDEO) [--program ID | --viewport V] [--runs-dir DIR]

   The Switch's bring-up checks (docs/switch-bring-up.md) as a run of their
   own, in a run folder (Run_record): the board check, the game resumed from
   HOME (Console_park_command), and the capture check (one frame, cut at the
   program's viewport). Without --serial the board is the daemon's fake one;
   --replay checks a video's first frame. Exit 1 when a check fails. *)

type flags = {
  cli : Console_cli.t;
  serial : string option;
  frames : Daemon_process.frames option;
  program : string option;  (** a registry id: its viewport *)
  viewport : string option;  (** the daemon's --viewport (nso-gba, native) *)
}

let usage =
  "  gamepilot bring-up [--daemon PATH] [--serial PORT] (--capture DEVICE | \
   --replay VIDEO) [--program ID | --viewport V] [--runs-dir DIR]\n"

let rec parse f = function
  | [] -> Ok f
  | "--serial" :: v :: rest -> parse { f with serial = Some v } rest
  | "--capture" :: v :: rest ->
      parse
        {
          f with
          frames = Some (Daemon_process.Capture { device = v; fourcc = None });
        }
        rest
  | "--replay" :: v :: rest ->
      parse { f with frames = Some (Daemon_process.Replay v) } rest
  | "--program" :: v :: rest -> parse { f with program = Some v } rest
  | "--viewport" :: v :: rest -> parse { f with viewport = Some v } rest
  | args -> (
      match Console_cli.step ~daemon:true ~runs_dir:true f.cli args with
      | Some (cli, rest) -> parse { f with cli } rest
      | None -> Console_cli.unknown_arg args)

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
let resume ~daemon target ~dir =
  print_endline "[Bring-up] resume the game if HOME is on screen";
  Console_park_command.with_daemon ~daemon ~target ~log_dir:dir `Resume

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
  let daemon = Console_cli.daemon_or_default f.cli in
  let runs_dir = Console_cli.runs_dir_or_default f.cli in
  let out = Run_record.path run.record "daemon.out" in
  print_endline ("[Bring-up] " ^ run.record.dir);
  let serial =
    Option.fold ~none:[] ~some:(fun s -> [ "--serial"; s ]) f.serial
  in
  let board = check ~daemon ~out (serial @ [ "--board-check" ]) in
  let resumed =
    if board then resume ~daemon target ~dir:run.record.dir
    else Error "not tried (the board check failed)"
  in
  let capture =
    Result.is_ok resumed
    && check ~daemon ~out
         (Daemon_process.frames_args frames
         @ Option.fold ~none:[] ~some:(fun v -> [ "--viewport"; v ]) viewport
         @ [ "--capture-check"; Run_record.path run.record "frame.png" ])
  in
  let e = ending ~board ~resumed ~capture in
  keep_frame run ~runs_dir ~passed:(e.result = "pass");
  print_endline ("[Bring-up] " ^ summary e);
  Run_record.finish ~runs_dir run ~summary:(summary e) e;
  if e.result = "pass" then 0 else 1

let run f frames ~viewport target =
  let runs_dir = Console_cli.runs_dir_or_default f.cli in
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
    (Run_record.start ~runs_dir info ~checkpoint:"switch" ~mode:"bring-up")

let main args =
  let defaults =
    {
      cli = Console_cli.empty;
      serial = None;
      frames = None;
      program = None;
      viewport = None;
    }
  in
  let ( let* ) = Result.bind in
  let* f = parse defaults args in
  let* viewport = viewport f in
  match f.frames with
  | Some frames ->
      (* Exclusive claim: --board-check and --capture-check open the raw serial
         port and capture card directly, so bring-up cannot share a session. *)
      Result.join
        (Console_hold.with_target ~attach:false
           (Daemon_process.Switch { serial = f.serial; frames })
           ~kind:Console_claim.Claim_record.Run
           ~id:(Console_hold.run_id "bring-up")
           ~busy:(fun e -> Ok (Console_hold.busy_exit e))
           (run f frames ~viewport))
  | None -> Error "--capture DEVICE or --replay VIDEO is required"
