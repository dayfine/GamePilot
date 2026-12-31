let ( let* ) = Result.bind
let io = Repo_io.File_io.result
let dir_perm = 0o755
let lock_perm = 0o600
let tm_year_base = 1900

type kind = Run | Hand

type info = {
  kind : kind;
  id : string;
  owner : string;
  pid : int;
  run_folder : string option;
  since : string;
}

type handle = {
  dir : string;
  lock : Unix.file_descr;
  info : info;
  mutable released : bool;
}

type acquire_error = Busy of info | Io of string

let kind_name = function Run -> "run" | Hand -> "hand"

let kind_of_name = function
  | "run" -> Ok Run
  | "hand" -> Ok Hand
  | other -> Error ("unknown slot kind: " ^ other)

let dir ~root key = Filename.concat root key
let slot_file d = Filename.concat d "slot.json"
let lock_file d = Filename.concat d "slot.lock"
let stop_file d = Filename.concat d "slot.stop"

(* Slots this process holds. On POSIX, closing any descriptor of a locked file
   drops the process's lock on it, so a holder never re-opens its own lock
   file: reads and re-acquisition checks come from here. *)
let held_here : (string, handle) Hashtbl.t = Hashtbl.create 1

let now_iso () =
  let t = Unix.gmtime (Unix.gettimeofday ()) in
  Printf.sprintf "%04d-%02d-%02dT%02d:%02d:%02dZ" (t.tm_year + tm_year_base)
    (t.tm_mon + 1) t.tm_mday t.tm_hour t.tm_min t.tm_sec

let info_json (i : info) =
  `Assoc
    [
      ("kind", `String (kind_name i.kind));
      ("id", `String i.id);
      ("owner", `String i.owner);
      ("pid", `Int i.pid);
      ( "run_folder",
        Option.fold ~none:`Null ~some:(fun p -> `String p) i.run_folder );
      ("since", `String i.since);
    ]

let field fields key =
  Option.to_result ~none:("missing " ^ key) (List.assoc_opt key fields)

let string_field fields key =
  match field fields key with
  | Ok (`String s) -> Ok s
  | Ok _ -> Error (key ^ ": expected a string")
  | Error e -> Error e

let int_field fields key =
  match field fields key with
  | Ok (`Int n) -> Ok n
  | Ok _ -> Error (key ^ ": expected an integer")
  | Error e -> Error e

let optional_string_field fields key =
  match List.assoc_opt key fields with
  | None | Some `Null -> Ok None
  | Some (`String s) -> Ok (Some s)
  | Some _ -> Error (key ^ ": expected a string or null")

