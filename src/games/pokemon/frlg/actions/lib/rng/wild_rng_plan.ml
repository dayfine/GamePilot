module J = Json_field
module R = Frlg_rng
module CS = Pokemon_catch.Catch_state

type encounter_method = Grass | Surf | Good_rod | Super_rod

type catch_mode =
  | Throw_only
  | Catch_policy of { policy : CS.policy; config : Battle_catch_steps.config }

type t = {
  encounter_method : encounter_method;
  version : string;
  species : string;
  location : string;
  tid : int;
  sid : int;
  seeds : string;
  boot_offset_ms : int;
  seed_shift : int;
  ingame_offset : int;
  frame_model : string;
  min_seed_ms : int;
  min_advance : int;
  max_advance : int;
  capture : Capture_plan.t;
  catch_mode : catch_mode;
  visual_shiny_check : bool;
  cal_ball_row : int;
}

type trainer_ids = Trainer_ids.t = { tid : int option; sid : int option }

let max_id = 0xffff
let seed_mask = max_id
let default_min_advance = 900
let default_max_advance = 4000
let default_attempts = 1
let max_attempts = 99
let max_ingame_offset = max_attempts
let max_cal_ball_row = 20
let throw_only_max_turns = 80
let no_trainer_ids = Trainer_ids.none
let load_trainer_ids = Trainer_ids.load
let default_catch_config = Battle_catch_steps.default_config
let assets = "src/games/pokemon/frlg/assets/"
let encounter_slots = assets ^ "encounter_slots_firered.json"
let default_seeds = "rng_seeds_mgba_sevii_save.json"
let default_frame_model = "mgba"
let column = "Mono / Help / A"
let pick a b = if Option.is_some a then a else b
let ( let* ) = Result.bind
let ( let+ ) = J.( let+ )

let encounter_slots_for = function
  | "leafgreen" -> assets ^ "encounter_slots_leafgreen.json"
  | _ -> encounter_slots

let default_seeds_for_model ?(version = "firered") m =
  match (m, version) with
  | "switch", "leafgreen" -> "rng_seeds_switch_lg_eng.json"
  | "switch", _ -> "rng_seeds_switch_fr_eng.json"
  | _ -> default_seeds

let version_of_options options =
  match Run_options.find options Census_ledger.game_option with
  | Some "leafgreen" -> "leafgreen"
  | _ -> "firered"

let seeds_or_default ~options m seeds =
  Option.value seeds
    ~default:(default_seeds_for_model ~version:(version_of_options options) m)

let frame_model_for_backend b =
  if b = "switch" then "switch" else default_frame_model

let method_names = function
  | Grass -> ("grass", "grass")
  | Surf -> ("surf", "surfing")
  | Good_rod -> ("good_rod", "goodrod")
  | Super_rod -> ("super_rod", "superrod")

let is_fishing = function Good_rod | Super_rod -> true | Grass | Surf -> false
let encounter_method_to_string m = fst (method_names m)
let encounter_table_kind m = snd (method_names m)

let throw_only_policy (c : Capture_plan.t) : CS.policy =
  let base =
    Catch_policies.spore_ball_policy ~ball_name:c.ball ~max_balls:c.max_balls
      ~max_turns:throw_only_max_turns ()
  in
  { base with status_setter = None; reapply_status = false }

let find_frame_model = function
  | "mgba" -> Some R.Rng_timings.mgba
  | "switch" -> Some R.Rng_timings.switch
  | _ -> None

let opt_int ~where ~default ~low ~high name args =
  match J.find name args with
  | None -> Ok default
  | Some _ ->
      let* n = J.int ~where name args in
      if n >= low && n <= high then Ok n
      else J.error "%s%s is %d, not %d..%d" where name n low high

