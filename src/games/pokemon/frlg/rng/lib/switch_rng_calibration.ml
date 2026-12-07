type press_sequence = Press_sequence.t

type entry = {
  boot_offset_ms : int;
  seed_shift : int;
  ingame_offsets : (press_sequence * int) list;
  csf_offsets : (press_sequence * float) list;
  updated_at : string;
}

type store = (string * entry) list

type miss_observation = {
  target_seed : int;
  observed_seed : int;
  target_advance : int;
  observed_advance : int;
}

let ( let* ) = Result.bind
let format_version = 2
let legacy_version = 1
let config_env = "GAMEPILOT_FRLG_CONFIG"
let calibration_file = "switch_rng_calibration.json"
let seed_mask = 0xffff
let dir_perm = 0o755

let empty_entry =
  {
    boot_offset_ms = 0;
    seed_shift = 0;
    ingame_offsets = [];
    csf_offsets = [];
    updated_at = "";
  }

(* [sequence]'s value in [values], else the one it starts from's. *)
let learned values sequence =
  match List.assoc_opt sequence values with
  | None ->
      Option.bind (Press_sequence.starts_from sequence) (fun s ->
          List.assoc_opt s values)
  | v -> v

let ingame_offset entry sequence =
  Option.value (learned entry.ingame_offsets sequence) ~default:0

(* [offsets] with [sequence]'s set to [value], in {!Press_sequence.all} order. *)
let with_offset offsets sequence value =
  let offset_of s =
    if s = sequence then Some value else List.assoc_opt s offsets
  in
  List.filter_map
    (fun s -> Option.map (fun o -> (s, o)) (offset_of s))
    Press_sequence.all

let with_ingame_offset entry sequence offset =
  {
    entry with
    ingame_offsets = with_offset entry.ingame_offsets sequence offset;
  }

let csf_offset entry sequence = learned entry.csf_offsets sequence

let with_csf_offset entry sequence csf =
  { entry with csf_offsets = with_offset entry.csf_offsets sequence csf }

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
  `Assoc
    ([
       ("boot_offset_ms", `Int e.boot_offset_ms);
       ("seed_shift", `Int e.seed_shift);
       ("ingame_offsets", offsets_json (fun n -> `Int n) e.ingame_offsets);
     ]
    @ csf
    @ [ ("updated_at", `String e.updated_at) ])

(* Version 2: {"version": 2, "consoles": {"console-b": {"boot_offset_ms": 754,
   "seed_shift": 0, "ingame_offsets": {"wild": -22, "static_poke_flute": 3},
   "csf_offsets": {"super_rod": 0.5}, "updated_at": ""}}}. *)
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

(* Version 1: one console-wide in-game offset, the wild RNG runs'; read as the
   ["wild"] offset, and the next save writes version 2. *)
let ingame_offsets_v1 ~ctx fields entry =
  let* offset = int_field ~ctx fields "ingame_offset" in
  Ok (with_ingame_offset entry Wild offset)

let entry_of_json ~version ~ctx = function
  | `Assoc fields ->
      let* boot_offset_ms = int_field ~ctx fields "boot_offset_ms" in
      let* raw_shift = int_field ~ctx fields "seed_shift" in
      let* seed_shift = check_seed_shift ~ctx raw_shift in
      let* updated_at = string_field ~ctx fields "updated_at" in
      let entry = { empty_entry with boot_offset_ms; seed_shift; updated_at } in
      if version = legacy_version then ingame_offsets_v1 ~ctx fields entry
      else
        let* entry = ingame_offsets_v2 ~ctx fields entry in
        csf_offsets ~ctx fields entry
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
  | Some (`Int v) when v = format_version || v = legacy_version -> Ok v
  | Some (`Int v) ->
      Error
        (Printf.sprintf "unsupported calibration version %d (expected %d or %d)"
           v legacy_version format_version)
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

let shift_ingame_offset entry sequence delta =
  with_ingame_offset entry sequence (ingame_offset entry sequence + delta)

let refine_offset ?updated_at sequence entry obs =
  let seed_delta = obs.observed_seed - obs.target_seed in
  let seed_shift = (entry.seed_shift + seed_delta) land seed_mask in
  (* Landing late shortens the in-game wait, landing early lengthens it. *)
  let advance_delta = obs.target_advance - obs.observed_advance in
  let updated_at = Option.value updated_at ~default:entry.updated_at in
  shift_ingame_offset
    { entry with seed_shift; updated_at }
    sequence advance_delta

let refine_timing ?updated_at sequence entry ~boot_delta_ms ~ingame_delta =
  let updated_at = Option.value updated_at ~default:entry.updated_at in
  shift_ingame_offset
    {
      entry with
      boot_offset_ms = entry.boot_offset_ms + boot_delta_ms;
      updated_at;
    }
    sequence ingame_delta

let to_calibrations sequence entry =
  let seed_offset =
    if entry.boot_offset_ms = 0 then 0
    else
      int_of_float
        (Float.round
           (float_of_int entry.boot_offset_ms
           /. Rng_timings.switch.frame_duration_ms))
  in
  {
    Rng_timings.no_calibrations with
    seed_offset;
    ingame_offset = float_of_int (ingame_offset entry sequence);
  }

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

let record_timing_miss ?path ~console_id ?updated_at sequence ~boot_delta_ms
    ~ingame_delta () =
  update_entry ?path ~console_id (fun e ->
      refine_timing ?updated_at sequence e ~boot_delta_ms ~ingame_delta)

let record_csf ?path ~console_id ?updated_at sequence csf =
  update_entry ?path ~console_id (fun e ->
      let updated_at = Option.value updated_at ~default:e.updated_at in
      with_csf_offset { e with updated_at } sequence csf)
