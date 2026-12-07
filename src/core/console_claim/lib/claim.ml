module R = Claim_record

let ( let* ) = Result.bind
let io = Repo_io.File_io.result
let ms_per_s = 1000.
let now_ms () = int_of_float (Unix.gettimeofday () *. ms_per_s)
let serial_digits = 12
let dir_perm = 0o755
let file_perm = 0o644
let lock_perm = 0o600

let key_of_console id =
  if id = "" || String.contains id '/' || String.contains id '\\' then
    Error ("not a console ID: " ^ id)
  else Ok id

let key_of_serial serial =
  "serial-" ^ String.sub (Digest.to_hex (Digest.string serial)) 0 serial_digits

let default_root () =
  Filename.concat
    (Repo_io.Repo_files.data_dir "GAMEPILOT_RUNS" "runs")
    ".consoles"

let dir ~root key = Filename.concat root key
let claim_file d = Filename.concat d "claim.json"
let lock_file d = Filename.concat d "claim.lock"
let history_file d = Filename.concat d "history.jsonl"
let stop_file d = Filename.concat d "stop"

type held = {
  dir : string;
  lock : Unix.file_descr;
  mutable holder : R.holder;
  left_behind : R.holder option;
}

type view = { key : string; holder : R.holder; stop_asked_by : string option }
type state = Free | Held of view | Held_unread of string

(* The claims this process holds. On POSIX, closing any descriptor of a locked
   file drops the process's lock on it, so a holder never opens its own lock
   file again: reads of these come from here. *)
let held_here : (string, held) Hashtbl.t = Hashtbl.create 1

let rec make_dirs path =
  if Sys.file_exists path then Ok ()
  else
    let* () = make_dirs (Filename.dirname path) in
    io (fun () -> if not (Sys.file_exists path) then Sys.mkdir path dir_perm)

let write_claim d holder =
  let path = claim_file d in
  let temp = path ^ ".new" in
  let* () = Repo_io.Json_file.write temp (R.holder_json holder) in
  io (fun () -> Unix.rename temp path)

let read_claim d =
  Result.bind (Repo_io.Json_file.read (claim_file d)) R.holder_of_json

let append_history d event =
  let line = Yojson.Safe.to_string (R.line_json { t_ms = now_ms (); event }) in
  let flags = [ Open_append; Open_creat; Open_binary; Open_wronly ] in
  io (fun () ->
      Out_channel.with_open_gen flags file_perm (history_file d) (fun oc ->
          output_string oc (line ^ "\n")))

let remove path =
  if Sys.file_exists path then ignore (io (fun () -> Sys.remove path))

let held_by_message key d =
  match read_claim d with
  | Ok (h : R.holder) ->
      Printf.sprintf "console %s is held by %s %s (owner %s, PID %d)" key
        (R.kind_name h.kind) h.id h.owner h.pid
  | Error _ -> Printf.sprintf "console %s is held by another process" key

let lock_or_explain key d fd =
  match io (fun () -> Unix.lockf fd Unix.F_TLOCK 1) with
  | Ok () -> Ok ()
  | Error _ ->
      ignore (io (fun () -> Unix.close fd));
      Error (held_by_message key d)

(* A claim.json still there when the lock was free: its holder died without
   releasing (release removes it). *)
let start_holding d fd holder =
  remove (stop_file d);
  let left_behind = Result.to_option (read_claim d) in
  let* () = write_claim d holder in
  let* () = append_history d (R.Taken holder) in
  let held = { dir = d; lock = fd; holder; left_behind } in
  Hashtbl.replace held_here d held;
  Ok held

let open_lock d =
  io (fun () ->
      Unix.openfile (lock_file d)
        [ Unix.O_RDWR; Unix.O_CREAT; Unix.O_CLOEXEC ]
        lock_perm)

let already_here key (h : held) =
  Error
    (Printf.sprintf "console %s is already held by this process (%s)" key
       h.holder.id)

