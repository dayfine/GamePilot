include Switch_calibration_entry

type store = (string * entry) list

let ( let* ) = Result.bind
let format_version = 3
let readable_versions = [ 1; 2; 3 ]
let legacy_version = 1
let config_env = "GAMEPILOT_FRLG_CONFIG"
let calibration_file = "switch_rng_calibration.json"
let dir_perm = 0o755
let normalize_id = String.trim

let default_path () =
  Filename.concat
    (Repo_io.Repo_files.data_dir config_env "frlg")
    calibration_file

let offsets_json to_value offsets =
  `Assoc (List.map (fun (s, v) -> (Press_sequence.name s, to_value v)) offsets)

let entry_to_json e =
  let csf =
    if e.csf_offsets = [] then []
    else [ ("csf_offsets", offsets_json (fun c -> `Float c) e.csf_offsets) ]
  in
  let history =
    if e.miss_history = [] then []
    else
      [ ("miss_history", offsets_json Rng_miss_history.to_json e.miss_history) ]
  in
  let parities =
    if e.landing_parities = [] then []
    else
      [
        ( "landing_parity",
          offsets_json Landing_parity.to_json e.landing_parities );
      ]
  in
  let locations =
    if e.locations = [] then []
    else [ ("locations", Location_calibration.map_to_json e.locations) ]
  in
  let eggs =
    if e.egg_histories = [] then []
    else [ ("egg_histories", Egg_calibration_store.to_json e.egg_histories) ]
  in
  `Assoc
    ([
       ("boot_offset_ms", `Int e.boot_offset_ms);
       ("seed_shift", `Int e.seed_shift);
       ("ingame_offsets", offsets_json (fun n -> `Int n) e.ingame_offsets);
     ]
    @ csf @ history @ parities @ locations @ eggs
    @ [ ("updated_at", `String e.updated_at) ])

(* Version 3: {"version": 3, "consoles": {"console-b": {"boot_offset_ms": 754,
   "seed_shift": 0, "ingame_offsets": {"wild": -22, "static_poke_flute": 3},
   "csf_offsets": {"super_rod": 0.5}, "miss_history": {"static_poke_flute":
   [{"boot_offset_ms": 751.7, "ingame_offset": 2, "recorded_at_s": 1.7e9}]},
   "landing_parity": {"wild": {"parity": "even", "misses": 13}},
   "locations": {"wild": {...}}, "egg_histories": [...], "updated_at": ""}}};
   version 2 has none of the last four, all optional. *)
let to_json store =
  let sorted = List.sort (fun (a, _) (b, _) -> String.compare a b) store in
  `Assoc
    [
      ("version", `Int format_version);
      ( "consoles",
        `Assoc (List.map (fun (id, e) -> (id, entry_to_json e)) sorted) );
    ]

let int_field ~ctx fields name =
  match List.assoc_opt name fields with
  | Some (`Int n) -> Ok n
  | Some _ -> Error (Printf.sprintf "%s.%s must be an integer" ctx name)
  | None -> Error (Printf.sprintf "%s: missing %s" ctx name)

let string_field ~ctx fields name =
  match List.assoc_opt name fields with
  | Some (`String s) -> Ok s
  | Some _ -> Error (Printf.sprintf "%s.%s must be a string" ctx name)
  | None -> Error (Printf.sprintf "%s: missing %s" ctx name)

let check_seed_shift ~ctx n =
  if n < 0 || n > seed_mask then
    Error (Printf.sprintf "%s.seed_shift is %d, not 0..%d" ctx n seed_mask)
  else Ok n

let press_sequence_of_name ~ctx name =
  Option.to_result
    (Press_sequence.of_name name)
    ~none:
      (Printf.sprintf "%s.ingame_offsets: unknown press sequence %s" ctx name)

let parse_ingame_offset ~ctx acc (name, value) =
  let* entry = acc in
  let* sequence = press_sequence_of_name ~ctx name in
  match value with
  | `Int n -> Ok (with_ingame_offset entry sequence n)
  | _ ->
      Error (Printf.sprintf "%s.ingame_offsets.%s must be an integer" ctx name)

(* Version 2: one in-game offset per press sequence. *)
let ingame_offsets_v2 ~ctx fields entry =
  match List.assoc_opt "ingame_offsets" fields with
  | Some (`Assoc offsets) ->
      List.fold_left (parse_ingame_offset ~ctx) (Ok entry) offsets
  | Some _ -> Error (ctx ^ ".ingame_offsets must be a JSON object")
  | None -> Error (ctx ^ ": missing ingame_offsets")

let parse_csf_offset ~ctx acc (name, value) =
  let* entry = acc in
  let* sequence = press_sequence_of_name ~ctx name in
  match value with
  | `Float c -> Ok (with_csf_offset entry sequence c)
  | `Int n -> Ok (with_csf_offset entry sequence (float_of_int n))
  | _ -> Error (Printf.sprintf "%s.csf_offsets.%s must be a number" ctx name)

(* Optional in version 2: the CSF offsets the rolling calibration left. *)
let csf_offsets ~ctx fields entry =
  match List.assoc_opt "csf_offsets" fields with
  | Some (`Assoc offsets) ->
      List.fold_left (parse_csf_offset ~ctx) (Ok entry) offsets
  | Some _ -> Error (ctx ^ ".csf_offsets must be a JSON object")
  | None -> Ok entry

let parse_history ~ctx acc (name, value) =
  let* entry = acc in
  let* sequence = press_sequence_of_name ~ctx name in
  let* history =
    Rng_miss_history.of_json ~ctx:(ctx ^ ".miss_history." ^ name) value
  in
  Ok (with_miss_history entry sequence history)

(* Optional in version 3: each sequence's last misses. *)
let miss_histories ~ctx fields entry =
  match List.assoc_opt "miss_history" fields with
  | Some (`Assoc histories) ->
      List.fold_left (parse_history ~ctx) (Ok entry) histories
  | Some _ -> Error (ctx ^ ".miss_history must be a JSON object")
  | None -> Ok entry

let parse_parity ~ctx acc (name, value) =
  let* entry = acc in
  let* sequence = press_sequence_of_name ~ctx name in
  let* record =
    Landing_parity.of_json ~ctx:(ctx ^ ".landing_parity." ^ name) value
  in
  Ok (with_landing_parity entry sequence (Some record))

(* Optional in version 3: the parity each sequence's misses keep landing on. *)
let landing_parities ~ctx fields entry =
  match List.assoc_opt "landing_parity" fields with
  | Some (`Assoc records) ->
      List.fold_left (parse_parity ~ctx) (Ok entry) records
  | Some _ -> Error (ctx ^ ".landing_parity must be a JSON object")
  | None -> Ok entry

(* Optional in version 3: what a sequence learned per location; old entries
   have none, and every location falls back to the sequence's values. *)
let locations ~ctx fields entry =
  match List.assoc_opt "locations" fields with
  | None -> Ok entry
  | Some j ->
      let* m = Location_calibration.map_of_json ~ctx:(ctx ^ ".locations") j in
      Ok (List.fold_left (fun e ((s, l), c) -> with_location e s l c) entry m)

(* Version 1: one console-wide in-game offset, the wild RNG runs'; read as the
   ["wild"] offset, and the next save writes version 2. *)
let ingame_offsets_v1 ~ctx fields entry =
  let* offset = int_field ~ctx fields "ingame_offset" in
  Ok (with_ingame_offset entry Wild offset)

(* Optional in version 3: the egg RNG's histories (Egg_calibration_store). *)
let egg_histories ~ctx fields entry =
  Option.fold ~none:(Ok entry)
    ~some:(fun j ->
      Egg_calibration_store.of_json ~where:(ctx ^ ".egg_histories") j
      |> Result.map (fun egg_histories -> { entry with egg_histories }))
    (List.assoc_opt "egg_histories" fields)

let entry_fields_v2 ~ctx fields entry =
  let* entry = ingame_offsets_v2 ~ctx fields entry in
  let* entry = csf_offsets ~ctx fields entry in
  let* entry = miss_histories ~ctx fields entry in
  let* entry = landing_parities ~ctx fields entry in
  let* entry = locations ~ctx fields entry in
  egg_histories ~ctx fields entry

let entry_of_json ~version ~ctx = function
  | `Assoc fields ->
      let* boot_offset_ms = int_field ~ctx fields "boot_offset_ms" in
      let* raw_shift = int_field ~ctx fields "seed_shift" in
      let* seed_shift = check_seed_shift ~ctx raw_shift in
      let* updated_at = string_field ~ctx fields "updated_at" in
      let entry = { empty_entry with boot_offset_ms; seed_shift; updated_at } in
      if version = legacy_version then ingame_offsets_v1 ~ctx fields entry
      else entry_fields_v2 ~ctx fields entry
  | _ -> Error (ctx ^ ": expected a JSON object")

let find store ~console_id = List.assoc_opt (normalize_id console_id) store

let upsert store ~console_id entry =
  let key = normalize_id console_id in
  let rest = List.filter (fun (k, _) -> k <> key) store in
  List.sort (fun (a, _) (b, _) -> String.compare a b) ((key, entry) :: rest)

let parse_console ~version acc (raw_id, value) =
  let* store = acc in
  let id = String.trim raw_id in
  if id = "" then Error "consoles: console ID must not be empty"
  else
    let* entry = entry_of_json ~version ~ctx:("consoles." ^ id) value in
    Ok (upsert store ~console_id:id entry)

let check_version fields =
  match List.assoc_opt "version" fields with
  | Some (`Int v) when List.mem v readable_versions -> Ok v
  | Some (`Int v) ->
      Error
        (Printf.sprintf "unsupported calibration version %d (expected %d..%d)" v
           legacy_version format_version)
  | Some _ -> Error "version must be an integer"
  | None -> Error "missing version"

let of_json = function
  | `Assoc fields -> (
      let* version = check_version fields in
      match List.assoc_opt "consoles" fields with
      | Some (`Assoc entries) ->
          List.fold_left (parse_console ~version) (Ok []) entries
      | Some _ -> Error "consoles must be a JSON object"
      | None -> Error "missing consoles")
  | _ -> Error "expected a JSON object"

let load ?path () =
  let path = Option.value path ~default:(default_path ()) in
  if not (Sys.file_exists path) then Ok []
  else
    let* json = Repo_io.Json_file.read path in
    of_json json |> Result.map_error (fun e -> path ^ ": " ^ e)

let rec ensure_dir dir =
  if dir <> "" && dir <> "." && dir <> "/" && not (Sys.file_exists dir) then (
    let parent = Filename.dirname dir in
    if parent <> dir then ensure_dir parent;
    Sys.mkdir dir dir_perm)

let save ?path store =
  let path = Option.value path ~default:(default_path ()) in
  ensure_dir (Filename.dirname path);
  Repo_io.Json_file.write path (to_json store)

let load_console ?path ~console_id () =
  let* store = load ?path () in
  Ok (find store ~console_id)

(* Loads [path], applies [f] to [console_id]'s entry, saves and returns it. *)
let update_entry ?path ~console_id f =
  let* store = load ?path () in
  let existing = Option.value (find store ~console_id) ~default:empty_entry in
  let updated = f existing in
  let* () = save ?path (upsert store ~console_id updated) in
  Ok updated

let record_miss ?path ~console_id ?updated_at sequence obs =
  update_entry ?path ~console_id (fun e ->
      refine_offset ?updated_at sequence e obs)

let wall_clock_s = Unix.gettimeofday

let record_timing_miss ?path ~console_id ?updated_at ?miss ?location ~now_s
    sequence ~boot_delta_ms ~ingame_delta () =
  update_entry ?path ~console_id (fun e ->
      refine_timing ?updated_at ?miss ?location ~now_s sequence e ~boot_delta_ms
        ~ingame_delta)

let record_csf ?path ~console_id ?updated_at ?location sequence csf =
  update_entry ?path ~console_id (fun e ->
      let updated_at = Option.value updated_at ~default:e.updated_at in
      with_csf_offset ?location { e with updated_at } sequence csf)

let record_excluded_target ?path ~console_id ~now_s sequence ~location target =
  update_entry ?path ~console_id (fun e ->
      exclude_target ~now_s e sequence ~location target)

let record_egg_side ?path ~console_id target frame histories =
  update_entry ?path ~console_id (fun e ->
      let side = Egg_calibration_store.side_of histories frame in
      let egg_histories =
        Egg_calibration_store.with_side e.egg_histories target frame side
      in
      { e with egg_histories })

let record_landing ?path ~console_id ?location sequence ~aimed ~landed =
  update_entry ?path ~console_id (fun e ->
      observe_landing ?location e sequence ~aimed ~landed)
