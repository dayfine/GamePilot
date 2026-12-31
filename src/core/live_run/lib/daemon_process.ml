(* The daemon for one checkpoint run: started with its wire log in the run's
   folder, stopped after the run; see daemon_process.mli. *)

type t = {
  pid : int;
  out_file : string;
  port : int;
  watch_port : int option;
  claim : Console_claim.Claim.held option;
}

type frames =
  | Capture of { device : string; fourcc : string option }
  | Replay of string

type backend =
  | Mgba of { port : int }
  | Switch of { serial : string option; frames : frames }

type attached = {
  slot : Run_slot.handle;
  port : int;
  watch_port : int option;
  watch_token : string option;
}

type hold = Claim of Console_claim.Claim.held | Session of attached | No_hold
type target = { backend : backend; hold : hold }

let claimed held backend = { backend; hold = Claim held }
let attached session backend = { backend; hold = Session session }

let dry_run frames =
  { backend = Switch { serial = None; frames }; hold = No_hold }

let target_backend t = t.backend
let target_claim t = match t.hold with Claim h -> Some h | _ -> None
let target_session t = match t.hold with Session s -> Some s | _ -> None
let slot_op f s = f ~root:(Run_slot.root s.slot) (Run_slot.key s.slot)

let stop_asked t =
  match t.hold with
  | Claim held -> Console_claim.Claim.stop_requested held
  | Session s -> slot_op Run_slot.stop_requested s
  | No_hold -> false

let ask_stop t ~owner =
  match t.hold with
  | Claim held -> Console_claim.Claim.ask_stop held ~owner
  | Session s -> ignore (slot_op (Run_slot.request_stop ~owner) s)
  | No_hold -> ()

(* rw-r--r--: the daemon's output file. *)
let out_perm = 0o644

let frames_args = function
  | Capture { device; fourcc = None } -> [ "--capture"; device ]
  | Capture { device; fourcc = Some f } ->
      [ "--capture"; device; "--capture-fourcc"; f ]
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

type watch = { listen : string; port : int; token : string; registry : string }

let page_flags ~checkpoint w =
  List.concat_map
    (fun (k, v) -> [ k; v ])
    [
      ("--watch-port", string_of_int w.port);
      ("--listen", w.listen);
      ("--watch-token", w.token);
      ("--registry", w.registry);
      ("--checkpoint", checkpoint);
    ]

let watch_args ~checkpoint = Option.fold ~none:[] ~some:(page_flags ~checkpoint)

(* The daemon ends itself once this process does (Console-Watch-Session.md,
   "Orphans and crashes"). *)
let holder_args () = [ "--holder-pid"; string_of_int (Unix.getpid ()) ]

let ocr_args () =
  match Sys.getenv_opt "GAMEPILOT_OCR_MODEL" with
  | Some dir when dir <> "" -> [ "--ocr-model"; dir ]
  | Some _ | None -> []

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
let record_daemon ?watch ~daemon_mtime t =
  let daemon : Console_claim.Claim_record.daemon =
    {
      pid = t.pid;
      port = t.port;
      watch_port = t.watch_port;
      watch_token = Option.map (fun w -> w.token) watch;
      log_dir = Filename.dirname t.out_file;
      daemon_mtime;
    }
  in
  match t.claim with
  | None -> Ok t
  | Some held ->
      Result.map (Fun.const t)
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
  let tell h = report_told (Keepawake_control.tell_new_daemon h ~port:t.port) in
  Option.iter tell t.claim;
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

let await_started ?watch ~daemon_mtime ~target ~port ~out_file pid =
  let claim = target_claim target in
  let init = { pid; out_file; port; watch_port = None; claim } in
  Result.bind
    (wait_ready init (Unix.gettimeofday () +. ready_timeout_s))
    (record_daemon ?watch ~daemon_mtime)
  |> Result.map tell_keepawake
  |> Result.map_error (ended_unusable pid)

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
  let daemon_mtime = Stale_session.file_mtime daemon in
  let flags = [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC ] in
  let out = Unix.openfile out_file flags out_perm in
  match Unix.create_process daemon args Unix.stdin out out with
  | pid ->
      Unix.close out;
      await_started ?watch ~daemon_mtime ~target ~port ~out_file pid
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
  Option.iter (fun h -> ignore (Console_claim.Claim.set_daemon h None)) t.claim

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
