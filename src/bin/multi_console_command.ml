(* gamepilot run PROGRAM --consoles A,B: the multi-console programs' runners,
   by program id (docs/design/Multi-Console-Programs.md). Takes --options,
   --daemon, --runs-dir, --keep-session and --retries 0 (a run is one attempt);
   the per-slot choices come from --slot-options. *)

let ( let* ) = Result.bind

type flags = {
  options : (string * string) list;
  daemon : string option;
  runs_dir : string option;
  keep_session : bool;
}

let rec parse acc = function
  | [] -> Ok { acc with options = List.rev acc.options }
  | "--options" :: v :: rest ->
      let* pair = Run_options.pair v in
      parse { acc with options = pair :: acc.options } rest
  | "--daemon" :: v :: rest -> parse { acc with daemon = Some v } rest
  | "--runs-dir" :: v :: rest -> parse { acc with runs_dir = Some v } rest
  | "--keep-session" :: rest -> parse { acc with keep_session = true } rest
  | "--retries" :: "0" :: rest -> parse acc rest
  | "--retries" :: _ ->
      Error "--retries: a multi-console run is one attempt (0)"
  | flag :: _ -> Error (flag ^ ": not supported on a multi-console run yet")

let run_fields id =
  Option.fold ~none:[] ~some:Program_registry.run_fields
    (Program_registry.find id)

let link_trade id (multi : Run_args.Multi_console_flags.t) flags console_ids =
  let* f =
    parse
      { options = []; daemon = None; runs_dir = None; keep_session = false }
      flags
  in
  Frlg_link_trade.Link_trade_console.run
    (Frlg_link_trade.Link_trade_setup.make
       ~daemon:
         (Option.value f.daemon ~default:(Repo_io.Repo_files.default_daemon ()))
       ~runs_dir:
         (Option.value f.runs_dir ~default:(Run_record.default_runs_dir ()))
       ~console_ids ~options:f.options ~slot_options:multi.slot_options
       ~keep_session:f.keep_session ~program:(run_fields id) ~log:print_endline
       ())

let is_multi (multi : Run_args.Multi_console_flags.t) =
  multi.selection <> Run_args.Multi_console_flags.None_given

let run id (multi : Run_args.Multi_console_flags.t) flags =
  match (id, multi.selection) with
  | "frlg.link_trade", Consoles ids ->
      Result.map (fun () -> 0) (link_trade id multi flags ids)
  | _, Mgba_ports _ -> Error (id ^ ": --mgba-ports has no runner yet")
  | _ -> Error (id ^ ": no multi-console runner")
