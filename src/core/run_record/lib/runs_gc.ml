module P = Runs_gc_policy

let io f = Repo_io.File_io.result f
let ( let* ) = Result.bind
let ms_per_s = 1000.

type options = {
  runs_dir : string;
  kept_dir : string;
  ttl : P.ttl;
  budget_bytes : int option;
  apply : bool;
  is_run : string -> bool;
}

type report = {
  packed : int;
  heavy : int;
  whole : int;
  bytes : int;
  over : int;
  unended : int;
  errors : string list;
}

let make ?(ttl = P.default_ttl) ?budget_bytes ?(apply = false) ~runs_dir
    ~kept_dir ~is_run () =
  { runs_dir; kept_dir; ttl; budget_bytes; apply; is_run }

let field k = function `Assoc fields -> List.assoc_opt k fields | _ -> None
let last_write_s dir = Result.to_option (File_tree.newest_mtime dir)

(* A folder with no result may be in use whatever its run.json says: a console
   session's folder is used again without its run.json being written again. *)
let end_of_json ~now_s dir json =
  match (field "result" json, field "ended_ms" json) with
  | Some (`String r), Some (`Int ms) when r <> "" ->
      Some (float_of_int ms /. ms_per_s)
  | Some (`String r), _ when r <> "" -> last_write_s dir
  | _ ->
      Option.bind (last_write_s dir) (fun last_write_s ->
          P.end_of_idle ~now_s ~last_write_s)

let ended_s ~now_s dir =
  let run_json = Filename.concat dir "run.json" in
  if Sys.file_exists run_json then
    Option.bind
      (Result.to_option (Repo_io.Json_file.read run_json))
      (end_of_json ~now_s dir)
  else last_write_s dir

(* lstat: a symlink is not a run folder, so the gc never reaches its target. *)
let is_dir path =
  match io (fun () -> (Unix.lstat path).st_kind) with
  | Ok S_DIR -> true
  | Ok _ | Error _ -> false

let is_run_folder o name =
  let dir = Filename.concat o.runs_dir name in
  (not (String.starts_with ~prefix:"." name))
  && is_dir dir
  && (o.is_run name || Sys.file_exists (Filename.concat dir "run.json"))

let folder o ~now_s name : P.folder =
  let dir = Filename.concat o.runs_dir name in
  let entries =
    Result.value ~default:[] (io (fun () -> Array.to_list (Sys.readdir dir)))
  in
  {
    name;
    ended_s = ended_s ~now_s dir;
    entries;
    saved = Kept_files.saved ~kept_dir:o.kept_dir ~run:name;
  }

let targets dir (step : P.step) =
  match step.drop with
  | Whole -> [ dir ]
  | Heavy names -> List.map (Filename.concat dir) names

let rec each f = function
  | [] -> Ok ()
  | x :: rest ->
      let* () = f x in
      each f rest

let total_bytes paths =
  List.fold_left
    (fun acc p ->
      let* sum = acc in
      Result.map (( + ) sum) (File_tree.bytes p))
    (Ok 0) paths

(* What the cleanup changes in a folder is not the run's writing: the folder
   keeps its mtime, which dates the end of a run that recorded none. *)
let keeping_mtime dir change =
  let* st = io (fun () -> Unix.stat dir) in
  let* () = change () in
  io (fun () -> Unix.utimes dir st.st_atime st.st_mtime)

let drop dir (step : P.step) paths =
  let remove () = each File_tree.remove paths in
  match step.drop with
  | Whole -> remove ()
  | Heavy _ -> keeping_mtime dir remove

(* The bytes the step frees; on --apply, kept files first, then the drop. *)
let do_step o (step : P.step) =
  let dir = Filename.concat o.runs_dir step.folder in
  let paths = targets dir step in
  let* bytes = total_bytes paths in
  if not o.apply then Ok bytes
  else
    let* () = Kept_files.save ~kept_dir:o.kept_dir ~run_dir:dir step.save in
    let* () = drop dir step paths in
    Ok bytes

let count report (step : P.step) = function
  | Error e ->
      { report with errors = (step.folder ^ ": " ^ e) :: report.errors }
  | Ok bytes -> (
      let report = { report with bytes = report.bytes + bytes } in
      match step.drop with
      | Whole -> { report with whole = report.whole + 1 }
      | Heavy _ -> { report with heavy = report.heavy + 1 })

let wire_log o name =
  Filename.concat (Filename.concat o.runs_dir name) P.wire_log

