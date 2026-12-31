module Claim = Console_claim.Claim
module Slot = Live_run.Run_slot

let ( let* ) = Result.bind
let owner () = "hub-manual:" ^ Console_claim.Owner.current ()
let localhost = "127.0.0.1"

let session_argv ~console ~runs_dir ~config_path ~listen =
  let listen =
    match listen with
    | Some a when a <> localhost -> [ "--listen"; a ]
    | Some _ | None -> []
  in
  [
    "console";
    "watch";
    "--console";
    console;
    "--runs-dir";
    runs_dir;
    "--config";
    config_path;
    "--port";
    "0";
    Live_run.Session_start.foreground_flag;
  ]
  @ listen

let ms_per_s = 1000.
let now_ms () = int_of_float (Unix.gettimeofday () *. ms_per_s)

let read_claim st console =
  match Claim.key_of_console console with
  | Ok key -> Claim.read ~root:(Run_manager.claims_root st) key
  | Error _ -> Claim.Free

(* An app outside GamePilot holding the console's board (PA) refuses it:
   GamePilot sees no claim there. *)
let check_unoccupied st console =
  match Console_config.load ~path:(Run_manager.config_path st) () with
  | Error _ -> Ok ()
  | Ok consoles ->
      Option.fold ~none:(Ok ()) ~some:Console_occupant.check_free
        (Console_config.find consoles console)

let admit st console =
  let root = Run_manager.claims_root st in
  let owner = Console_claim.Owner.current () in
  let* () = check_unoccupied st console in
  let* key = Claim.key_of_console console in
  Console_claim.Console_access.admit ~root key ~owner ~override:false

let slot_busy_message console (info : Slot.info) =
  match info.kind with
  | Slot.Run ->
      Printf.sprintf
        "console %s is held by run %s (%s): stop it to drive by hand" console
        info.id info.owner
  | Slot.Hand ->
      Printf.sprintf "console %s is driven by %s (%s)" console info.owner
        info.id

let acquire_slot st slots console =
  let* key = Claim.key_of_console console in
  let root = Run_manager.claims_root st in
  let id = Printf.sprintf "hand-%s-%d" console (now_ms ()) in
  let owner = Console_claim.Owner.current () in
  match Slot.acquire ~root key ~kind:Slot.Hand ~id ~owner () with
  | Ok handle ->
      Hashtbl.replace slots console handle;
      Ok ()
  | Error (Slot.Busy info) -> Error (slot_busy_message console info)
  | Error (Slot.Io e) -> Error e

let release_slot slots console =
  Option.iter
    (fun h ->
      Hashtbl.remove slots console;
      Slot.release h)
    (Hashtbl.find_opt slots console)

let slot_stop_requested st slots console =
  match Hashtbl.find_opt slots console with
  | None -> false
  | Some h ->
      Slot.stop_requested ~root:(Run_manager.claims_root st) (Slot.key h)

(* The session's output, where the person can read why it did not start. *)
let out_file console =
  Filename.concat
    (Filename.get_temp_dir_name ())
    ("gamepilot-hub-manual-" ^ console ^ ".out")

let usage_line = "usage:"
let daemon_prefix = "daemon: "
let board_prefix = "board: "
let session_prefix = "[Console]"

let start_error_of_output out =
  let rec before_usage acc = function
    | [] -> List.rev acc
    | l :: _ when String.starts_with ~prefix:usage_line l -> List.rev acc
    | l :: rest -> before_usage (String.trim l :: acc) rest
  in
  let lines = before_usage [] (String.split_on_char '\n' out) in
  let last p = List.find_opt p (List.rev lines) in
  let daemon_line = String.starts_with ~prefix:daemon_prefix in
  let other l =
    l <> ""
    && (not (String.starts_with ~prefix:board_prefix l))
    && not (String.starts_with ~prefix:session_prefix l)
  in
  match last daemon_line with
  | Some l -> l
  | None -> Option.value (last other) ~default:"no output"

let start_error console =
  let file = out_file console in
  let why =
    Result.fold ~error:Fun.id ~ok:start_error_of_output
      (Repo_io.Repo_files.read_bytes file)
  in
  Printf.sprintf "console %s's session ended before its daemon was up: %s (%s)"
    console why file

(* The pid of the session last started on each console. *)
let started : (string, int) Hashtbl.t = Hashtbl.create 2

let session_running console =
  Option.fold ~none:false ~some:Run_manager.child_running
    (Hashtbl.find_opt started console)

(* A daemon already on the console's board with no claim the hub reads. *)
let check_board_free st console =
  match Console_config.load ~path:(Run_manager.config_path st) () with
  | Error _ -> Ok ()
  | Ok consoles ->
      Option.fold ~none:(Ok ()) ~some:Console_occupant.check_unheld
        (Console_config.find consoles console)

let start_session st console =
  let* () = check_board_free st console in
  let session =
    Printf.sprintf "%s-%s-%d" Live_run.Session_start.id_label console
      (now_ms ())
  in
  let argv =
    session_argv ~console ~runs_dir:(Run_manager.runs_dir st)
      ~config_path:(Run_manager.config_path st)
      ~listen:(Run_manager.listen st)
  in
  Result.map
    (fun pid ->
      Hashtbl.replace started console pid;
      session)
    (Run_manager.start_background st argv
       ~env:[ "GAMEPILOT_RUN_ID=" ^ session ]
       ~out:(out_file console))

(* One link per daemon a person drives, kept between inputs so the hub holds
   the console's input lease until they leave ({!Daemon_tap}); a link whose
   daemon went is replaced at the next input. *)
let links : (int, Daemon_tap.link) Hashtbl.t = Hashtbl.create 2

let link ~port =
  match Hashtbl.find_opt links port with
  | Some l when Daemon_tap.alive l -> l
  | Some _ | None ->
      let l =
        Daemon_tap.connect ~port ~owner:(owner ())
          ~ttl_ms:Manual_control.default_timing.idle_ms
      in
      Hashtbl.replace links port l;
      l

let release ~port =
  Option.iter
    (fun l ->
      Hashtbl.remove links port;
      Daemon_tap.close l)
    (Hashtbl.find_opt links port)

let hub_console_steps st : Manual_control.console_steps =
  let slots = Hashtbl.create 2 in
  {
    read_claim = read_claim st;
    admit = admit st;
    acquire_slot = acquire_slot st slots;
    release_slot = release_slot slots;
    slot_stop_requested = slot_stop_requested st slots;
    start_session = start_session st;
    session_running;
    start_error;
    tap =
      (fun ~port button ->
        Daemon_tap.tap (link ~port) Daemon_tap.default_tap button);
    tilt =
      (fun ~port side stick ~hold_ms ->
        Daemon_tap.tilt (link ~port) side stick ~hold_ms);
    release;
    now_ms;
  }
