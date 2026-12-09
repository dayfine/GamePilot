module J = Json_field
module R = Frlg_rng
module CS = Pokemon_catch.Catch_state

type encounter_method = Grass | Surf | Super_rod

type catch_mode =
  | Throw_only
  | Catch_policy of { policy : CS.policy; config : Battle_catch_steps.config }

type t = {
  encounter_method : encounter_method;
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
let assets = "src/games/pokemon/frlg/assets/"
let encounter_slots = assets ^ "encounter_slots_firered.json"
let default_seeds = "rng_seeds_mgba_sevii_save.json"
let default_frame_model = "mgba"
let column = "Mono / Help / A"
let ( let* ) = Result.bind
let ( let+ ) = J.( let+ )

let default_seeds_for_model m =
  if m = "switch" then "rng_seeds_switch_fr_eng.json" else default_seeds

let frame_model_for_backend b =
  if b = "switch" then "switch" else default_frame_model

let encounter_method_to_string = function
  | Grass -> "grass"
  | Surf -> "surf"
  | Super_rod -> "super_rod"

let encounter_table_kind = function
  | Grass -> "grass"
  | Surf -> "surfing"
  | Super_rod -> "superrod"

let default_catch_config = Battle_catch_steps.default_config

let throw_only_policy (c : Capture_plan.t) : CS.policy =
  let base =
    Battle_catch_steps.spore_ball_policy ~ball_name:c.ball
      ~max_balls:c.max_balls ~max_turns:throw_only_max_turns ()
  in
  { base with status_setter = None; reapply_status = false }

let pick a b = if Option.is_some a then a else b
let load_trainer_ids = Trainer_ids.load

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

(* The fork's WildRng and StaticRng catch every miss (auto_catch, plain ball
   throws) and read its summary to calibrate, whatever the catch: on the
   Switch, so does every catch_mode here. *)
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
  let name = Option.value ~default name in
  if Option.is_some (find_frame_model name) then Ok name
  else J.error "%sframe_model is %s, not mgba or switch" where name

let encounter_method ~where args =
  let* name = J.string_opt ~where "method" args in
  match name with
  | None | Some "grass" -> Ok Grass
  | Some "surf" -> Ok Surf
  | Some "super_rod" -> Ok Super_rod
  | Some other ->
      J.error "%smethod is %s, not grass, surf, or super_rod" where other

(* The sleeper's status move: Spore by default; a plan names another (Stun
   Spore for a foe that would knock the sleeper out on a second switch-in:
   paralysis does not wear off). *)
let status_move ~where ~default args =
  opt_int ~where ~default ~low:1 ~high:4 "status_move" args

(* phase1's wall (e.g. a Lv 100 Blastoise), from the plan's wall_slot. *)
let wall_slot ~where args =
  match J.find "wall_slot" args with
  | None -> Ok None
  | Some _ ->
      let* slot = opt_int ~where ~default:0 ~low:1 ~high:6 "wall_slot" args in
      Ok (Some slot)

let catch_mode ~where ~options (c : Capture_plan.t) args =
  let module B = Battle_catch_steps in
  let wrap p =
    Ok (Catch_policy { policy = p; config = default_catch_config })
  in
  let ball_name = c.ball and max_balls = c.max_balls in
  let* planned = J.string_opt ~where "catch_mode" args in
  match pick (Run_options.find options "catch_mode") planned with
  | None | Some "throw_only" -> Ok Throw_only
  | Some "phase1" ->
      let slots = B.default_phase1_slots in
      let* spore_move = status_move ~where ~default:slots.spore_move args in
      let* wall_slot = wall_slot ~where args in
      wrap
        (B.phase1_policy ~ball_name ~max_balls
           { slots with spore_move; wall_slot })
  | Some "phase2" ->
      let slots = B.default_phase2_slots in
      let* spore_move = status_move ~where ~default:slots.spore_move args in
      wrap (B.phase2_policy ~ball_name ~max_balls { slots with spore_move })
  | Some "spore_ball" -> wrap (B.spore_ball_policy ~ball_name ~max_balls ())
  | Some other ->
      J.error
        "%scatch_mode is %s, not throw_only, phase1, phase2, or spore_ball"
        where other

let resolved_opt_int ~where ~options ~default ~low ~high name args =
  match Run_options.int options name with
  | Some n when n >= low && n <= high -> Ok n
  | _ -> opt_int ~where ~default ~low ~high name args

let resolved_attempts ~where ~options =
  resolved_opt_int ~where ~options ~default:default_attempts ~low:1
    ~high:max_attempts "attempts"

let resolved_cal_ball_row ~where ~options =
  resolved_opt_int ~where ~options ~default:0 ~low:0 ~high:max_cal_ball_row
    "cal_ball_row"

let resolved_id ~where ~options ~fallback name args =
  match (Run_options.int options name, J.find name args, fallback) with
  | Some n, _, _ -> Ok n
  | None, Some _, _ -> opt_int ~where ~default:0 ~low:0 ~high:max_id name args
  | None, None, Some n -> Ok n
  | None, None, None ->
      J.error "%smissing %s (pass --options %s=N, set %s, or set it in %s)"
        where name name (Trainer_ids.env_var name) Trainer_ids.config_file

