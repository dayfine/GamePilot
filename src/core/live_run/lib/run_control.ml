type entry = {
  id : string;
  runner_pid : int;
  program : string;
  serial : string option;
  mgba_port : string option;
  daemon_pid : int option;
  watch_url : string option;
  log_dir : string option;
  status : string;
}

type registration = {
  dir : string;
  lock : Unix.file_descr;
  mutable entry : entry;
}

let current = ref None
let stopped = Atomic.make false
let id_prefix = "run-"
let id_digits = 32
let new_id () = id_prefix ^ Watch_urls.new_token ()
let root runs_dir = Filename.concat runs_dir ".control"
let directory runs_dir id = Filename.concat (root runs_dir) id
let record dir = Filename.concat dir "active.json"
let lock_file dir = Filename.concat dir "active.lock"
let marker dir = Filename.concat dir "stop"
let log_path ~runs_dir id = Filename.concat (directory runs_dir id) "runner.log"
let opt f = Option.fold ~none:`Null ~some:f
let string s = `String s
let int i = `Int i

let json e =
  `Assoc
    [
      ("runner_pid", int e.runner_pid);
      ("program", string e.program);
      ("serial", opt string e.serial);
      ("mgba_port", opt string e.mgba_port);
      ("daemon_pid", opt int e.daemon_pid);
      ("watch_url", opt string e.watch_url);
      ("log_dir", opt string e.log_dir);
    ]

let io = Repo_io.File_io.result

let write r =
  let path = record r.dir in
  let temp = path ^ ".new" in
  let ( let* ) = Result.bind in
  let* () = Repo_io.Json_file.write temp (json r.entry) in
  io (fun () -> Unix.rename temp path)

let valid id =
  String.starts_with ~prefix:id_prefix id
  && String.length id = String.length id_prefix + id_digits
  && String.for_all
       (function '0' .. '9' | 'a' .. 'f' -> true | _ -> false)
       (String.sub id (String.length id_prefix) id_digits)

let close fd = ignore (io (fun () -> Unix.close fd) : (unit, string) result)
let lock_permissions = 0o600

let open_lock path =
  let ( let* ) = Result.bind in
  let* fd =
    io (fun () ->
        Unix.openfile path
          [ Unix.O_RDWR; Unix.O_CREAT; Unix.O_CLOEXEC ]
          lock_permissions)
  in
  match io (fun () -> Unix.lockf fd Unix.F_TLOCK 1) with
  | Ok () -> Ok fd
  | Error e ->
      close fd;
      Error e

let with_serial serial body =
  let ( let* ) = Result.bind in
  match serial with
  | None -> body ()
  | Some serial ->
      let root =
        Repo_io.Repo_files.data_dir "GAMEPILOT_CONSOLE_LOCKS" "console-locks"
      in
      let* () = io (fun () -> Run_record.make_dirs root) in
      let path = Filename.concat root (Digest.to_hex (Digest.string serial)) in
      let* fd =
        Result.map_error
          (fun e -> "console " ^ serial ^ " could not be reserved: " ^ e)
          (open_lock path)
      in
      Fun.protect ~finally:(fun () -> close fd) body

let register ~runs_dir ~id ~program ~serial ~mgba_port =
  let ( let* ) = Result.bind in
  let* () = if valid id then Ok () else Error "invalid run ID" in
  let dir = directory runs_dir id in
  let* () = io (fun () -> Run_record.make_dirs dir) in
  let entry =
    {
      id;
      runner_pid = Unix.getpid ();
      program;
      serial;
      mgba_port;
      daemon_pid = None;
      watch_url = None;
      log_dir = None;
      status = "running";
    }
  in
  let* lock = open_lock (lock_file dir) in
  let r = { dir; lock; entry } in
  match write r with
  | Error e ->
      close lock;
      Error e
  | Ok () ->
      current := Some r;
      Ok ()

let remove path =
  ignore (io (fun () -> Sys.remove path) : (unit, string) result)

let finish () =
  Option.iter
    (fun r ->
      close r.lock;
      remove (marker r.dir))
    !current;
  current := None;
  Atomic.set stopped false

let request_current () = Atomic.set stopped true
let stop_path () = Option.map (fun r -> marker r.dir) !current

let keepawake_path () =
  Option.map (fun r -> Filename.concat r.dir "keepawake") !current

let requested () =
  Atomic.get stopped
  || Option.fold ~none:false ~some:Sys.file_exists (stop_path ())

let update r entry =
  r.entry <- entry;
  match write r with
  | Ok () -> ()
  | Error e -> prerr_endline ("[Run control] " ^ e)

let publish_daemon ~pid ~watch_url ~log_dir =
  let publish r =
    let entry =
      { r.entry with daemon_pid = Some pid; watch_url; log_dir = Some log_dir }
    in
    update r entry
  in
  Option.iter publish !current

let clear_daemon ~pid =
  Option.iter
    (fun r ->
      if r.entry.daemon_pid = Some pid then
        update r { r.entry with daemon_pid = None; watch_url = None })
    !current

let as_string = function `String s -> Some s | _ -> None
let as_int = function `Int i when i > 0 -> Some i | _ -> None

let decode id dir fields =
  let field get key = Option.bind (List.assoc_opt key fields) get in
  let ( let* ) = Option.bind in
  let* runner_pid = field as_int "runner_pid" in
  let* program = field as_string "program" in
  Some
    {
      id;
      runner_pid;
      program;
      serial = field as_string "serial";
      mgba_port = field as_string "mgba_port";
      daemon_pid = field as_int "daemon_pid";
      watch_url = field as_string "watch_url";
      log_dir = field as_string "log_dir";
      status = (if Sys.file_exists (marker dir) then "stopping" else "running");
    }

let read ~runs_dir id =
  if not (valid id) then None
  else
    let dir = directory runs_dir id in
    match Repo_io.Json_file.read (record dir) with
    | Ok (`Assoc fields) -> decode id dir fields
    | _ -> None

let registered ~runs_dir id =
  valid id && Sys.file_exists (record (directory runs_dir id))

let running ~runs_dir e =
  let path = lock_file (directory runs_dir e.id) in
  match io (fun () -> Unix.openfile path [ Unix.O_RDWR; Unix.O_CLOEXEC ] 0) with
  | Error _ -> false
  | Ok fd ->
      Fun.protect
        ~finally:(fun () -> close fd)
        (fun () -> Repo_io.File_io.lock_held fd)

let list ~runs_dir =
  match io (fun () -> Sys.readdir (root runs_dir)) with
  | Error _ -> []
  | Ok ids ->
      Array.to_list ids
      |> List.filter_map (read ~runs_dir)
      |> List.filter (running ~runs_dir)

let request_pending ~runs_dir id =
  if not (valid id) then Error "invalid run ID"
  else
    io (fun () ->
        let dir = directory runs_dir id in
        Run_record.make_dirs dir;
        Out_channel.with_open_bin (marker dir) ignore)

let request ~runs_dir id =
  match read ~runs_dir id with
  | Some e when running ~runs_dir e -> request_pending ~runs_dir id
  | _ -> Error ("no active run " ^ id)
