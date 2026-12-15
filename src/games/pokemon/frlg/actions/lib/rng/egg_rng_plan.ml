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
  held_offsets : R.Egg_calibration.side;
  pickup_offsets : R.Egg_calibration.side;
  frame_model : string;
  held_advances : int * int;
  pickup_advances : int * int;
  held_seed : int option;
  pickup_seed : int option;
  attempts : int;
  prep_steps : int;
  prep_repel : bool;
  after_prep : bool;
  held_save : bool;
  hatch_steps : int;
  rare_candies : int;
  iv_candies : int;
  parents : R.Egg_search.parents option;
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

(* A minute either way: a boot offset past it is a wrong table, not timing. *)
let max_boot_offset_ms = 60_000

(* Some 40 rolls of the egg: an untimed check rides ten. *)
let max_prep_steps = 10_000

let range ~where ~default key args =
  let* v = J.list_opt ~where key args in
  match v with
  | None -> Ok default
  | Some [ `Int low; `Int high ] when 0 <= low && low <= high -> Ok (low, high)
  | Some _ -> J.error "%s%s is not [min, max]" where key

(* ["held_seed"], ["pickup_seed"]: a hex seed ("A91A") the search keeps to,
   when a save already holds the held frame or a seed is calibrated. *)
let pinned_seed ~where key args =
  let* text = J.string_opt ~where key args in
  match text with
  | None -> Ok None
  | Some t -> (
      match int_of_string_opt ("0x" ^ String.trim t) with
      | Some seed when seed >= 0 && seed <= W.seed_mask -> Ok (Some seed)
      | _ -> J.error "%s%s is %s, not a 16-bit hex seed" where key t)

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
  else if steps = Daycare_step_route.prep_steps then
    Ok Daycare_step_route.house_route
  else Daycare_step_route.route ~steps

let prep_steps ~where ~after_prep args =
  let* steps =
    W.opt_int ~where ~default:Daycare_step_route.prep_steps ~low:0
      ~high:max_prep_steps "steps" args
  in
  match prep_route ~after_prep ~steps with
  | Ok _ -> Ok steps
  | Error e -> J.error "%ssteps: %s" where e

