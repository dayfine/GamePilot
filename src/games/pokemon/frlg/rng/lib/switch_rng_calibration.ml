include Switch_calibration_entry
module J = Json_field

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

let when_nonempty key encode = function [] -> [] | xs -> [ (key, encode xs) ]

let entry_to_json e =
  `Assoc
    ([
       ("boot_offset_ms", `Int e.boot_offset_ms);
       ("seed_shift", `Int e.seed_shift);
       ("ingame_offsets", offsets_json (fun n -> `Int n) e.ingame_offsets);
     ]
    @ when_nonempty "csf_offsets"
        (offsets_json (fun c -> `Float c))
        e.csf_offsets
    @ when_nonempty "miss_history"
        (offsets_json Rng_miss_history.to_json)
        e.miss_history
    @ when_nonempty "landing_parity"
        (offsets_json Landing_parity.to_json)
        e.landing_parities
    @ when_nonempty "locations" Location_calibration.map_to_json e.locations
    @ when_nonempty "egg_histories" Egg_calibration_store.to_json
        e.egg_histories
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

let check_seed_shift ~ctx n =
  if n < 0 || n > seed_mask then
    J.error "%s.seed_shift is %d, not 0..%d" ctx n seed_mask
  else Ok n

let press_sequence_of_name ~ctx ~key name =
  Option.to_result
    (Press_sequence.of_name name)
    ~none:(Printf.sprintf "%s.%s: unknown press sequence %s" ctx key name)

let sequence_entries ~ctx ~key ~required fields =
  let where = ctx ^ "." in
  if required then
    let* v = J.field ~where key fields in
    J.as_object (where ^ key) v
  else J.entries ~where key fields

let fold_sequence_map ~ctx ~key ~required parse update fields entry =
  let* pairs = sequence_entries ~ctx ~key ~required fields in
  List.fold_left
    (fun acc (name, value) ->
      let* entry = acc in
      let* seq = press_sequence_of_name ~ctx ~key name in
      let* v = parse ~where:(ctx ^ "." ^ key ^ "." ^ name) value in
      Ok (update entry seq v))
    (Ok entry) pairs

let int_value ~where = function
  | `Int n -> Ok n
  | _ -> J.error "%s is not an integer." where

(* Optional in version 3: what a sequence learned per location; old entries
   have none, and every location falls back to the sequence's values. *)
let locations ~ctx fields entry =
  Option.fold ~none:(Ok entry)
    ~some:(fun j ->
      let* m = Location_calibration.map_of_json ~ctx:(ctx ^ ".locations") j in
      Ok (List.fold_left (fun e ((s, l), c) -> with_location e s l c) entry m))
    (J.find "locations" fields)

(* Version 1: one console-wide in-game offset, the wild RNG runs'; read as the
   ["wild"] offset, and the next save writes version 2. *)
let ingame_offsets_v1 ~ctx fields entry =
  let* offset = J.int ~where:(ctx ^ ".") "ingame_offset" fields in
  Ok (with_ingame_offset entry Wild offset)

(* Optional in version 3: the egg RNG's histories (Egg_calibration_store). *)
let egg_histories ~ctx fields entry =
  Option.fold ~none:(Ok entry)
    ~some:(fun j ->
      Egg_calibration_store.of_json ~where:(ctx ^ ".egg_histories") j
      |> Result.map (fun egg_histories -> { entry with egg_histories }))
    (J.find "egg_histories" fields)

let entry_fields_v2 ~ctx fields entry =
  let* entry =
    fold_sequence_map ~ctx ~key:"ingame_offsets" ~required:true int_value
      with_ingame_offset fields entry
  in
  let* entry =
    fold_sequence_map ~ctx ~key:"csf_offsets" ~required:false
      (fun ~where v -> J.number_value where v)
      with_csf_offset fields entry
  in
  let* entry =
    fold_sequence_map ~ctx ~key:"miss_history" ~required:false
      (fun ~where v -> Rng_miss_history.of_json ~ctx:where v)
      with_miss_history fields entry
  in
  let* entry =
    fold_sequence_map ~ctx ~key:"landing_parity" ~required:false
      (fun ~where v ->
        Landing_parity.of_json ~ctx:where v |> Result.map Option.some)
      with_landing_parity fields entry
  in
  let* entry = locations ~ctx fields entry in
  egg_histories ~ctx fields entry

let entry_of_json ~version ~ctx j =
  let* fields = J.as_object ctx j in
  let where = ctx ^ "." in
  let* boot_offset_ms = J.int ~where "boot_offset_ms" fields in
  let* raw_shift = J.int ~where "seed_shift" fields in
  let* seed_shift = check_seed_shift ~ctx raw_shift in
  let* updated_at = J.string ~where "updated_at" fields in
  let entry = { empty_entry with boot_offset_ms; seed_shift; updated_at } in
  if version = legacy_version then ingame_offsets_v1 ~ctx fields entry
  else entry_fields_v2 ~ctx fields entry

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
  let* v = J.int ~where:"" "version" fields in
  if List.mem v readable_versions then Ok v
  else
    J.error "unsupported calibration version %d (expected %d..%d)" v
      legacy_version format_version

let of_json j =
  let* fields = J.as_object "calibration store" j in
  let* version = check_version fields in
  let* consoles = J.field ~where:"" "consoles" fields in
  let* entries = J.as_object "consoles" consoles in
  List.fold_left (parse_console ~version) (Ok []) entries

let load ?path () =
  let path = Option.value path ~default:(default_path ()) in
  if not (Sys.file_exists path) then Ok []
  else
    let* json = Repo_io.Json_file.read path in
    of_json json |> Result.map_error (fun e -> path ^ ": " ^ e)

let ensure_dir dir =
  let rec make d =
    if d <> "" && d <> "." && d <> "/" && not (Sys.file_exists d) then (
      let parent = Filename.dirname d in
      if parent <> d then make parent;
      Sys.mkdir d dir_perm)
  in
  Repo_io.File_io.result (fun () -> make dir)

let save ?path store =
  let path = Option.value path ~default:(default_path ()) in
  let* () = ensure_dir (Filename.dirname path) in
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