let visual_shiny_check ~where ~frame_model args =
  match J.find "visual_shiny_check" args with
  | None -> Ok (frame_model = "switch")
  | Some (`Bool b) -> Ok b
  | Some _ -> J.error "%svisual_shiny_check is not a boolean" where

let advances ~where args =
  let* advances = J.list_opt ~where "advances" args in
  match advances with
  | None -> Ok (default_min_advance, default_max_advance)
  | Some [ `Int low; `Int high ] when 0 <= low && low <= high -> Ok (low, high)
  | Some _ -> J.error "%sadvances is not [min, max]" where

let frame_model ?(default = default_frame_model) ~where args =
  let* name = J.string_opt ~where "frame_model" args in
  match Option.value ~default name with
  | ("mgba" | "switch") as n -> Ok n
  | n -> J.error "%sframe_model is %s, not mgba or switch" where n

let encounter_method ~where args =
  let* name = J.string_opt ~where "method" args in
  match name with
  | None | Some "grass" -> Ok Grass
  | Some "surf" -> Ok Surf
  | Some "good_rod" -> Ok Good_rod
  | Some "super_rod" -> Ok Super_rod
  | Some other ->
      J.error "%smethod is %s, not grass, surf, good_rod, or super_rod" where
        other

let version ~where ~options args =
  let* planned = J.string_opt ~where "version" args in
  let opt = Run_options.find options in
  match pick planned (pick (opt "version") (opt Census_ledger.game_option)) with
  | None | Some "firered" -> Ok "firered"
  | Some "leafgreen" -> Ok "leafgreen"
  | Some other ->
      J.error "%sversion is %s, not firered or leafgreen" where other

let catch_mode ~where ~options (c : Capture_plan.t) args =
  let wrap p =
    Ok (Catch_policy { policy = p; config = Battle_catch_steps.config_for p })
  in
  let ball_name = c.ball and max_balls = c.max_balls in
  let* planned = J.string_opt ~where "catch_mode" args in
  match pick (Run_options.find options "catch_mode") planned with
  | None | Some "throw_only" -> Ok Throw_only
  | Some "phase1" ->
      let* slots = Catch_slots.phase1 ~where args in
      let* bag = Catch_medicines.bag_of_args ~where args in
      wrap (Catch_policies.phase1_policy ~ball_name ~max_balls ~bag slots)
  | Some "phase2" ->
      let* slots = Catch_slots.phase2 ~where args in
      wrap (Catch_policies.phase2_policy ~ball_name ~max_balls slots)
  | Some "spore_ball" ->
      wrap (Catch_policies.spore_ball_policy ~ball_name ~max_balls ())
  | Some other ->
      J.error
        "%scatch_mode is %s, not throw_only, phase1, phase2, or spore_ball"
        where other

let opt_or ~where ~options ~default ~low ~high name args =
  match Run_options.int options name with
  | Some n when n >= low && n <= high -> Ok n
  | _ -> opt_int ~where ~default ~low ~high name args

let resolved_attempts ~where ~options =
  opt_or ~where ~options ~default:default_attempts ~low:1 ~high:max_attempts
    "attempts"

let resolved_cal_ball_row ~where ~options =
  opt_or ~where ~options ~default:0 ~low:0 ~high:max_cal_ball_row "cal_ball_row"

let resolved_id ~where ~options ~fallback name args =
  match (Run_options.int options name, J.find name args, fallback) with
  | Some n, _, _ -> Ok n
  | None, Some _, _ -> opt_int ~where ~default:0 ~low:0 ~high:max_id name args
  | None, None, Some n -> Ok n
  | None, None, None ->
      J.error "%smissing %s (pass --options %s=N, set %s, or set it in %s)"
        where name name (Trainer_ids.env_var name) Trainer_ids.config_file

let read_first ~options ~fallback ~default_frame_model ~where args =
  let* advance_range = advances ~where args in
  let id_of = resolved_id ~where ~options in
  let* tid = id_of ~fallback:fallback.tid "tid" args in
  let* sid = id_of ~fallback:fallback.sid "sid" args in
  let* max_encounters = resolved_attempts ~where ~options args in
  let* c = Capture_plan.read ~where args in
  let c =
    Capture_plan.apply_options options { c with max_encounters; catches = 1 }
  in
  let* model = frame_model ~default:default_frame_model ~where args in
  let+ mode = catch_mode ~where ~options c args in
  (advance_range, (tid, sid), c, model, mode)

(* Fields are read last first: of two bad fields, the later one is reported. *)
let read ~options ~fallback ~default_frame_model ~where args =
  let* advance_range, ids, capture, frame_model, catch_mode =
    read_first ~options ~fallback ~default_frame_model ~where args
  in
  let opt = opt_int ~where ~default:0 in
  let* cal_ball_row = resolved_cal_ball_row ~where ~options args in
  let* visual_shiny_check = visual_shiny_check ~where ~frame_model args in
  let* ingame_offset =
    opt ~low:(-max_ingame_offset) ~high:max_ingame_offset "ingame_offset" args
  in
  let* seed_shift = opt ~low:0 ~high:max_id "seed_shift" args in
  let* min_seed_ms = opt ~low:0 ~high:max_int "min_seed_ms" args in
  let* seeds = J.string_opt ~where "seeds" args in
  let* location = J.string ~where "location" args in
  let* species = J.string ~where "species" args in
  let* version = version ~where ~options args in
  let+ encounter_method = encounter_method ~where args in
  {
    encounter_method;
    version;
    species;
    location;
    tid = fst ids;
    sid = snd ids;
    seeds =
      Option.value seeds ~default:(default_seeds_for_model ~version frame_model);
    boot_offset_ms = 0;
    seed_shift;
    ingame_offset;
    frame_model;
    min_seed_ms;
    min_advance = fst advance_range;
    max_advance = snd advance_range;
    capture;
    catch_mode;
    visual_shiny_check;
    cal_ball_row;
  }

let apply_timing_delta ~boot_delta_ms ~ingame_delta t =
  let boot_offset_ms = t.boot_offset_ms + boot_delta_ms
  and ingame_offset = t.ingame_offset + ingame_delta in
  { t with boot_offset_ms; ingame_offset }

let apply_calibration (e : R.Switch_rng_calibration.entry) t =
  let seq = R.Press_sequence.wild ~fishing:(is_fishing t.encounter_method) in
  let ingame = R.Switch_rng_calibration.ingame_offset ~location:t.location in
  apply_timing_delta ~boot_delta_ms:e.boot_offset_ms
    ~ingame_delta:(ingame e seq)
    { t with seed_shift = (t.seed_shift + e.seed_shift) land seed_mask }

let decode ?(options = Run_options.none) ?(fallback = no_trainer_ids)
    ?(default_frame_model = default_frame_model) =
  Action_args.decode ~action:"wild_rng"
    (read ~options ~fallback ~default_frame_model)

let read_json_with path decode =
  Result.bind (Repo_io.Repo_files.read_json path) decode

let seed_column_of ~seeds ~seed_shift =
  let* db = read_json_with (assets ^ seeds) R.Seeds_database.of_json in
  let shift s = (s + seed_shift) land seed_mask in
  let is_col (c : R.Seeds_database.column) = c.name = column in
  match List.find_opt is_col db.columns with
  | Some c -> Ok (db.delays, Array.map shift c.seeds)
  | None -> Error (seeds ^ " has no column " ^ column)

let slots t =
  let kind = encounter_table_kind t.encounter_method in
  let path = encounter_slots_for t.version in
  let* db = read_json_with path R.Encounters_database.of_json in
  R.Encounters_database.slots db ~kind ~location:t.location
  |> Option.to_result ~none:("no " ^ kind ^ " slots for " ^ t.location)

let parity_csf_offset ~ingame_offset (m : R.Rng_timings.frame_model) =
  if m.ingame_advances_per_frame > 1.0 then float_of_int (ingame_offset land 1)
  else 0.0

let calibrated_model ~boot_offset_ms ~ingame_offset ?csf_offset
    (m : R.Rng_timings.frame_model) =
  let csf_offset =
    Option.value csf_offset ~default:(parity_csf_offset ~ingame_offset m)
  in
  let fixed_seed_offset_ms = m.fixed_seed_offset_ms + boot_offset_ms in
  let ingame_offset = float_of_int ingame_offset -. csf_offset in
  ( { m with fixed_seed_offset_ms },
    { R.Rng_timings.no_calibrations with csf_offset; ingame_offset } )

let no_target t =
  Printf.sprintf "no shiny %s in %s at advances %d..%d" t.species t.seeds
    t.min_advance t.max_advance

let target ?(exclude_targets = []) ?advance_parity ?csf_offset t =
  let* delays, seeds = seed_column_of ~seeds:t.seeds ~seed_shift:t.seed_shift in
  let* slots = slots t in
  let* raw =
    find_frame_model t.frame_model
    |> Option.to_result ~none:("unknown frame_model " ^ t.frame_model)
  in
  let m, calibrations =
    calibrated_model ~boot_offset_ms:t.boot_offset_ms
      ~ingame_offset:t.ingame_offset ?csf_offset raw
  in
  R.Wild_target.find ~calibrations ~exclude_targets ~min_delay_ms:t.min_seed_ms
    ?advance_parity
    ~super_rod:(t.encounter_method = Super_rod)
    ~fishing:(is_fishing t.encounter_method)
    m ~delays ~seeds slots ~species:t.species ~tid_xor_sid:(t.tid lxor t.sid)
    ~min_advance:t.min_advance ~max_advance:t.max_advance
  |> Option.to_result ~none:(no_target t)