(* ["<side>_boot_offset_ms"] and ["<side>_ingame_offset"]: the calibration a
   side's misses taught ({!Frlg_rng.Egg_calibration}), on top of the
   console's. *)
let side_offsets ~where ~side args : (R.Egg_calibration.side, _) result =
  let* boot_offset_ms =
    W.opt_int ~where ~default:0 ~low:(-max_boot_offset_ms)
      ~high:max_boot_offset_ms (side ^ "_boot_offset_ms") args
  in
  let+ ingame_offset =
    W.opt_int ~where ~default:0 ~low:(-W.max_ingame_offset)
      ~high:W.max_ingame_offset (side ^ "_ingame_offset") args
  in
  { R.Egg_calibration.boot_offset_ms; ingame_offset }

(* ["rare_candies"]: how many a seed ID or egg search may feed (the fork's
   MAX_RARE_CANDIES, the bag's count; a reset gives them back). 5 when unset;
   a bag stack holds 999 at most. *)
let default_rare_candies = 5
let max_rare_candies = 999

let rare_candies ~where args =
  W.opt_int ~where ~default:default_rare_candies ~low:0 ~high:max_rare_candies
    "rare_candies" args

let hatch_steps ~where args =
  W.opt_int ~where ~default:Egg_hatch_ride.default_max_steps ~low:1
    ~high:max_prep_steps "max_steps" args

(* ["held_save"]: the run's option (yes or no) before the plan's arg. *)
let held_save ~where ~options args =
  match Run_options.find options "held_save" with
  | Some "yes" -> Ok true
  | Some "no" -> Ok false
  | Some other -> J.error "%sheld_save is %s, not yes or no" where other
  | None -> J.bool_or ~where ~default:true "held_save" args

(* ["iv_candies"]: GamePilot's own; 0 (unset): the held phase's egg search
   and its candies as the fork's. *)
let iv_candies ~where args =
  W.opt_int ~where ~default:0 ~low:0 ~high:max_rare_candies "iv_candies" args

let counts ~where args =
  let* hatch = hatch_steps ~where args in
  let* rare = rare_candies ~where args in
  let+ iv = iv_candies ~where args in
  (hatch, rare, iv)

let read ~options ~(fallback : W.trainer_ids) ~default_frame_model ~where args =
  let* phase = phase ~where args in
  let* compatibility = compatibility ~where args in
  let* held_advances =
    range ~where ~default:default_held "held_advances" args
  in
  let* pickup_advances =
    range ~where ~default:default_pickup "pickup_advances" args
  in
  let* held_seed = pinned_seed ~where "held_seed" args in
  let* pickup_seed = pinned_seed ~where "pickup_seed" args in
  let* model = W.frame_model ~default:default_frame_model ~where args in
  let* attempts = W.resolved_attempts ~where ~options args in
  let* held_offsets = side_offsets ~where ~side:"held" args in
  let* pickup_offsets = side_offsets ~where ~side:"pickup" args in
  let* seed_shift =
    W.opt_int ~where ~default:0 ~low:0 ~high:W.max_id "seed_shift" args
  in
  let* seeds = J.string_opt ~where "seeds" args in
  let* species = J.string_opt ~where "egg_species" args in
  let* after_prep = J.bool_or ~where ~default:false "after_prep" args in
  let* prep_steps = prep_steps ~where ~after_prep args in
  let* prep_repel = J.bool_or ~where ~default:false "repel" args in
  let* held_save = held_save ~where ~options args in
  let* hatch_steps, rare_candies, iv_candies = counts ~where args in
  let* parents = Egg_parent_ivs.decode ~where args in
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
    held_offsets;
    pickup_offsets;
    frame_model = model;
    held_advances;
    pickup_advances;
    held_seed;
    pickup_seed;
    attempts;
    prep_steps;
    prep_repel;
    after_prep;
    held_save;
    hatch_steps;
    rare_candies;
    iv_candies;
    parents;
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

(* The pinned seed alone when the table has it, else the whole table. *)
let egg_range ~seeds pin (min_advance, max_advance) :
    (R.Egg_search.range, string) result =
  let all = Array.to_list seeds in
  match pin with
  | None -> Ok { seeds = all; min_advance; max_advance }
  | Some seed when List.mem seed all ->
      Ok { seeds = [ seed ]; min_advance; max_advance }
  | Some seed -> Error (Printf.sprintf "seed %04X is not in the table" seed)

let find_egg p ~seeds =
  let none =
    Printf.sprintf "no shiny egg in %s at held %d..%d, pickup %d..%d" p.seeds
      (fst p.held_advances) (snd p.held_advances) (fst p.pickup_advances)
      (snd p.pickup_advances)
  in
  let* held = egg_range ~seeds p.held_seed p.held_advances in
  let* pickup = egg_range ~seeds p.pickup_seed p.pickup_advances in
  Option.to_result ~none
    (R.Egg_target.find p.compatibility ~tid_xor_sid:(p.tid lxor p.sid) ~held
       ~pickup)

let seed_delay p =
  let+ delays, seeds =
    W.seed_column_of ~seeds:p.seeds ~seed_shift:p.seed_shift
  in
  delay_of ~delays ~seeds

let side_calibrated p model (side : R.Egg_calibration.side) =
  W.calibrated_model
    ~boot_offset_ms:(p.boot_offset_ms + side.boot_offset_ms)
    ~ingame_offset:side.ingame_offset model

(* One side's waits: the console's boot offset plus the side's own. *)
let side_timings p ~delays ~seeds model timing side st =
  let model, calibrations = side_calibrated p model side in
  timed ~delays ~seeds timing model calibrations st

let seed_window p ~seed ~radius =
  let* _, seeds = W.seed_column_of ~seeds:p.seeds ~seed_shift:p.seed_shift in
  let rec row i =
    if i >= Array.length seeds then None
    else if seeds.(i) = seed then Some i
    else row (i + 1)
  in
  match row 0 with
  | None -> Error (Printf.sprintf "seed %04X is not in %s" seed p.seeds)
  | Some i ->
      let first = max 0 (i - radius) in
      let last = min (Array.length seeds - 1) (i + radius) in
      Ok (List.init (last - first + 1) (fun k -> seeds.(first + k)), i - first)

let frame_model p =
  Option.to_result
    ~none:("unknown frame_model " ^ p.frame_model)
    (W.find_frame_model p.frame_model)

let side_of p : R.Egg_calibration_histories.frame -> _ = function
  | Held -> (p.held_offsets, T.egg_held)
  | Pickup -> (p.pickup_offsets, T.egg_pickup)

let side_model p frame =
  let+ model = frame_model p in
  side_calibrated p model (fst (side_of p frame))

let timings p t frame calibrations =
  let* delays, seeds =
    W.seed_column_of ~seeds:p.seeds ~seed_shift:p.seed_shift
  in
  let* model, _ = side_model p frame in
  let _, timing = side_of p frame in
  let st : R.Rng_state.t =
    match frame with Held -> t.egg.held | Pickup -> t.egg.pickup
  in
  timed ~delays ~seeds timing model calibrations st

let target p =
  let* delays, seeds =
    W.seed_column_of ~seeds:p.seeds ~seed_shift:p.seed_shift
  in
  let* model = frame_model p in
  let* egg = find_egg p ~seeds in
  let side = side_timings p ~delays ~seeds model in
  let* held_timings = side T.egg_held p.held_offsets egg.held in
  let+ pickup_timings = side T.egg_pickup p.pickup_offsets egg.pickup in
  { egg; held_timings; pickup_timings }