(* A log written to since its run ended is still some daemon's. *)
let quiet o ~now_s name =
  match io (fun () -> (Unix.stat (wire_log o name)).st_mtime) with
  | Ok written_s -> now_s -. written_s >= o.ttl.pack_s
  | Error _ -> false

(* The bytes packing the folder's wire log frees: none on a dry run, which
   packs nothing to measure. *)
let pack_wire_log o name =
  let path = wire_log o name in
  if not o.apply then Ok 0
  else
    let* before = File_tree.bytes path in
    let* () =
      keeping_mtime (Filename.dirname path) (fun () ->
          Repo_io.Gzip_file.pack path)
    in
    let* after = File_tree.bytes (path ^ Repo_io.Gzip_file.suffix) in
    Ok (before - after)

let count_pack report name = function
  | Error e -> { report with errors = (name ^ ": " ^ e) :: report.errors }
  | Ok bytes ->
      { report with packed = report.packed + 1; bytes = report.bytes + bytes }

(* On a machine with no gzip the logs stay plain. *)
let pack_all o ~now_s report names =
  match List.filter (quiet o ~now_s) names with
  | [] -> report
  | _ when not (Repo_io.Gzip_file.available ()) -> report
  | names ->
      List.fold_left
        (fun report name -> count_pack report name (pack_wire_log o name))
        report names

let size_of paths =
  List.fold_left
    (fun sum path -> sum + Result.value ~default:0 (File_tree.bytes path))
    0 paths

let passed dir =
  match Repo_io.Json_file.read (Filename.concat dir "run.json") with
  | Ok json -> field "result" json = Some (`String "pass")
  | Error _ -> false

let sized o (folder : P.folder) : P.sized =
  let dir = Filename.concat o.runs_dir folder.name in
  let size names = size_of (List.map (Filename.concat dir) names) in
  let heavy, rest =
    List.partition (fun n -> List.mem n P.heavy_names) folder.entries
  in
  let heavy_bytes = size heavy in
  { folder; passed = passed dir; heavy_bytes; bytes = heavy_bytes + size rest }

(* What the runs folder is over its budget once the planned steps are done,
   and the steps that take it back under; none with no budget. *)
let over_budget o ~now_s ~others ~planned folders =
  match o.budget_bytes with
  | None -> (0, [])
  | Some budget ->
      let sized = List.map (sized o) folders in
      let other_bytes =
        size_of (List.map (Filename.concat o.runs_dir) others)
      in
      let total =
        List.fold_left
          (fun sum (s : P.sized) -> sum + s.bytes)
          other_bytes sized
      in
      let excess = total - P.freed planned sized - budget in
      if excess <= 0 then (0, [])
      else (excess, P.evict ~now_s ~excess ~planned sized)

let do_steps o report steps =
  List.fold_left
    (fun report step -> count report step (do_step o step))
    report steps

let run o ~now_s =
  let* names = io (fun () -> Sys.readdir o.runs_dir) in
  let run_names, others =
    List.partition (is_run_folder o) (List.sort compare (Array.to_list names))
  in
  let folders = List.map (folder o ~now_s) run_names in
  let unended =
    List.length (List.filter (fun (f : P.folder) -> f.ended_s = None) folders)
  in
  let empty =
    {
      packed = 0;
      heavy = 0;
      whole = 0;
      bytes = 0;
      over = 0;
      unended;
      errors = [];
    }
  in
  let report = pack_all o ~now_s empty (P.pack o.ttl ~now_s folders) in
  (* A packed log has a new name and size. *)
  let folders =
    if o.apply && report.packed > 0 then List.map (folder o ~now_s) run_names
    else folders
  in
  let planned = P.plan o.ttl ~now_s folders in
  let excess, more = over_budget o ~now_s ~others ~planned folders in
  let report = do_steps o report planned in
  let evicted = do_steps o { report with bytes = 0 } more in
  Ok
    {
      evicted with
      bytes = report.bytes + evicted.bytes;
      over = max 0 (excess - evicted.bytes);
      errors = List.rev evicted.errors;
    }

let bytes_per_gib = 1_073_741_824.
let gib bytes = float_of_int bytes /. bytes_per_gib

let report_line ~apply r =
  Printf.sprintf
    "runs gc: %s %.2f GiB: bulk of %d runs, %d whole folders, %d wire logs \
     packed; %d runs with no end left alone%s"
    (if apply then "freed" else "would free")
    (gib r.bytes) r.heavy r.whole r.packed r.unended
    ((if r.over > 0 then
        Printf.sprintf "; still %.2f GiB over the budget" (gib r.over)
      else "")
    ^
    match r.errors with
    | [] -> ""
    | errors -> "; errors: " ^ String.concat "; " errors)

let auto_interval_s = 21_600.

let due stamp ~now_s =
  match io (fun () -> (Unix.stat stamp).st_mtime) with
  | Ok mtime -> now_s -. mtime >= auto_interval_s
  | Error _ -> true

let touch stamp ~now_s =
  io (fun () ->
      Out_channel.with_open_bin stamp (fun out ->
          Out_channel.output_string out (Printf.sprintf "%.0f\n" now_s)))

let auto ~runs_dir ~is_run =
  let now_s = Unix.gettimeofday () in
  let stamp = Filename.concat runs_dir ".gc-stamp" in
  if Sys.getenv_opt "GAMEPILOT_RUNS_GC" = Some "off" || not (due stamp ~now_s)
  then None
  else
    let kept_dir = Kept_files.default_dir () in
    let o = make ~apply:true ~runs_dir ~kept_dir ~is_run () in
    match Result.bind (touch stamp ~now_s) (fun () -> run o ~now_s) with
    | Error e -> Some ("runs gc: " ^ e)
    | Ok r when r.packed + r.heavy + r.whole = 0 && r.errors = [] -> None
    | Ok r -> Some (report_line ~apply:true r)

let after_run ~runs_dir ~run_dir ~is_run =
  let kept_dir = Kept_files.default_dir () in
  let kept =
    match Kept_files.save_run ~kept_dir ~run_dir with
    | Ok () -> []
    | Error e -> [ "kept folder: " ^ e ]
  in
  kept @ Option.to_list (auto ~runs_dir ~is_run)