(* What [read] reads before the record's own fields. *)
type read_first = {
  advance_range : int * int;
  ids : int * int;
  first_capture : Capture_plan.t;
  model : string;
  mode : catch_mode;
}

let read_first ~options ~fallback ~default_frame_model ~where args =
  let* advance_range = advances ~where args in
  let id_of = resolved_id ~where ~options in
  let* tid = id_of ~fallback:fallback.tid "tid" args in
  let* sid = id_of ~fallback:fallback.sid "sid" args in
  let* max_encounters = resolved_attempts ~where ~options args in
  let* capture = Capture_plan.read ~where args in
  let first_capture =
    Capture_plan.apply_options options
      { capture with max_encounters; catches = 1 }
  in
  let* model = frame_model ~default:default_frame_model ~where args in
  let+ mode = catch_mode ~where ~options first_capture args in
  { advance_range; ids = (tid, sid); first_capture; model; mode }

(* The record's fields are read last field first, the order in which the
   decoder that raised read them, so args with two bad fields report the same
   one. *)
let read ~options ~fallback ~default_frame_model ~where args =
  let* f = read_first ~options ~fallback ~default_frame_model ~where args in
  let frame_model = f.model and catch_mode = f.mode in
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
  let+ encounter_method = encounter_method ~where args in
  {
    encounter_method;
    species;
    location;
    tid = fst f.ids;
    sid = snd f.ids;
    seeds = Option.value ~default:(default_seeds_for_model frame_model) seeds;
    boot_offset_ms = 0;
    seed_shift;
    ingame_offset;
    frame_model;
    min_seed_ms;
    min_advance = fst f.advance_range;
    max_advance = snd f.advance_range;
    capture = f.first_capture;
    catch_mode;
    visual_shiny_check;
    cal_ball_row;
  }

let apply_timing_delta ~boot_delta_ms ~ingame_delta t =
  let boot_offset_ms = t.boot_offset_ms + boot_delta_ms
  and ingame_offset = t.ingame_offset + ingame_delta in
  { t with boot_offset_ms; ingame_offset }

let apply_calibration (e : R.Switch_rng_calibration.entry) t =
  let module C = R.Switch_rng_calibration in
  let sequence =
    Frlg_rng.Press_sequence.wild ~super_rod:(t.encounter_method = Super_rod)
  in
  apply_timing_delta ~boot_delta_ms:e.boot_offset_ms
    ~ingame_delta:(C.ingame_offset e sequence)
    { t with seed_shift = (t.seed_shift + e.seed_shift) land seed_mask }

let decode ?(options = Run_options.none) ?(fallback = no_trainer_ids)
    ?(default_frame_model = default_frame_model) =
  Action_args.decode ~action:"wild_rng"
    (read ~options ~fallback ~default_frame_model)

let seed_column_of ~seeds ~seed_shift =
  let* j = Repo_io.Repo_files.read_json (assets ^ seeds) in
  let* db = R.Seeds_database.of_json j in
  let shift s = (s + seed_shift) land seed_mask in
  match
    List.find_opt
      (fun (c : R.Seeds_database.column) -> c.name = column)
      db.columns
  with
  | Some c -> Ok (db.delays, Array.map shift c.seeds)
  | None -> Error (seeds ^ " has no column " ^ column)

let slots t =
  let kind = encounter_table_kind t.encounter_method in
  let* j = Repo_io.Repo_files.read_json encounter_slots in
  let* db = R.Encounters_database.of_json j in
  R.Encounters_database.slots db ~kind ~location:t.location
  |> Option.to_result ~none:("no " ^ kind ^ " slots for " ^ t.location)

let parity_csf_offset ~ingame_offset (m : R.Rng_timings.frame_model) =
  if m.ingame_advances_per_frame > 1.0 then float_of_int (ingame_offset land 1)
  else 0.0

let calibrated_model ~boot_offset_ms ~ingame_offset ?csf_offset
    (m : R.Rng_timings.frame_model) =
  let default = parity_csf_offset ~ingame_offset m in
  let csf = Option.value csf_offset ~default in
  ( { m with fixed_seed_offset_ms = m.fixed_seed_offset_ms + boot_offset_ms },
    {
      R.Rng_timings.no_calibrations with
      csf_offset = csf;
      ingame_offset = float_of_int ingame_offset -. csf;
    } )

let target ?(exclude_targets = []) ?csf_offset t =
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
  let none =
    Printf.sprintf "no shiny %s in %s at advances %d..%d" t.species t.seeds
      t.min_advance t.max_advance
  in
  R.Wild_target.find ~calibrations ~exclude_targets ~min_delay_ms:t.min_seed_ms
    ~super_rod:(t.encounter_method = Super_rod)
    m ~delays ~seeds slots ~species:t.species ~tid_xor_sid:(t.tid lxor t.sid)
    ~min_advance:t.min_advance ~max_advance:t.max_advance
  |> Option.to_result ~none
