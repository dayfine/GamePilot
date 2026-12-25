(* The live seed check of the egg RNG's reset (PokemonFRLG_EggRng.cpp). *)

module S = Rng_miss_searcher
module Id = Egg_seed_id
module CR = Pokemon_catch.Catch_runner

let pond_location = "four_island"
let ball = "ultra-ball"

(* Luxury Balls last: they are kept for shinies. A hit's save keeps the bag as
   the check left it, so a Master Ball is never one of these. *)
let other_balls =
  [
    "great-ball";
    "poke-ball";
    "premier-ball";
    "timer-ball";
    "repeat-ball";
    "net-ball";
    "nest-ball";
    "dive-ball";
    "luxury-ball";
  ]

let max_balls = 10
let ( let* ) = Result.bind

let pond_slots () =
  let* j = Repo_io.Repo_files.read_json Wild_rng_plan.encounter_slots in
  let* db = Frlg_rng.Encounters_database.of_json j in
  Frlg_rng.Encounters_database.slots db ~kind:"surfing" ~location:pond_location
  |> Option.to_result ~none:("no surfing slots for " ^ pond_location)

let searched t obs =
  S.search ~seed_radius:Id.seed_radius
    ~max_advances_radius:Id.max_advances_radius t
    ~advances_radius:Id.wild_advances_radius obs

(* The pond's search near [estimate]: the target with its advance. *)
let search_near ~log (target : S.target) slots ~species ~estimate obs =
  let encounter = S.Wild { slots; super_rod = false } in
  match S.load ~species ~encounter { target with advance = estimate } with
  | Error e ->
      log ("Egg RNG seed ID: " ^ e);
      None
  | Ok t -> Some (t, searched t obs)

let search ~log target : (Id.search, string) result =
  Result.map (search_near ~log target) (pond_slots ())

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
  match
    Wild_calibration_catch.policy ~log ~ball ~species:(fun () -> None) ()
  with
  | Some p -> p
  | None -> Catch_policies.spore_ball_policy ~ball_name:ball ~max_balls ()

let catch_steps ~log ~reset_mode =
  let policy = policy ~log in
  Rng_calibrated_steps.make_policy_catch ~log ~reset_mode ~species:"pond"
    ~find_encounter:Wild_rng_steps.battle_shows ~visual_shiny_check:true
    ~on_miss:(fun ~party:_ -> None)
    ~config:
      {
        (Battle_catch_steps.config_for policy) with
        ball = Named_or other_balls;
      }
    ~adapt:(fun () -> Fun.id)
    ~policy ()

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
    match pc.catch_battle ~shiny:false with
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
  {
    Id.walk_to_pond = Egg_pond_walk.walk_and_surf ~log walk;
    rng_wait;
    sweet_scent = Sweet_scent_use.use ~log ~from_last;
    elapsed_ms = (fun () -> Effects.now () -. started_at ());
    catch = catch ~log ~reset_mode ~party;
    candy_steps = Rng_candy_refinement.live_game_steps ~log;
    log;
  }

(* The fork's Rare Candy option is 0 by default; a pond seed ID here may use
   this many. *)
let pond_rare_candies = 5

let identify ~log ~reset_mode ~walk ~from_last ~party ~started_at model target
    () =
  let* search = search ~log target in
  let steps = make ~log ~reset_mode ~walk ~from_last ~party ~started_at in
  Id.run steps search model ~advances:target.S.advance
    ~max_rare_candies:pond_rare_candies
