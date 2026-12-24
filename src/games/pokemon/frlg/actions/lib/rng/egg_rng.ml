module P = Egg_rng_plan
module Hist = Egg_history_persistence

type game_steps = {
  prepare : unit -> bool;
  held : party:int -> (Egg_held_phase.end_, string) result;
  pickup : party:int -> (Egg_pickup_phase.end_ * int, string) result;
  egg_slot : unit -> int option;
  hatch_on_lap : int -> bool;
  check_hatched : int -> bool;
  log : string -> unit;
}

type end_ =
  | Prepared
  | Prep_failed
  | Held_made
  | Held_logged
  | Held_failed
  | Shiny
  | Not_shiny
  | No_hatch
  | Party_full
  | Hatched
  | Ivs_logged
  | No_egg
  | Pond_shiny
  | Target_not_shiny
  | Pickup_failed
  | Held_missed of Frlg_rng.Rng_calibration_history.state

type outcome = { end_ : end_; attempts : int }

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

(* The route's steps, each leg ended by a wall or tapped. *)
let prepare ~log (plan : P.plan) =
  match P.prep_route ~after_prep:plan.after_prep ~steps:plan.prep_steps with
  | Error e ->
      log ("Egg RNG prep: " ^ e);
      false
  | Ok moves -> walk_moves ~log moves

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

(* The hatch phase's egg: no target, so a plain reading is only logged. *)
let check_hatched ~log (plan : P.plan) slot =
  match
    Summary_shiny_check.check_summary ~log ~species:plan.species ~slot
      ~read_miss:true
  with
  | `Shiny -> true
  | `Not_shiny None ->
      log "Egg RNG: the hatched Pokemon's summary did not read.";
      false
  | `Not_shiny (Some miss) ->
      Egg_miss_report.log_hatched ~log miss;
      false

(* The held phase on the plan's target and held calibrations, from the held
   side's saved histories when there are any. *)
let held ~log ~reset_mode ~history (plan : P.plan) target ~party =
  let commit = plan.held_commit in
  (* The catch takes the slot after the party's last, the egg the next. *)
  let egg_slot = party + 2 in
  match Egg_held_phase_steps.target_of plan target ~commit ~egg_slot with
  | Error _ as e -> e
  | Ok (t, calibrations) ->
      let steps =
        Egg_held_phase_steps.live_game_steps ~log ~reset_mode ~party plan target
      in
      let hist = Hist.load ~log history Held ~initial:calibrations in
      let save = Hist.save ~log history Held in
      Egg_held_phase.run ?hist ~save steps t calibrations
        ~max_resets:(max 1 plan.attempts)
      |> Result.map (Egg_held_handoff.record ~log history plan)

(* Eggs that named the save's held frame correct what 02 kept of it. *)
let correct_held ~log ~history t = function
  | Egg_pickup_phase.Held_missed found ->
      let missed = Egg_pickup_phase.held_frame t in
      Egg_held_handoff.correct ~log history ~missed ~found
  | _ -> ()

let run_pickup_phase ~log ~history steps (plan : P.plan) (t, calibrations) =
  let hist = Hist.load ~log history Pickup ~initial:calibrations in
  let save = Hist.save ~log history Pickup in
  Egg_pickup_phase.run ?hist ~save ~held_unverified:plan.held_unverified steps t
    calibrations ~max_attempts:(max 1 plan.attempts)
  |> Result.map (fun (end_, (s : Egg_pickup_phase.state)) ->
         correct_held ~log ~history t end_;
         (end_, s.attempts))

(* The pickup phase on the plan's target and pickup calibrations, from the
   pickup side's saved histories when there are any; its end and its
   attempts. *)
let pickup ~log ~reset_mode ~history (plan : P.plan) target ~party =
  let steps =
    Egg_pickup_phase_steps.live_game_steps ~log ~reset_mode ~party plan target
  in
  Result.bind
    (Egg_pickup_phase_steps.target_of plan target)
    (run_pickup_phase ~log ~history steps plan)

let live_game_steps ~log ?(reset_mode = Rng_reset.Mgba) ?history (plan : P.plan)
    (target : P.target) =
  log ("Egg RNG: " ^ Frlg_rng.Egg_target.describe target.egg ^ ".");
  log_args ~log plan;
  {
    prepare = (fun () -> prepare ~log plan);
    held = held ~log ~reset_mode ~history plan target;
    pickup = pickup ~log ~reset_mode ~history plan target;
    egg_slot = Egg_pickup_phase_steps.egg_slot ~log;
    hatch_on_lap = (fun max_steps -> Egg_hatch_ride.ride ~log ~max_steps ());
    check_hatched = check_hatched ~log plan;
    log;
  }

(* The egg and the pond catch. *)
let pickup_slots = 2

let pickup_end : Egg_pickup_phase.end_ -> end_ = function
  | Hatched_shiny -> Shiny
  | Hit_not_shiny -> Target_not_shiny
  | Out_of_attempts -> Not_shiny
  | Shiny_at_pond -> Pond_shiny
  | Egg_missing -> No_egg
  | Not_hatched -> No_hatch
  | Held_missed frame -> Held_missed frame

let run_pickups steps ~party =
  match steps.pickup ~party with
  | Ok (end_, attempts) -> { end_ = pickup_end end_; attempts }
  | Error e ->
      steps.log ("Egg RNG pickup phase: " ^ e);
      { end_ = Pickup_failed; attempts = 1 }

(* Untimed: the egg's summary is read, with no target to search. *)
let hatch_phase steps (plan : P.plan) =
  match steps.egg_slot () with
  | None -> No_egg
  | Some _ when not (steps.hatch_on_lap plan.hatch_steps) -> No_hatch
  | Some slot -> if steps.check_hatched slot then Shiny else Hatched

let run steps (plan : P.plan) ~party =
  match plan.phase with
  | P.Prep ->
      let end_ = if steps.prepare () then Prepared else Prep_failed in
      { end_; attempts = 1 }
  | P.Held -> (
      match steps.held ~party with
      | Ok (Egg_held_phase.Committed _) -> { end_ = Held_made; attempts = 1 }
      | Ok Commit_logged -> { end_ = Held_logged; attempts = 1 }
      | Ok Shiny_hatched -> { end_ = Shiny; attempts = 1 }
      | Ok Ivs_logged -> { end_ = Ivs_logged; attempts = 1 }
      | Ok Shiny_at_pond -> { end_ = Pond_shiny; attempts = 1 }
      | Ok Out_of_resets -> { end_ = Held_failed; attempts = plan.attempts }
      | Error e ->
          steps.log ("Egg RNG held phase: " ^ e);
          { end_ = Held_failed; attempts = 1 })
  | P.Pickup when party + pickup_slots > Capture.party_size ->
      { end_ = Party_full; attempts = 0 }
  | P.Pickup -> run_pickups steps ~party
  | P.Hatch -> { end_ = hatch_phase steps plan; attempts = 1 }

let failure_code = function
  | Prepared | Held_made | Held_logged | Shiny | Hatched | Ivs_logged -> None
  | Prep_failed -> Some "egg_rng_prep_failed"
  | Held_failed -> Some "egg_rng_held_failed"
  | Not_shiny -> Some "egg_rng_not_shiny"
  | No_hatch -> Some "egg_rng_no_hatch"
  | Party_full -> Some "egg_rng_party_full"
  | No_egg -> Some "egg_rng_no_egg"
  | Pond_shiny -> Some "egg_rng_pond_shiny"
  | Target_not_shiny -> Some "egg_rng_target_not_shiny"
  | Pickup_failed -> Some "egg_rng_pickup_failed"
  | Held_missed _ -> Some "egg_rng_held_missed"

let message r =
  match r.end_ with
  | Prepared -> "Egg RNG: the step route walked since the drop-off; save next."
  | Prep_failed ->
      "Egg RNG: the step route went wrong (see the log); the count is off."
  | Held_made -> "Egg RNG: committed on the target seed; saved."
  | Held_logged ->
      "Egg RNG: held frame hit on the target seed; the commit was only logged \
       (held_save no), nothing saved."
  | Held_failed ->
      "Egg RNG: the held phase stopped without a commit (see the log)."
  | Shiny ->
      Printf.sprintf "Egg RNG: the egg hatched shiny (attempt %d)." r.attempts
  | Not_shiny ->
      Printf.sprintf "Egg RNG: no shiny egg after %d attempt(s)." r.attempts
  | No_hatch -> "Egg RNG: the egg did not hatch in the ride's limit."
  | Party_full ->
      "Egg RNG: the party is too full; the egg and the pond catch need two \
       slots."
  | Hatched -> "Egg RNG: the egg hatched on the lap."
  | Ivs_logged ->
      "Egg RNG: the held check's egg hatched and its IVs were read with Rare \
       Candies (see the IV read lines); nothing saved."
  | No_egg ->
      "Egg RNG: no egg in the party (after a pickup: the held step missed and \
       made none)."
  | Pond_shiny ->
      "Egg RNG: a shiny at the Day Care pond, left to a person; nothing saved."
  | Target_not_shiny ->
      "Egg RNG: the pickup hit a shiny frame but the egg is not shiny: check \
       the TID/SID and the target."
  | Pickup_failed -> "Egg RNG: the pickup phase stopped (see the log)."
  | Held_missed { seed; advance } ->
      Printf.sprintf
        "Egg RNG: after %d attempt(s) the eggs show 02's save holds held \
         %04X@%d, not the target. If a plain egg on the shiny pickup showed \
         it, check the TID/SID first: with a wrong one the save may be good, \
         so correct it and run 03 with held_seed and held_advance set to the \
         held frame first aimed at (see the first run's log). With the right \
         IDs: if the log says there is no aim from that frame, no pickup of it \
         is shiny, so start the egg over; otherwise run 03 again, and it aims \
         at that frame."
        r.attempts seed advance
