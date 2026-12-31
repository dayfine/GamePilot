(* gamepilot console park|resume --daemon PATH [--serial PORT]
     (--capture DEVICE | --replay VIDEO) [--log-dir DIR]
   gamepilot ctl [--port N] [--owner LABEL] park|resume

   Parks the Switch on its HOME menu, or resumes the lab console's game from
   there (Switch.Console_park): the tile of $GAMEPILOT_LAB_GAME's colour when
   it is set, else the cursor's, where HOME from a game leaves it. [console] starts a daemon of its own;
   [ctl park] and [ctl resume] use a running one under the input lease. Exit 1
   when the console did not end where asked. *)

module P = Switch.Console_park

let client = "gamepilot-console/0.1"

let usage =
  "  gamepilot console watch [--console ID] [--port N] [--watch-port N] \
   [--listen ADDR] [--runs-dir DIR] [--daemon PATH] [--log-dir DIR] [--config \
   FILE] [--foreground]\n\
  \  gamepilot console park|resume [--console ID] [--daemon PATH] [--serial \
   PORT] (--capture DEVICE | --replay VIDEO) [--runs-dir DIR] [--watch-port N] \
   [--listen ADDR] [--log-dir DIR] [--config FILE]\n"

let log line = print_endline line

(* Each step logs how it ended and returns its error. *)
let park ~tile ~picture =
  match P.park ~log ~picture tile with
  | Ok () -> Ok ()
  | Error e ->
      log ("[Park] failed: " ^ e);
      Error e

let resume ~tile ~picture ~on_cursor =
  let resume = if on_cursor then P.resume_on_cursor else P.resume in
  match resume ~log ~picture tile with
  | Ok r ->
      log ("[Resume] " ^ P.resumed_to_string r);
      Ok ()
  | Error e ->
      log ("[Resume] failed: " ^ e);
      Error e

(* Switch.Game_entry's steps, the game's tile colour for the HOME
   reader. *)
let entry_step name result =
  match result with
  | Ok () ->
      log ("[" ^ name ^ "] done");
      Ok ()
  | Error e ->
      log ("[" ^ name ^ "] failed: " ^ e);
      Error e

let close_game ~tile ~picture =
  entry_step "Close game" (Switch.Game_entry.close_game ~log ~picture tile)

let start_game ~tile ~picture slot =
  entry_step "Start game"
    (Switch.Game_entry.start_game ~log ~picture ~game_slot:slot ~user_slot:0
       tile)

