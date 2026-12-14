module P = Egg_rng_plan

type game_steps = {
  prepare : unit -> bool;
  make_held : unit -> unit;
  collect_egg : unit -> unit;
  hatch : unit -> bool;
  egg_slot : unit -> int option;
  hatch_on_lap : int -> bool;
  check_hatched : timed:bool -> int -> bool;
  log : string -> unit;
}

type end_ =
  | Prepared
  | Prep_failed
  | Held_made
  | Shiny
  | Not_shiny
  | No_hatch
  | Party_full
  | Hatched
  | No_egg

type outcome = { end_ : end_; attempts : int }

let walk_moves ~log moves =
  match
    Daycare_step_route.walk_route
      (Daycare_step_route.live_game_steps ~log)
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

let live_game_steps ~log ?(reset_mode = Rng_reset.Mgba) (plan : P.plan)
    (target : P.target) =
  log ("Egg RNG: " ^ Frlg_rng.Egg_target.describe target.egg ^ ".");
  let make_held () =
    let t = target.held_timings in
    Rng_reset.reset_and_submit ~log reset_mode
      (Wild_rng_steps.title_presses t
      @ Egg_presses.held_presses
          ~step:(Menu_input.dpad Daycare_step_route.roll_leg.direction)
          t
      @ Daycare_step_route.after_roll)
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
  let check_hatched ~timed slot =
    match
      Summary_shiny_check.check_summary ~log ~species:plan.species ~slot
        ~read_miss:true
    with
    | `Shiny -> true
    | `Not_shiny None ->
        log "Egg RNG: the hatched Pokemon's summary did not read.";
        false
    | `Not_shiny (Some miss) ->
        let timed = if timed then Some (plan, target) else None in
        Egg_miss_report.log_hatched ~log ?timed miss;
        false
  in
  {
    prepare;
    make_held;
    collect_egg;
    hatch = Egg_presses.hatch ~log;
    egg_slot;
    hatch_on_lap = (fun max_steps -> Egg_hatch_ride.ride ~log ~max_steps);
    check_hatched;
    log;
  }

let pickup_attempt steps ~slot ~attempt ~total =
  steps.log (Printf.sprintf "Egg RNG pickup (attempt %d/%d)" attempt total);
  steps.collect_egg ();
  if not (steps.hatch ()) then No_hatch
  else if steps.check_hatched ~timed:true slot then Shiny
  else Not_shiny

let run_pickups steps ~attempts ~party =
  let slot = party + 1 in
  let rec loop n =
    if n > attempts then { end_ = Not_shiny; attempts = n - 1 }
    else
      match pickup_attempt steps ~slot ~attempt:n ~total:attempts with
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
  | P.Held ->
      steps.make_held ();
      { end_ = Held_made; attempts = 1 }
  | P.Pickup when party >= Capture.party_size ->
      { end_ = Party_full; attempts = 0 }
  | P.Pickup -> run_pickups steps ~attempts:(max 1 plan.attempts) ~party
  | P.Hatch -> { end_ = hatch_phase steps plan; attempts = 1 }

let failure_code = function
  | Prepared | Held_made | Shiny | Hatched -> None
  | Prep_failed -> Some "egg_rng_prep_failed"
  | Not_shiny -> Some "egg_rng_not_shiny"
  | No_hatch -> Some "egg_rng_no_hatch"
  | Party_full -> Some "egg_rng_party_full"
  | No_egg -> Some "egg_rng_no_egg"

let message r =
  match r.end_ with
  | Prepared -> "Egg RNG: the step route walked since the drop-off; save next."
  | Prep_failed ->
      "Egg RNG: the step route went wrong (see the log); the count is off."
  | Held_made -> "Egg RNG: held step taken (not verified); save next."
  | Shiny ->
      Printf.sprintf "Egg RNG: the egg hatched shiny (attempt %d)." r.attempts
  | Not_shiny ->
      Printf.sprintf "Egg RNG: no shiny egg after %d attempt(s)." r.attempts
  | No_hatch -> "Egg RNG: the egg did not hatch in the ride's limit."
  | Party_full -> "Egg RNG: the party is full; the egg needs a slot."
  | Hatched -> "Egg RNG: the egg hatched on the lap."
  | No_egg -> "Egg RNG: no egg in the party to hatch."
