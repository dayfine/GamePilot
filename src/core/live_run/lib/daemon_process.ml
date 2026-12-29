(* The daemon for one checkpoint run: started with its wire log in the run's
   folder, stopped (SIGTERM, which it handles by closing cleanly) after the
   run. One daemon per run gives each run its own wire log, which
   [gamepilot replay checkpoint] replays as it is. Port 0 lets the daemon pick
   a free one; [t] has the ports it bound, read from its output. *)

type t = {
  pid : int;
  out_file : string;
  port : int;  (** the program's, as bound *)
  watch_port : int option;  (** the watch page's, as bound *)
  claim : Console_claim.Claim.held option;
}

(** Where the Switch's frames come from: the capture card, or a recorded video
    (a dry run). *)
type frames = Capture of string | Replay of string

(** What the daemon drives: mGBA through its bridge, or the Switch through the
    controller board's serial port and the capture card (names as
    [gamepilot switch-devices] prints them). With no serial port the daemon
    sends the presses to its fake board: a dry run. *)
type backend =
  | Mgba of { port : int }
  | Switch of { serial : string option; frames : frames }

type target = { backend : backend; held : Console_claim.Claim.held option }

let claimed held backend = { backend; held = Some held }
let dry_run frames = { backend = Switch { serial = None; frames }; held = None }
let target_backend t = t.backend
let target_claim t = t.held

let stop_asked t =
  Option.fold ~none:false ~some:Console_claim.Claim.stop_requested t.held

(* rw-r--r--: the daemon's output file. *)
let out_perm = 0o644

let frames_args = function
  | Capture device -> [ "--capture"; device ]
  | Replay video -> [ "--replay"; video ]

(* The Switch daemon's --viewport, when there is one; mGBA's frame is the
   picture. *)
let viewport_args backend viewport =
  match (backend, viewport) with
  | Switch _, Some v -> [ "--viewport"; v ]
  | Switch _, None | Mgba _, _ -> []

let backend_args = function
  | Mgba { port } -> [ "--backend"; "mgba"; "--mgba-port"; string_of_int port ]
  | Switch { serial; frames } ->
      [ "--backend"; "switch" ]
      @ Option.fold ~none:[] ~some:(fun s -> [ "--serial"; s ]) serial
      @ frames_args frames

type watch = {
  listen : string;
      (** The address it binds: [127.0.0.1] unless the user opened it to the
          LAN. *)
  port : int;  (** 0: any free port. *)
  token : string;  (** Stop's (Watch_urls.new_token), the same for a series. *)
  registry : string;  (** The watch registry folder ($GAMEPILOT_RUNS/.watch). *)
}

let flag_pairs pairs = List.concat_map (fun (name, v) -> [ name; v ]) pairs

let page_flags ~checkpoint w =
  [
    ("--watch-port", string_of_int w.port);
    ("--listen", w.listen);
    ("--watch-token", w.token);
    ("--registry", w.registry);
    ("--checkpoint", checkpoint);
  ]

let watch_args ~checkpoint watch =
  Option.fold ~none:[]
    ~some:(fun w -> flag_pairs (page_flags ~checkpoint w))
    watch

(* The daemon ends itself once this process does (Console-Watch-Session.md,
   "Orphans and crashes"). *)
let holder_args () = [ "--holder-pid"; string_of_int (Unix.getpid ()) ]

(* PaddleOCR's model for Chinese, Japanese and English. *)
let packaged_ocr_model = "third_party/Packages/Resources/PaddleOCR/chinese"

let ocr_args () =
  let folder =
    match Sys.getenv_opt "GAMEPILOT_OCR_MODEL" with
    | Some dir when dir <> "" -> Some dir
    | _ -> Repo_io.Repo_files.locate packaged_ocr_model
  in
  Option.fold ~none:[] ~some:(fun dir -> [ "--ocr-model"; dir ]) folder

let ready_line = "daemon: listening on"
let bind_line = "daemon: cannot bind "
let watch_line = "daemon: watch page on http://"
let ready_timeout_s = 15.
let poll_interval_s = 0.1

let file_text path =
  match In_channel.with_open_bin path In_channel.input_all with
  | text -> text
  | exception Sys_error _ -> ""

let is_digit c = c >= '0' && c <= '9'

(* The port after the last ':' on [prefix]'s line: "...127.0.0.1:47950". *)
let port_after text prefix =
  let ( let* ) = Option.bind in
  let* i = Strings.Find.substring text prefix in
  let line_end =
    Option.value
      (String.index_from_opt text i '\n')
      ~default:(String.length text)
  in
  let line = String.sub text i (line_end - i) in
  let* colon = String.rindex_opt line ':' in
  let rest = String.sub line (colon + 1) (String.length line - colon - 1) in
  int_of_string_opt
    (String.of_seq (Seq.take_while is_digit (String.to_seq rest)))

let exited pid =
  match Unix.waitpid [ Unix.WNOHANG ] pid with
  | 0, _ -> false
  | _ -> true
  | exception Unix.Unix_error (Unix.ECHILD, _, _) -> true

(* "daemon: cannot bind 127.0.0.1:47900": who has that port. *)
let port_holder out =
  match Option.bind (port_after out bind_line) Open_files.on_port with
  | Some o ->
      Printf.sprintf " (that port is held by %s, PID %d)" o.command o.pid
  | None -> ""

(* Waits for the daemon's "listening" line in its output file. *)
let rec wait_ready t deadline =
  let out = file_text t.out_file in
  if Strings.Contains.substring out ready_line then
    match port_after out ready_line with
    | Some port -> Ok { t with port; watch_port = port_after out watch_line }
    | None -> Error ("the daemon gave no port: " ^ String.trim out)
  else if exited t.pid then
    Error ("the daemon exited: " ^ String.trim out ^ port_holder out)
  else if Unix.gettimeofday () > deadline then
    Error "the daemon did not start listening in 15 s"
  else (
    Unix.sleepf poll_interval_s;
    wait_ready t deadline)

(* The claim says which daemon the holder runs now, so a Stop from anywhere
   can reach it. *)
let record_daemon ?watch t =
  let daemon : Console_claim.Claim_record.daemon =
    {
      pid = t.pid;
      port = t.port;
      watch_port = t.watch_port;
      watch_token = Option.map (fun w -> w.token) watch;
      log_dir = Filename.dirname t.out_file;
    }
  in
  match t.claim with
  | None -> Ok t
  | Some held ->
      Result.map
        (fun () -> t)
        (Console_claim.Claim.set_daemon held (Some daemon))

let rec exits_by pid deadline =
  if exited pid then true
  else if Unix.gettimeofday () > deadline then false
  else (
    Unix.sleepf poll_interval_s;
    exits_by pid deadline)

(* How long a daemon has after SIGTERM before SIGKILL. *)
let kill_after_s = 5.

(* SIGTERM, then SIGKILL if it is still running [kill_after_s] later; nothing
   to a daemon already reaped, whose pid may belong to another process now. *)
let terminate pid =
  let signal s = try Unix.kill pid s with Unix.Unix_error _ -> () in
  if not (exited pid) then (
    signal Sys.sigterm;
    if not (exits_by pid (Unix.gettimeofday () +. kill_after_s)) then (
      signal Sys.sigkill;
      ignore (exits_by pid (Unix.gettimeofday () +. kill_after_s))))

(* The keep-awake toggle in force on the console, if any, outlives one
   daemon: the new one is told it at once (Console-Control.md, "Keep-awake"). *)
let report_told = function
  | Keepawake_control.No_daemon -> ()
  | told ->
      prerr_endline
        ("[Console] keep-awake toggle: " ^ Keepawake_control.describe_told told)

let tell_keepawake (t : t) =
  Option.iter
    (fun held ->
      report_told (Keepawake_control.tell_new_daemon held ~port:t.port))
    t.claim;
  t

(* A daemon that started but is not usable (no port, or not in the claim) is
   ended, so it never drives the board with no holder knowing. *)
let ended_unusable pid e =
  terminate pid;
  e

(* A session's own folder under [log_dir]: the daemon's run folder is its
   output file's folder, so two sessions sharing one folder would share one
   watch log and frames, and the hub would show one console's screen for
   both. *)
let session_folder ~log_dir name =
  let dir = Filename.concat log_dir ("gamepilot-" ^ name) in
  Run_record.make_dirs dir;
  dir

(* The run folder always: the daemon keeps the run's notes there and, when
   recording, its frames (Watch-Page.md, Past runs). [flags] are the user's
   --record, --no-record and --keepawake, as given. *)
let start ?watch ?(flags = []) ~daemon ~target ~port ~wire_log ~out_file
    ~checkpoint () =
  let args =
    Array.of_list
      ((daemon :: backend_args target.backend)
      @ [ "--port"; string_of_int port; "--log"; wire_log ]
      @ [ "--run-folder"; Filename.dirname out_file ]
      @ watch_args ~checkpoint watch
      @ holder_args () @ ocr_args () @ flags)
  in
  let out =
    Unix.openfile out_file
      [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC ]
      out_perm
  in
  match Unix.create_process daemon args Unix.stdin out out with
  | pid ->
      Unix.close out;
      Result.bind
        (wait_ready
           { pid; out_file; port; watch_port = None; claim = target.held }
           (Unix.gettimeofday () +. ready_timeout_s))
        (record_daemon ?watch)
      |> Result.map tell_keepawake
      |> Result.map_error (ended_unusable pid)
  | exception Unix.Unix_error (e, _, _) ->
      Unix.close out;
      Error (daemon ^ ": " ^ Unix.error_message e)

let shutdown_wait_s = 5.

(* The shutdown method (v1.23) on a connection of its own: the daemon
   releases every button and ends, on Windows too, where SIGTERM is a hard
   kill. Its reply is not waited for: the exit is. *)
let ask_shutdown (t : t) =
  let line =
    Wire.string_of_message (Request { id = 1; call = Shutdown }) ^ "\n"
  in
  match Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 with
  | exception Unix.Unix_error _ -> ()
  | fd ->
      (try
         Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, t.port));
         ignore (Unix.write_substring fd line 0 (String.length line))
       with Unix.Unix_error _ -> ());
      Unix.close fd

let stop t =
  ask_shutdown t;
  if not (exits_by t.pid (Unix.gettimeofday () +. shutdown_wait_s)) then
    terminate t.pid;
  Option.iter
    (fun held -> ignore (Console_claim.Claim.set_daemon held None))
    t.claim

let sleep_quietly s =
  try Unix.sleepf s with Unix.Unix_error (Unix.EINTR, _, _) -> ()

let wait ?(until = fun () -> false) t =
  let running = ref true in
  let on_sig _ = running := false in
  let prev_int = Sys.signal Sys.sigint (Sys.Signal_handle on_sig) in
  let prev_term =
    if Sys.win32 then Sys.Signal_default
    else Sys.signal Sys.sigterm (Sys.Signal_handle on_sig)
  in
  let restore () =
    Sys.set_signal Sys.sigint prev_int;
    if not Sys.win32 then Sys.set_signal Sys.sigterm prev_term
  in
  Fun.protect ~finally:restore (fun () ->
      while !running && (not (exited t.pid)) && not (until ()) do
        sleep_quietly poll_interval_s
      done;
      if not (exited t.pid) then stop t)
