module Claim = Console_claim.Claim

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
  Result.bind (check_unoccupied st console) (fun () ->
      Result.bind (Claim.key_of_console console) (fun key ->
          Console_claim.Console_access.admit ~root key ~owner ~override:false))

(* The session's output, where the person can read why it did not start. *)
let out_file console =
  Filename.concat
    (Filename.get_temp_dir_name ())
    ("gamepilot-hub-manual-" ^ console ^ ".out")

let start_session st console =
  let session =
    Printf.sprintf "%s%s-%d" Manual_control.hub_session_prefix console
      (now_ms ())
  in
  let argv =
    session_argv ~console ~runs_dir:(Run_manager.runs_dir st)
      ~config_path:(Run_manager.config_path st)
      ~listen:(Run_manager.listen st)
  in
  Result.map
    (fun () -> session)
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
  {
    read_claim = read_claim st;
    list_claims = (fun () -> Claim.list ~root:(Run_manager.claims_root st));
    admit = admit st;
    start_session = start_session st;
    stop_session =
      (fun console -> ignore (Run_manager.stop_console st console ~force:false));
    tap =
      (fun ~port button ->
        Daemon_tap.tap (link ~port) Daemon_tap.default_tap button);
    tilt =
      (fun ~port side stick ~hold_ms ->
        Daemon_tap.tilt (link ~port) side stick ~hold_ms);
    release;
    now_ms;
  }
