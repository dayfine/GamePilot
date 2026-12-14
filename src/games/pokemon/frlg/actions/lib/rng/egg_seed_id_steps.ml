(* The live seed ID of EggRng::reset_and_check_seed (PokemonFRLG_EggRng.cpp). *)

module P = Egg_rng_plan
module S = Rng_miss_searcher
module Id = Egg_seed_id
module CR = Pokemon_catch.Catch_runner

let pond_location = "four_island"
let ball = "ultra-ball"
let max_balls = 10
let ( let* ) = Result.bind

let pond_slots () =
  let* j = Repo_io.Repo_files.read_json Wild_rng_plan.encounter_slots in
  let* db = Frlg_rng.Encounters_database.of_json j in
  Frlg_rng.Encounters_database.slots db ~kind:"surfing" ~location:pond_location
  |> Option.to_result ~none:("no surfing slots for " ^ pond_location)

let load ~log (plan : P.plan) ~slots ~seed ~delay_ms ~species ~estimate =
  let target : S.target =
    {
      seeds = plan.seeds;
      seed_shift = plan.seed_shift;
      seed;
      delay_ms;
      advance = estimate;
    }
  in
  match
    S.load ~species ~encounter:(Wild { slots; super_rod = false }) target
  with
  | Ok t -> Some t
  | Error e ->
      log ("Egg RNG seed ID: " ^ e);
      None

let search ~log (plan : P.plan) ~target_seed =
  let* slots = pond_slots () in
  let* delay_of = P.seed_delay plan in
  let* delay_ms =
    Option.to_result
      ~none:(Printf.sprintf "seed %04X not in %s" target_seed plan.seeds)
      (delay_of target_seed)
  in
  let load = load ~log plan ~slots ~seed:target_seed ~delay_ms in
  let hits ~species ~estimate obs =
    match load ~species ~estimate with
    | None -> []
    | Some t ->
        S.search ~seed_radius:Id.seed_radius
          ~max_advances_radius:Id.max_advances_radius t
          ~advances_radius:Id.wild_advances_radius obs
  in
  let narrow ~species obs hits =
    match load ~species ~estimate:0 with
    | None -> []
    | Some t -> S.refine t obs hits
  in
  Ok { Id.hits; narrow }

let reading_of ~log ~slot =
  match
    Summary_shiny_check.check_summary ~log ~species:"pond" ~slot ~read_miss:true
  with
  | `Shiny -> Id.Shiny_wild
  | `Not_shiny None -> Id.Not_caught "the caught Pokémon's Summary did not read"
  | `Not_shiny (Some (m : Rng_miss_calibration.summary_miss)) ->
      Id.Caught
        { slot; reading = { species = m.species; observation = m.observation } }

let policy ~log =
  match Wild_calibration_catch.policy ~log ~ball ~species:(fun () -> None) with
  | Some p -> p
  | None -> Catch_policies.spore_ball_policy ~ball_name:ball ~max_balls ()

let catch_steps ~log ~reset_mode =
  let policy = policy ~log in
  Rng_calibrated_steps.make_policy_catch ~log ~reset_mode ~species:"pond"
    ~find_encounter:Wild_rng_steps.battle_shows ~visual_shiny_check:true
    ~on_miss:(fun ~party:_ -> ())
    ~config:(Battle_catch_steps.config_for policy)
    ~adapt:(fun () -> Fun.id)
    ~policy

let shiny_intro (pc : Wild_rng.policy_catch_steps) =
  match pc.detect_shiny with
  | None -> false
  | Some detect ->
      (detect ()).verdict = Frlg_readers.Shiny_encounter_reader.Shiny

let catch ~log ~reset_mode ~party () =
  let pc = catch_steps ~log ~reset_mode in
  if not (pc.find_encounter ()) then Id.No_battle
  else if shiny_intro pc then (
    pc.hand_over "a shiny at the Day Care pond";
    Id.Shiny_wild)
  else
    match pc.catch_battle () with
    | CR.Caught _ when pc.finish_catch Capture.Party ->
        reading_of ~log ~slot:(party + 1)
    | CR.Caught _ -> Id.Not_caught "the dialogs after the catch did not end"
    | _ -> Id.Not_caught "the catch did not catch"

let make ~log ~reset_mode ~walk ~from_last ~party ~started_at =
  let attempt = ref 0 in
  let rng_wait () =
    let wait_ms = Wild_rng_steps.fishing_rng_wait_ms ~reset:!attempt in
    incr attempt;
    if wait_ms > 0 then
      ignore (Effects.submit [ Wire.Wait { wait_ms } ] : Wire.batch_done)
  in
  let candy ~species = Rng_candy_refinement.live_game_steps ~log ~species in
  {
    Id.walk_to_pond =
      (fun () -> ignore (Egg_pond_walk.walk_and_surf ~log walk () : bool));
    rng_wait;
    sweet_scent = Sweet_scent_use.use ~log ~from_last;
    elapsed_ms = (fun () -> Effects.now () -. started_at ());
    catch = catch ~log ~reset_mode ~party;
    use_rare_candy =
      (fun ~species ~slot -> (candy ~species).use_rare_candy ~slot);
    read_again =
      (fun ~species ~slot ->
        Option.map
          (fun (m : Rng_miss_calibration.summary_miss) -> m.observation)
          ((candy ~species).read_miss ~slot));
    log;
  }

(* The fork's MAX_RARE_CANDIES is an option, 0 by default; a pond seed ID here
   may use this many. *)
let pond_rare_candies = 5

let identify ~log ~reset_mode ~walk ~from_last ~party ~started_at
    (plan : P.plan) ~seed ~advances () =
  match
    ( search ~log plan ~target_seed:seed,
      Wild_rng_plan.find_frame_model plan.frame_model )
  with
  | Error e, _ -> Error e
  | Ok _, None -> Error ("unknown frame_model " ^ plan.frame_model)
  | Ok search, Some model ->
      let steps = make ~log ~reset_mode ~walk ~from_last ~party ~started_at in
      Id.run steps search model ~advances ~max_rare_candies:pond_rare_candies
