module J = Json_field
module R = Frlg_rng
module T = Frlg_rng.Rng_timings
module W = Wild_rng_plan

type phase = Prep | Held | Pickup | Hatch

type plan = {
  phase : phase;
  species : string;
  compatibility : R.Egg_search.compatibility;
  tid : int;
  sid : int;
  seeds : string;
  boot_offset_ms : int;
  seed_shift : int;
  ingame_offset : int;
  frame_model : string;
  held_advances : int * int;
  pickup_advances : int * int;
  attempts : int;
  prep_steps : int;
  prep_repel : bool;
  after_prep : bool;
  hatch_steps : int;
}

type target = { egg : R.Egg_target.t; held_timings : T.t; pickup_timings : T.t }

let ( let* ) = Result.bind
let ( let+ ) = J.( let+ )

(* The fork's minimums are 500 and 700 total advances; these leave room for
   the presses' fixed durations on the Switch. *)
let held_min = 600
let held_max = 4000
let pickup_min = 2000
let pickup_max = 6000
let default_held = (held_min, held_max)
let default_pickup = (pickup_min, pickup_max)

(* Some 40 rolls of the egg: an untimed check rides ten. *)
let max_prep_steps = 10_000

let range ~where ~default key args =
  let* v = J.list_opt ~where key args in
  match v with
  | None -> Ok default
  | Some [ `Int low; `Int high ] when 0 <= low && low <= high -> Ok (low, high)
  | Some _ -> J.error "%s%s is not [min, max]" where key

let phase ~where args =
  let* name = J.string ~where "phase" args in
  match name with
  | "prep" -> Ok Prep
  | "held" -> Ok Held
  | "pickup" -> Ok Pickup
  | "hatch" -> Ok Hatch
  | other ->
      J.error "%sphase is %s, not prep, held, pickup or hatch" where other

let compatibility ~where args =
  let* name = J.string_opt ~where "compatibility" args in
  match Option.value ~default:"low" name with
  | "low" -> Ok R.Egg_search.Low
  | "medium" -> Ok R.Egg_search.Medium
  | "high" -> Ok R.Egg_search.High
  | other ->
      J.error "%scompatibility is %s, not low, medium or high" where other

let prep_route ~after_prep ~steps =
  if after_prep then Daycare_step_route.route_on ~steps
  else Daycare_step_route.route ~steps

let prep_steps ~where ~after_prep args =
  let* steps =
    W.opt_int ~where ~default:Daycare_step_route.prep_steps ~low:0
      ~high:max_prep_steps "steps" args
  in
  match prep_route ~after_prep ~steps with
  | Ok _ -> Ok steps
  | Error e -> J.error "%ssteps: %s" where e

let read ~options ~(fallback : W.trainer_ids) ~default_frame_model ~where args =
  let* phase = phase ~where args in
  let* compatibility = compatibility ~where args in
  let* held_advances =
    range ~where ~default:default_held "held_advances" args
  in
  let* pickup_advances =
    range ~where ~default:default_pickup "pickup_advances" args
  in
  let* model = W.frame_model ~default:default_frame_model ~where args in
  let* attempts = W.resolved_attempts ~where ~options args in
  let* ingame_offset =
    W.opt_int ~where ~default:0 ~low:(-W.max_ingame_offset)
      ~high:W.max_ingame_offset "ingame_offset" args
  in
  let* seed_shift =
    W.opt_int ~where ~default:0 ~low:0 ~high:W.max_id "seed_shift" args
  in
  let* seeds = J.string_opt ~where "seeds" args in
  let* species = J.string_opt ~where "egg_species" args in
  let* after_prep = J.bool_or ~where ~default:false "after_prep" args in
  let* prep_steps = prep_steps ~where ~after_prep args in
  let* prep_repel = J.bool_or ~where ~default:false "repel" args in
  let* hatch_steps =
    W.opt_int ~where ~default:Egg_hatch_ride.default_max_steps ~low:1
      ~high:max_prep_steps "max_steps" args
  in
  let* sid = W.resolved_id ~where ~options ~fallback:fallback.sid "sid" args in
  let+ tid = W.resolved_id ~where ~options ~fallback:fallback.tid "tid" args in
  {
    phase;
    species = Option.value ~default:"egg" species;
    compatibility;
    tid;
    sid;
    seeds = Option.value ~default:(W.default_seeds_for_model model) seeds;
    boot_offset_ms = 0;
    seed_shift;
    ingame_offset;
    frame_model = model;
    held_advances;
    pickup_advances;
    attempts;
    prep_steps;
    prep_repel;
    after_prep;
    hatch_steps;
  }

let decode ?(options = Run_options.none) ?(fallback = W.no_trainer_ids)
    ?(default_frame_model = W.default_frame_model) args =
  Action_args.decode ~action:"egg_rng"
    (read ~options ~fallback ~default_frame_model)
    args

let apply_calibration (entry : R.Switch_rng_calibration.entry) p =
  {
    p with
    boot_offset_ms = p.boot_offset_ms + entry.boot_offset_ms;
    seed_shift = (p.seed_shift + entry.seed_shift) land W.seed_mask;
  }

(* The first row's delay for [seed]. *)
let delay_of ~delays ~seeds seed =
  let rec go i =
    if i >= Array.length seeds then None
    else if seeds.(i) = seed then Some delays.(i)
    else go (i + 1)
  in
  go 0

let timed ~delays ~seeds timing model calibrations (st : R.Rng_state.t) =
  match delay_of ~delays ~seeds st.seed with
  | None -> Error (Printf.sprintf "seed %04X is not in the table" st.seed)
  | Some seed_delay_ms ->
      timing model ~seed_delay_ms ~advances:st.advance ~use_teachy_tv:false
        calibrations

let egg_range ~seeds (min_advance, max_advance) : R.Egg_search.range =
  { seeds = Array.to_list seeds; min_advance; max_advance }

let find_egg p ~seeds =
  let none =
    Printf.sprintf "no shiny egg in %s at held %d..%d, pickup %d..%d" p.seeds
      (fst p.held_advances) (snd p.held_advances) (fst p.pickup_advances)
      (snd p.pickup_advances)
  in
  Option.to_result ~none
    (R.Egg_target.find p.compatibility ~tid_xor_sid:(p.tid lxor p.sid)
       ~held:(egg_range ~seeds p.held_advances)
       ~pickup:(egg_range ~seeds p.pickup_advances))

let target p =
  let* delays, seeds =
    W.seed_column_of ~seeds:p.seeds ~seed_shift:p.seed_shift
  in
  let* model =
    Option.to_result
      ~none:("unknown frame_model " ^ p.frame_model)
      (W.find_frame_model p.frame_model)
  in
  let model, calibrations =
    W.calibrated_model ~boot_offset_ms:p.boot_offset_ms
      ~ingame_offset:p.ingame_offset model
  in
  let* egg = find_egg p ~seeds in
  let timed = timed ~delays ~seeds in
  let* held_timings = timed T.egg_held model calibrations egg.held in
  let+ pickup_timings = timed T.egg_pickup model calibrations egg.pickup in
  { egg; held_timings; pickup_timings }