let info_of_json = function
  | `Assoc f ->
      let* kind = Result.bind (string_field f "kind") kind_of_name in
      let* id = string_field f "id" in
      let* owner = string_field f "owner" in
      let* pid = int_field f "pid" in
      let* run_folder = optional_string_field f "run_folder" in
      let* since = string_field f "since" in
      Ok { kind; id; owner; pid; run_folder; since }
  | _ -> Error "slot: expected an object"

let rec make_dirs path =
  if Sys.file_exists path then Ok ()
  else
    let* () = make_dirs (Filename.dirname path) in
    io (fun () -> if not (Sys.file_exists path) then Sys.mkdir path dir_perm)

let remove_quiet path =
  if Sys.file_exists path then ignore (io (fun () -> Sys.remove path))

let write_slot d info =
  let path = slot_file d in
  let temp = path ^ ".new" in
  let* () = Repo_io.Json_file.write temp (info_json info) in
  match io (fun () -> Unix.rename temp path) with
  | Ok () -> Ok ()
  | Error e ->
      remove_quiet temp;
      Error e

let read_slot d =
  Result.bind (Repo_io.Json_file.read (slot_file d)) info_of_json

let open_lock d =
  io (fun () ->
      Unix.openfile (lock_file d)
        [ Unix.O_RDWR; Unix.O_CREAT; Unix.O_CLOEXEC ]
        lock_perm)

let close_unlocked fd =
  ignore (io (fun () -> Unix.lockf fd Unix.F_ULOCK 1));
  ignore (io (fun () -> Unix.close fd))

let unread_busy_msg key e =
  Printf.sprintf
    "console %s slot is held by another process (metadata unread: %s)" key e

let busy_error key d =
  match read_slot d with
  | Ok holder -> Error (Busy holder)
  | Error e -> Error (Io (unread_busy_msg key e))

let lock_or_busy key d fd =
  match io (fun () -> Unix.lockf fd Unix.F_TLOCK 1) with
  | Ok () -> Ok ()
  | Error _ ->
      ignore (io (fun () -> Unix.close fd));
      busy_error key d

let start_holding d fd info =
  remove_quiet (stop_file d);
  match write_slot d info with
  | Error e ->
      close_unlocked fd;
      Error (Io e)
  | Ok () ->
      let handle = { dir = d; lock = fd; info; released = false } in
      Hashtbl.replace held_here d handle;
      Ok handle

let io_err r = Result.map_error (fun e -> Io e) r

let new_info ~run_folder ~kind ~id ~owner =
  { kind; id; owner; pid = Unix.getpid (); run_folder; since = now_iso () }

let acquire_free ~run_folder ~key d ~kind ~id ~owner =
  let* () = io_err (make_dirs d) in
  let* fd = io_err (open_lock d) in
  let* () = lock_or_busy key d fd in
  start_holding d fd (new_info ~run_folder ~kind ~id ~owner)

let acquire ?run_folder ~root key ~kind ~id ~owner () =
  let* key = io_err (Console_claim.Claim.key_of_console key) in
  let d = dir ~root key in
  match Hashtbl.find_opt held_here d with
  | Some h -> Error (Busy h.info)
  | None -> acquire_free ~run_folder ~key d ~kind ~id ~owner

let info (h : handle) = h.info
let key (h : handle) = Filename.basename h.dir
let root (h : handle) = Filename.dirname h.dir

let release (h : handle) =
  if not h.released then (
    h.released <- true;
    remove_quiet (slot_file h.dir);
    remove_quiet (stop_file h.dir);
    close_unlocked h.lock;
    Hashtbl.remove held_here h.dir)

let with_slot ?run_folder ~root key ~kind ~id ~owner body =
  let* h = acquire ?run_folder ~root key ~kind ~id ~owner () in
  Ok (Fun.protect ~finally:(fun () -> release h) (fun () -> body h))

let lock_held d =
  match
    io (fun () -> Unix.openfile (lock_file d) [ Unix.O_RDWR; Unix.O_CLOEXEC ] 0)
  with
  | Error _ -> false
  | Ok fd ->
      let free = io (fun () -> Unix.lockf fd Unix.F_TEST 1) in
      ignore (io (fun () -> Unix.close fd));
      Result.is_error free

let read ~root key =
  let d = dir ~root key in
  match Hashtbl.find_opt held_here d with
  | Some h -> Some h.info
  | None when lock_held d -> Result.to_option (read_slot d)
  | None -> None

let read_entry ~root key = Option.map (fun info -> (key, info)) (read ~root key)

let list ~root =
  match io (fun () -> Sys.readdir root) with
  | Error _ -> []
  | Ok keys ->
      Array.to_list keys |> List.sort String.compare
      |> List.filter_map (read_entry ~root)

let find_run ~root id =
  List.find_map
    (fun (key, info) ->
      if info.kind = Run && info.id = id then Some (key, info) else None)
    (list ~root)

let write_stop d owner =
  io (fun () ->
      Out_channel.with_open_bin (stop_file d) (fun oc -> output_string oc owner))

let request_stop ~root key ~owner =
  match read ~root key with
  | None -> Error ("console " ^ key ^ " has no active slot")
  | Some info ->
      let* () = write_stop (dir ~root key) owner in
      Ok info

let stop_requested ~root key = Sys.file_exists (stop_file (dir ~root key))

let stop_owner ~root key =
  match Repo_io.File_io.read (stop_file (dir ~root key)) with
  | Ok owner -> Some (String.trim owner)
  | Error _ -> None

let clear_stop ~root key =
  let path = stop_file (dir ~root key) in
  if Sys.file_exists path then io (fun () -> Sys.remove path) else Ok ()