(* Switch.Delete_save's two steps (Delete_save_command). *)
let delete_save ~tile ~picture game =
  entry_step "Delete save"
    (Switch.Delete_save.to_caution ~log ~picture tile game)

let delete_save_confirm ~picture =
  entry_step "Delete save, confirm" (Switch.Delete_save.confirm ~log ~picture)

(* Resume looks for a game's tile only when told which game: the one game
   with HOME data may not be the one running. *)
let lab_game_unset () =
  let unset = Option.is_none (Program_registry.lab_game_named ()) in
  if unset then log "[Resume] GAMEPILOT_LAB_GAME unset: A on the cursor's tile";
  unset

(* Park, resume, close, start or delete a save in the effect context, over the
   game picture the daemon's hello reports; its error when it did not end where
   asked. *)
let act ~tile which (backend : Wire.backend) =
  let picture = backend.viewport in
  match which with
  | `Park -> park ~tile ~picture
  | `Resume -> resume ~tile ~picture ~on_cursor:(lab_game_unset ())
  | `Close_game -> close_game ~tile ~picture
  | `Start_game slot -> start_game ~tile ~picture slot
  | `Delete_save game -> delete_save ~tile ~picture game
  | `Delete_save_confirm -> delete_save_confirm ~picture

let name = function
  | `Park -> "park"
  | `Resume -> "resume"
  | `Close_game -> "close-game"
  | `Start_game _ -> "start-game"
  | `Delete_save _ -> "delete-save"
  | `Delete_save_confirm -> "delete-save-confirm"

let owner which = "console:" ^ name which
let exit_code = function Ok () -> 0 | Error _ -> 1

(* The step on the daemon at [port] for the game's tile. *)
let on_tile ~port ~owner:o which tile =
  match
    Live_run.Session_error.catch (fun () ->
        Live.run_with_backend ~port ~client ~lease:(o, None) (act ~tile which))
  with
  | Ok result -> result
  | Error err ->
      let e = Live_run.Session_error.describe err in
      log e;
      Error e

(* The step for the lab console's game (Program_registry.lab_game_of_env). *)
let on_port_result ~port ~owner which =
  match Program_registry.lab_game_of_env () with
  | Error e ->
      log ("[Console] " ^ e);
      Error e
  | Ok (_, home) -> on_tile ~port ~owner which home.home_tile

let on_port ~port ~owner which = exit_code (on_port_result ~port ~owner which)

let with_own_daemon ~daemon ~target ~log_dir which =
  let name = name which in
  let folder = Daemon_process.session_folder ~log_dir name in
  let file f = Filename.concat folder f in
  match
    Daemon_process.start ~daemon ~target ~port:0 ~wire_log:(file "wire.jsonl")
      ~out_file:(file "daemon.out") ~checkpoint:name ()
  with
  | Error e ->
      log ("[Console] no daemon: " ^ e);
      Error ("no daemon: " ^ e)
  | Ok d ->
      Fun.protect
        ~finally:(fun () -> Daemon_process.stop d)
        (fun () -> on_port_result ~port:d.port ~owner:(owner which) which)

(* Runs [which] on the attached console session when present, else in a
   short-lived daemon on the held claim. *)
let with_daemon ~daemon ~target ~log_dir which =
  match Daemon_process.target_session target with
  | Some session -> on_port_result ~port:session.port ~owner:(owner which) which
  | None -> with_own_daemon ~daemon ~target ~log_dir which

type flags = {
  cli : Console_cli.t;
  foreground : bool;
  serial : string option;
  frames : Daemon_process.frames option;
  session : Console_session.options;
}

let rec parse f = function
  | [] -> Ok f
  | "--foreground" :: rest -> parse { f with foreground = true } rest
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
  | "--log-dir" :: v :: rest ->
      parse { f with session = { f.session with log_dir = Some v } } rest
  | "--config" :: v :: rest ->
      parse { f with session = { f.session with config = Some v } } rest
  | "--listen" :: v :: rest ->
      parse { f with session = { f.session with listen = Some v } } rest
  | "--port" :: v :: rest ->
      Result.bind (Console_cli.parse_nonneg ~flag:"--port" v) (fun port ->
          parse { f with session = { f.session with port } } rest)
  | "--watch-port" :: v :: rest ->
      Result.bind (Console_cli.parse_nonneg ~flag:"--watch-port" v) (fun p ->
          parse { f with session = { f.session with watch_port = Some p } } rest)
  | args -> (
      match
        Console_cli.step ~console:true ~daemon:true ~runs_dir:true f.cli args
      with
      | Some (cli, rest) -> parse { f with cli } rest
      | None -> Console_cli.unknown_arg args)

(* The step on a board and card given by flags, the console's claim held. *)
let on_board (which : [ `Park | `Resume ]) f frames =
  let log_dir =
    Option.value f.session.log_dir ~default:(Filename.get_temp_dir_name ())
  in
  let step target =
    with_daemon ~daemon:f.session.daemon ~target ~log_dir which |> exit_code
  in
  Console_hold.with_target
    (Daemon_process.Switch { serial = f.serial; frames })
    ~kind:Console_claim.Claim_record.Run
    ~id:(Console_hold.run_id (name which))
    ~busy:Console_hold.busy_exit step

let run_park_or_resume (which : [ `Park | `Resume ]) f =
  match (f.cli.console, f.frames) with
  | Some id, None ->
      Console_session.with_console f.session ~console_id:(Some id)
        ~checkpoint:(name which) (fun port ->
          Ok (on_port ~port ~owner:(owner which) which))
  | _, Some frames -> on_board which f frames
  | None, None ->
      Error "--console ID, --capture DEVICE, or --replay VIDEO is required"

let main args =
  let which, default_port, flags =
    match args with
    | "watch" :: flags -> (Some `Watch, Live.default_port, flags)
    | "park" :: flags -> (Some `Park, 0, flags)
    | "resume" :: flags -> (Some `Resume, 0, flags)
    | flags -> (None, 0, flags)
  in
  let defaults =
    {
      cli = Console_cli.empty;
      foreground = false;
      serial = None;
      frames = None;
      session = Console_session.defaults ~port:default_port ();
    }
  in
  match (which, parse defaults flags) with
  | None, _ ->
      Error
        ("console: watch, park, resume, status, off, on, reserve or release\n"
       ^ usage)
  | _, Error e -> Error e
  | Some `Watch, Ok f when f.foreground ->
      let session = Console_cli.apply_session f.cli f.session in
      Console_session.watch_console session ~console_id:f.cli.console ~flags
  | Some `Watch, Ok f ->
      let session = Console_cli.apply_session f.cli f.session in
      Console_session.watch_detached session ~console_id:f.cli.console ~flags
  | Some ((`Park | `Resume) as w), Ok f ->
      let session = Console_cli.apply_session f.cli f.session in
      run_park_or_resume w { f with session }

(* A step of another ctl command under the lease, as the ones above: in the
   effect context over the hello's game picture, its log lines printed and on
   the watch page; 0 when it ended where asked, else 1 with its error
   (Home_boxes_command). *)
let watched_log line =
  log line;
  Effects.show_log line

let run_step ~port ~owner ~name step =
  let act (backend : Wire.backend) =
    entry_step name (step ~log:watched_log ~picture:backend.viewport)
  in
  match
    Live_run.Session_error.catch (fun () ->
        Live.run_with_backend ~port ~client ~lease:(owner, None) act)
  with
  | Ok result -> exit_code result
  | Error err ->
      log (Live_run.Session_error.describe err);
      1
