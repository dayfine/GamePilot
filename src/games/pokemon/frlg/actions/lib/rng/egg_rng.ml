module P = Egg_rng_plan

type game_steps = {
  prepare : unit -> bool;
  held : party:int -> (Egg_held_phase.end_, string) result;
  collect_egg : unit -> unit;
  egg_slot : unit -> int option;
  hatch_on_lap : int -> bool;
  check_hatched : timed:bool -> int -> bool;
  log : string -> unit;
}

type end_ =
  | Prepared
  | Prep_failed
  | Held_made
  | Held_failed
  | Shiny
  | Not_shiny
  | No_hatch
  | Party_full
  | Hatched
  | No_egg
  | Pond_shiny

type outcome = { end_ : end_; attempts : int }

(* Lv30: stats pin most IVs to one or two values, and the candies stay under a
   bag's usual stock. *)
let candy_level = 30

let walk_moves ~log moves =
  match
    Daycare_step_route.walk_route
      (Daycare_route_presses.live_game_steps ~log)
      moves
  with
  | Ok _ -> true
  | Error e ->
      log ("Egg RNG prep: " ^ e);
      false

(* The route's steps; with a Max Repel first, the log names where its end
   showed. *)
let prepare ~log (plan : P.plan) =
  match P.prep_route ~after_prep:plan.after_prep ~steps:plan.prep_steps with
  | Error e ->
      log ("Egg RNG prep: " ^ e);
      false
  | Ok moves ->
      if plan.prep_repel then (
        ignore (Roamer_repel.use ~log [ "max-repel" ] : string);
        Egg_presses.close_after_repel ());
      walk_moves ~log moves

(* Rare Candies to {!candy_level} (as the bag allows) so the stats pin the
   IVs, then the summary read again; the Lv5 reading when that fails. The try
   does not save, so the reset gives the candies back. *)
let candied_miss ~log (plan : P.plan) ~slot
    (miss : Rng_miss_calibration.summary_miss) =
  match
    Candy_actions.feed_for_stats ~log ~slot ~species:plan.species
      ~level:miss.observation.level ~max_level:candy_level
  with
  | Error cause ->
      log
        ("Egg RNG: Rare Candies stopped ("
        ^ Pokemon_engine.Failure.cause_to_string cause
        ^ "); the Lv5 reading is searched.");
      miss
  | Ok None ->
      log "Egg RNG: no Rare Candy in the bag; the Lv5 reading is searched.";
      miss
  | Ok (Some _) -> (
      match
        Summary_shiny_check.check_summary ~log ~species:plan.species ~slot
          ~read_miss:true
      with
      | `Not_shiny (Some candied) -> candied
      | `Shiny | `Not_shiny None ->
          log "Egg RNG: the candied summary did not read; Lv5 searched.";
          miss)

let side_args name (s : Frlg_rng.Egg_calibration.side) =
  Printf.sprintf "%s_boot_offset_ms=%d %s_ingame_offset=%d" name
    s.boot_offset_ms name s.ingame_offset

(* The exact args a run used, so the next run's can be set from its log. *)
let log_args ~log (plan : P.plan) =
  log
    (Printf.sprintf
       "Egg RNG args: tid=%d sid=%d seeds=%s seed_shift=%d console \
        boot_offset_ms=%d %s %s"
       plan.tid plan.sid plan.seeds plan.seed_shift plan.boot_offset_ms
       (side_args "held" plan.held_offsets)
       (side_args "pickup" plan.pickup_offsets))

let check_hatched ~log (plan : P.plan) target ~timed slot =
  match
    Summary_shiny_check.check_summary ~log ~species:plan.species ~slot
      ~read_miss:true
  with
  | `Shiny -> true
  | `Not_shiny None ->
      log "Egg RNG: the hatched Pokemon's summary did not read.";
      false
  | `Not_shiny (Some miss) ->
      if timed then (
        Egg_miss_report.log_hatched ~log miss;
        let miss = candied_miss ~log plan ~slot miss in
        Egg_miss_report.log_hatched ~log ~timed:(plan, target) miss)
      else Egg_miss_report.log_hatched ~log miss;
      false

let live_game_steps ~log ?(reset_mode = Rng_reset.Mgba) (plan : P.plan)
    (target : P.target) =
  log ("Egg RNG: " ^ Frlg_rng.Egg_target.describe target.egg ^ ".");
  log_args ~log plan;
  let held ~party =
    let steps =
      Egg_held_phase.live_game_steps ~log ~reset_mode ~party plan target
    in
    Egg_held_phase.run steps ~target_seed:target.egg.held.seed
      ~max_resets:(max 1 plan.attempts)
    |> Result.map fst
  in
  let collect_egg () =
    let t = target.pickup_timings in
    Rng_reset.reset_and_submit ~log reset_mode
      (Wild_rng_steps.title_presses t @ Egg_presses.pickup_presses t);
    Menu_input.mash Wire.B Egg_presses.pickup_mash_ms;
    Menu_input.settle_back ~label:"egg rng pickup" ~log
  in
  let prepare () = prepare ~log plan in
  let egg_slot () =
    List.find_index
      (( = ) (Some Party_species.egg))
      (Party_species.read_all ~log)
    |> Option.map succ
  in
  {
    prepare;
    held;
    collect_egg;
    egg_slot;
    hatch_on_lap = (fun max_steps -> Egg_hatch_ride.ride ~log ~max_steps);
    check_hatched = check_hatched ~log plan target;
    log;
  }

let pickup_attempt steps ~max_steps ~attempt ~total =
  steps.log (Printf.sprintf "Egg RNG pickup (attempt %d/%d)" attempt total);
  steps.collect_egg ();
  match steps.egg_slot () with
  | None -> No_egg
  | Some _ when not (steps.hatch_on_lap max_steps) -> No_hatch
  | Some egg -> if steps.check_hatched ~timed:true egg then Shiny else Not_shiny

let run_pickups steps ~max_steps ~attempts =
  let rec loop n =
    if n > attempts then { end_ = Not_shiny; attempts = n - 1 }
    else
      match pickup_attempt steps ~max_steps ~attempt:n ~total:attempts with
      | Not_shiny -> loop (n + 1)
      | end_ -> { end_; attempts = n }
  in
  loop 1

(* Untimed: the egg's summary is read, with no target to search. *)
let hatch_phase steps (plan : P.plan) =
  match steps.egg_slot () with
  | None -> No_egg
  | Some _ when not (steps.hatch_on_lap plan.hatch_steps) -> No_hatch
  | Some slot ->
      if steps.check_hatched ~timed:false slot then Shiny else Hatched

let run steps (plan : P.plan) ~party =
  match plan.phase with
  | P.Prep ->
      let end_ = if steps.prepare () then Prepared else Prep_failed in
      { end_; attempts = 1 }
  | P.Held -> (
      match steps.held ~party with
      | Ok Egg_held_phase.Committed -> { end_ = Held_made; attempts = 1 }
      | Ok Shiny_at_pond -> { end_ = Pond_shiny; attempts = 1 }
      | Ok Out_of_resets -> { end_ = Held_failed; attempts = plan.attempts }
      | Error e ->
          steps.log ("Egg RNG held phase: " ^ e);
          { end_ = Held_failed; attempts = 1 })
  | P.Pickup when party >= Capture.party_size ->
      { end_ = Party_full; attempts = 0 }
  | P.Pickup ->
      run_pickups steps ~max_steps:plan.hatch_steps
        ~attempts:(max 1 plan.attempts)
  | P.Hatch -> { end_ = hatch_phase steps plan; attempts = 1 }

let failure_code = function
  | Prepared | Held_made | Shiny | Hatched -> None
  | Prep_failed -> Some "egg_rng_prep_failed"
  | Held_failed -> Some "egg_rng_held_failed"
  | Not_shiny -> Some "egg_rng_not_shiny"
  | No_hatch -> Some "egg_rng_no_hatch"
  | Party_full -> Some "egg_rng_party_full"
  | No_egg -> Some "egg_rng_no_egg"
  | Pond_shiny -> Some "egg_rng_pond_shiny"

let message r =
  match r.end_ with
  | Prepared -> "Egg RNG: the step route walked since the drop-off; save next."
  | Prep_failed ->
      "Egg RNG: the step route went wrong (see the log); the count is off."
  | Held_made -> "Egg RNG: held frame hit on the target seed; saved."
  | Held_failed ->
      "Egg RNG: the held phase stopped without a commit (see the log)."
  | Shiny ->
      Printf.sprintf "Egg RNG: the egg hatched shiny (attempt %d)." r.attempts
  | Not_shiny ->
      Printf.sprintf "Egg RNG: no shiny egg after %d attempt(s)." r.attempts
  | No_hatch -> "Egg RNG: the egg did not hatch in the ride's limit."
  | Party_full -> "Egg RNG: the party is full; the egg needs a slot."
  | Hatched -> "Egg RNG: the egg hatched on the lap."
  | No_egg ->
      "Egg RNG: no egg in the party (after a pickup: the held step missed and \
       made none)."
  | Pond_shiny ->
      "Egg RNG: a shiny at the Day Care pond, left to a person; nothing saved."
