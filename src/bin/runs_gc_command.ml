(* gamepilot runs gc [--apply] [--heavy-days N] [--days N] [--runs-dir DIR]

   The runs folder's cleanup (Run_record.Runs_gc): a run's wire log is packed
   an hour after it ended; its frames/ and wire log go once it ended
   --heavy-days ago (2), its whole folder after --days
   (30), its kept files copied to the kept folder ($GAMEPILOT_KEPT) first.
   A run with no result ends a day after its folder's last write; until
   then it is left alone. A dry run that only counts, unless --apply. *)

module P = Run_record.Runs_gc_policy

let ( let* ) = Result.bind

let usage =
  "  gamepilot runs gc [--apply] [--heavy-days N] [--days N] [--runs-dir DIR]\n"

type flags = { cli : Console_cli.t; apply : bool; ttl : P.ttl }

let days flag v =
  match float_of_string_opt v with
  | Some d when d >= 0. -> Ok (d *. P.day_s)
  | _ -> Error (Printf.sprintf "bad %s %s" flag v)

let rec parse f = function
  | [] -> Ok f
  | "--apply" :: rest -> parse { f with apply = true } rest
  | "--heavy-days" :: v :: rest ->
      let* heavy_s = days "--heavy-days" v in
      parse { f with ttl = { f.ttl with heavy_s } } rest
  | "--days" :: v :: rest ->
      let* folder_s = days "--days" v in
      parse { f with ttl = { f.ttl with folder_s } } rest
  | args -> (
      match Console_cli.step ~runs_dir:true f.cli args with
      | Some (cli, rest) -> parse { f with cli } rest
      | None -> Console_cli.unknown_arg ~cmd:"runs gc" args)

let main args =
  let* f =
    parse { cli = Console_cli.empty; apply = false; ttl = P.default_ttl } args
  in
  let options : Run_record.Runs_gc.options =
    {
      runs_dir = Console_cli.runs_dir_or_default f.cli;
      kept_dir = Run_record.Kept_files.default_dir ();
      ttl = f.ttl;
      apply = f.apply;
      is_run = Run_record.is_run;
    }
  in
  let* report = Run_record.Runs_gc.run options ~now_s:(Unix.gettimeofday ()) in
  print_endline (Run_record.Runs_gc.report_line ~apply:f.apply report);
  Ok (if report.errors = [] then 0 else 1)
