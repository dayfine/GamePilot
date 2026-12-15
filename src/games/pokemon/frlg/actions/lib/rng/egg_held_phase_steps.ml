(* The live held phase of EggRng (PokemonFRLG_EggRng.cpp): its steps on the
   console, and its target from the plan. *)

module P = Egg_held_phase
module MS = Frlg_rng.Rng_miss_search
module EM = Frlg_rng.Egg_miss_search
module Refine = Egg_calibration_refine

let ( let* ) = Result.bind

(* The pond seed ID's frame model and search target. *)
let pond_search (p : Egg_rng_plan.plan) ~seed ~advance =
  let* delay_of = Egg_rng_plan.seed_delay p in
  let* delay_ms =
    Option.to_result
      ~none:(Printf.sprintf "seed %04X not in %s" seed p.seeds)
      (delay_of seed)
  in
  let* model =
    Option.to_result
      ~none:("unknown frame_model " ^ p.frame_model)
      (Wild_rng_plan.find_frame_model p.frame_model)
  in
  Ok
    ( model,
      {
        Rng_miss_searcher.seeds = p.seeds;
        seed_shift = p.seed_shift;
        seed;
        delay_ms;
        advance;
      } )

let pond_seed_id ~log ~reset_mode ~walk ~from_last ~party ~started plan ~seed
    ~advance () =
  let* model, pond = pond_search plan ~seed ~advance in
  Egg_seed_id_steps.identify ~log ~reset_mode ~walk ~from_last ~party
    ~started_at:(fun () -> !started)
    model pond ()

let base_stats (plan : Egg_rng_plan.plan) =
  Result.to_option (Frlg_rng.Base_stats.load ())
  |> Fun.flip Option.bind (fun db -> Frlg_rng.Base_stats.find db plan.species)

let iv_read (plan : Egg_rng_plan.plan) : Egg_iv_read.t option =
  if plan.iv_candies <= 0 then None
  else
    Option.map
      (fun (e : Frlg_rng.Base_stats.entry) ->
        { Egg_iv_read.base = e.base; max_candies = plan.iv_candies })
      (base_stats plan)

let target_of (plan : Egg_rng_plan.plan) (target : Egg_rng_plan.target) ~commit
    =
  let held = target.egg.held in
  let* seed_values, seed_position =
    Egg_rng_plan.seed_window plan ~seed:held.seed
      ~radius:Egg_seed_id.seed_radius
  in
  let* model, calibrations =
    Egg_rng_plan.side_model plan Frlg_rng.Egg_calibration_histories.Held
  in
  Ok
    ( {
        P.seed = held.seed;
        advance = held.advance;
        seed_values;
        seed_position;
        model;
        rare_candies = plan.rare_candies;
        commit;
        iv_read = iv_read plan;
      },
      calibrations )

(* The fork's DaycareManWatcher, after leave_pokecenter's 2.5 s. *)
let man_timeout_ms = 5000

let egg_waiting () =
  Effects.with_probes Frlg_readers.Daycare_man.probes (fun () ->
      Effects.await ~timeout_ms:man_timeout_ms
        Frlg_readers.Daycare_man.egg_waiting
      <> Effects.Timeout)

let save ~log () =
  Result.map_error Pokemon_engine.Failure.cause_to_string
    (Game_save.save_game ~log ())

let read_egg ~log ~species ~slot () =
  match
    Summary_shiny_check.check_summary ~log ~species ~slot ~read_miss:true
  with
  | `Shiny -> P.Hatched_shiny
  | `Not_shiny None -> P.Hatch_unread "it did not read"
  | `Not_shiny (Some (m : Rng_miss_calibration.summary_miss)) ->
      P.Hatched m.observation

let candies ~log ~species ~slot : Refine.game_steps =
  let c = Rng_candy_refinement.live_game_steps ~log ~species in
  {
    use_rare_candy = (fun () -> c.use_rare_candy ~slot);
    read_again =
      (fun () ->
        Option.map
          (fun (m : Rng_miss_calibration.summary_miss) -> m.observation)
          (c.read_miss ~slot));
    log;
  }

(* The fork's search, on our egg searcher, with the plan's parents' IVs
   (inherited stats free when it gives none). *)
let egg_search ~log (plan : Egg_rng_plan.plan) entry ~held ~pickup obs =
  match entry with
  | None ->
      log ("Egg RNG: no base stats for " ^ plan.species ^ "; no egg search.");
      []
  | Some base_stats ->
      EM.search ~base_stats ~compatibility:plan.compatibility
        ?parents:plan.parents ~tid:plan.tid ~sid:plan.sid ~held ~pickup obs

let indistinguishable (plan : Egg_rng_plan.plan) entry hits =
  match entry with
  | None -> true
  | Some (e : Frlg_rng.Base_stats.entry) ->
      Refine.indistinguishable ~gender_threshold:e.gender_threshold
        ?parents:plan.parents hits

(* The fork's MINUS press, 200 ms then 800 ms: on the bike for the hatch. *)
let bike_hold_ms = 200
let bike_release_ms = 800

let bike_on =
  [
    Menu_input.hold ~hold_ms:bike_hold_ms ~cooldown_ms:bike_release_ms
      Wire.Select;
  ]

let hatch ~log (plan : Egg_rng_plan.plan) ~on_steps =
  ignore (Effects.submit bike_on : Wire.batch_done);
  Egg_hatch_ride.ride ~log ~on_steps ~max_steps:plan.hatch_steps ()

let show_counters (plan : Egg_rng_plan.plan)
    (side : Frlg_rng.Egg_calibration.side) items =
  Watch_report.counters
    (items
    @ [
        Egg_rng_counters.boot_offset (plan.boot_offset_ms + side.boot_offset_ms);
      ])

let reset ~log ~reset_mode ~started plan target calibrations =
  let* t =
    Egg_rng_plan.timings plan target Frlg_rng.Egg_calibration_histories.Held
      calibrations
  in
  Rng_reset.reset_and_submit ~log reset_mode
    (Wild_rng_steps.title_presses t @ Egg_presses.held_presses t);
  started := Effects.now ();
  Ok ()

let live_game_steps ~log ~reset_mode ~party (plan : Egg_rng_plan.plan)
    (target : Egg_rng_plan.target) =
  let started = ref 0. in
  let egg_slot = party + 2 in
  let entry = base_stats plan in
  {
    P.reset = reset ~log ~reset_mode ~started plan target;
    leave_house = Egg_presses.leave_pokecenter ~log;
    egg_waiting;
    identify_seed =
      pond_seed_id ~log ~reset_mode ~walk:Egg_pond_walk.daycare_to_pond
        ~from_last:0 ~party ~started plan ~seed:target.egg.held.seed
        ~advance:target.egg.held.advance;
    return_to_man = Egg_pond_walk.return_to_man ~log;
    save = save ~log;
    take_egg =
      (fun () ->
        Egg_presses.untimed_pickup ~log ();
        Effects.now () -. !started);
    hatch = hatch ~log plan;
    read_egg = read_egg ~log ~species:plan.species ~slot:egg_slot;
    candies = candies ~log ~species:plan.species ~slot:egg_slot;
    egg_search = egg_search ~log plan entry;
    indistinguishable = indistinguishable plan entry;
    return_to_save =
      (fun () ->
        Result.map_error Pokemon_engine.Failure.cause_to_string
          (Soft_reset.return_to_save ~log ()));
    show_counters = show_counters plan plan.held_offsets;
    log;
  }
