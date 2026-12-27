(* gamepilot runs gc [--apply] [--heavy-days N] [--days N] [--kept-days N]
     [--budget-gb N] [--runs-dir DIR]

   The runs folder's cleanup (Run_record.Runs_gc): a run's wire log is packed
   an hour after it ended; its frames/ and wire log go --heavy-days after (2),
   its whole folder --days after (14), its kept files copied to the kept
   folder first; a kept folder of a failure only goes --kept-days after (30).
   --budget-gb: more goes until the folder fits. Dry unless --apply. *)

module P = Run_record.Runs_gc_policy

let ( let* ) = Result.bind

let usage =
  "  gamepilot runs gc [--apply] [--heavy-days N] [--days N] [--kept-days N]\n\
  \                    [--budget-gb N] [--runs-dir DIR]\n"

type flags = {
  cli : Console_cli.t;
  apply : bool;
  ttl : P.ttl;
  budget_bytes : int option;
}

let budget v =
  match float_of_string_opt v with
  | Some gib when gib >= 0. ->
      Ok (int_of_float (gib *. Run_record.Runs_gc.bytes_per_gib))
  | _ -> Error (Printf.sprintf "bad --budget-gb %s" v)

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
  | "--kept-days" :: v :: rest ->
      let* kept_s = days "--kept-days" v in
      parse { f with ttl = { f.ttl with kept_s } } rest
  | "--budget-gb" :: v :: rest ->
      let* bytes = budget v in
      parse { f with budget_bytes = Some bytes } rest
  | args -> (
      match Console_cli.step ~runs_dir:true f.cli args with
      | Some (cli, rest) -> parse { f with cli } rest
      | None -> Console_cli.unknown_arg ~cmd:"runs gc" args)

let main args =
  let* f =
    parse
      {
        cli = Console_cli.empty;
        apply = false;
        ttl = P.default_ttl;
        budget_bytes = None;
      }
      args
  in
  let options =
    Run_record.Runs_gc.make ~ttl:f.ttl ?budget_bytes:f.budget_bytes
      ~apply:f.apply
      ~runs_dir:(Console_cli.runs_dir_or_default f.cli)
      ~kept_dir:(Run_record.Kept_files.default_dir ())
      ~is_run:Run_record.is_run ()
  in
  let* report = Run_record.Runs_gc.run options ~now_s:(Unix.gettimeofday ()) in
  print_endline (Run_record.Runs_gc.report_line ~apply:f.apply report);
  Ok (if report.errors = [] then 0 else 1)