let new_holder ~kind ~id ~owner ~args : R.holder =
  {
    kind;
    id;
    owner;
    pid = Unix.getpid ();
    since_ms = now_ms ();
    daemon = None;
    args;
  }

let take_free ~key d holder =
  let* () = make_dirs d in
  let* fd = open_lock d in
  let* () = lock_or_explain key d fd in
  start_holding d fd holder

let take ?(args = []) ~root key ~kind ~id ~owner =
  let d = dir ~root key in
  match Hashtbl.find_opt held_here d with
  | Some h -> already_here key h
  | None -> take_free ~key d (new_holder ~kind ~id ~owner ~args)

let holder (h : held) = h.holder
let left_behind (h : held) = h.left_behind
let held_key (h : held) = Filename.basename h.dir
let held_root (h : held) = Filename.dirname h.dir

let set_daemon (h : held) daemon =
  h.holder <- { h.holder with daemon };
  write_claim h.dir h.holder

let stop_requested (h : held) = Sys.file_exists (stop_file h.dir)

let release (h : held) =
  ignore (append_history h.dir (R.Released h.holder));
  remove (claim_file h.dir);
  remove (stop_file h.dir);
  ignore (io (fun () -> Unix.lockf h.lock Unix.F_ULOCK 1));
  ignore (io (fun () -> Unix.close h.lock));
  Hashtbl.remove held_here h.dir

let stop_owner d =
  match
    io (fun () -> In_channel.with_open_bin (stop_file d) In_channel.input_all)
  with
  | Ok owner -> Some (String.trim owner)
  | Error _ -> None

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
  let view holder = Held { key; holder; stop_asked_by = stop_owner d } in
  match Hashtbl.find_opt held_here d with
  | Some h -> view h.holder
  | None when lock_held d -> (
      match read_claim d with
      | Ok holder -> view holder
      | Error e -> Held_unread e)
  | None -> Free

let list ~root =
  match io (fun () -> Sys.readdir root) with
  | Error _ -> []
  | Ok keys ->
      Array.to_list keys |> List.sort compare
      |> List.map (fun key -> (key, read ~root key))
      |> List.filter (fun (_, s) -> s <> Free)

let find_run ~root id =
  List.find_map
    (function
      | _, Held v when v.holder.R.kind = R.Run && v.holder.id = id -> Some v
      | _ -> None)
    (list ~root)

let write_stop d owner =
  io (fun () ->
      Out_channel.with_open_bin (stop_file d) (fun oc -> output_string oc owner))

let request_stop ~root key ~owner =
  let* v =
    match read ~root key with
    | Held v -> Ok v
    | Free -> Error ("console " ^ key ^ " is free")
    | Held_unread e ->
        Error ("console " ^ key ^ " is held, its claim unread: " ^ e)
  in
  let d = dir ~root key in
  let* () = write_stop d owner in
  let* () = append_history d (R.Stop_asked { id = v.holder.id; owner }) in
  Ok v.holder

let ask_stop (h : held) ~owner =
  if not (stop_requested h) then (
    ignore (write_stop h.dir owner);
    ignore (append_history h.dir (R.Stop_asked { id = h.holder.id; owner })))

let record ~root key event =
  let d = dir ~root key in
  let* () = make_dirs d in
  append_history d event

let record_forced ~root key ~id ~owner =
  record ~root key (R.Forced { id; owner })

let history ~root key =
  let path = history_file (dir ~root key) in
  if not (Sys.file_exists path) then Ok []
  else
    let* text =
      io (fun () -> In_channel.with_open_bin path In_channel.input_all)
    in
    String.split_on_char '\n' text
    |> List.filter (fun l -> String.trim l <> "")
    |> List.fold_left
         (fun acc l ->
           let* lines = acc in
           let* json = Repo_io.Json_file.of_string l in
           let* line = R.line_of_json json in
           Ok (line :: lines))
         (Ok [])
    |> Result.map List.rev
