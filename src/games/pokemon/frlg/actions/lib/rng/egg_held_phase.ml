(* Port of EggRng::reset_and_check_seed (its held branch) and the commit of
   EggRng::held_frame_check, PokemonFRLG_EggRng.cpp. *)

module Id = Egg_seed_id

type game_steps = {
  reset_and_leave : unit -> bool;
  egg_waiting : unit -> bool;
  identify_seed : unit -> (Id.outcome, string) result;
  return_to_man : unit -> unit;
  save : unit -> (unit, string) result;
  log : string -> unit;
}

type state = {
  resets : int;
  times_not_held : int;
  failed_searches : int;
  previously_hit_held_frame : bool;
}

let start =
  {
    resets = 0;
    times_not_held = 0;
    failed_searches = 0;
    previously_hit_held_frame = false;
  }

let max_failed_searches = 5

type seed_check =
  | Not_held
  | Wrong_seed of int
  | Seed of int
  | Seed_unknown of string
  | Pond_shiny

type end_ = Committed | Out_of_resets | Shiny_at_pond

let no_black =
  "Down never took the player out of the Day Care: not at the prep's end, so \
   the step count is unsure"

let no_matches =
  "Failed to find any matches 5 times in a row. Check your seed and advances \
   settings."

let check_not_ported =
  "held-frame check not ported yet: the pickup, hatch and egg search that \
   confirm a held hit before the commit"

(* A wrong seed resets only once the held frame was hit: before that, the
   fork goes on to learn from it. *)
let identify g state ~target_seed =
  match g.identify_seed () with
  | Error _ as e -> e
  | Ok Id.Shiny -> Ok (Pond_shiny, state)
  | Ok (Id.Retry why) -> Ok (Seed_unknown why, state)
  | Ok Id.No_match ->
      let state = { state with failed_searches = state.failed_searches + 1 } in
      Ok (Seed_unknown "no wild RNG match", state)
  | Ok (Id.Seed seed) when seed = target_seed ->
      g.log "Hit target seed.";
      Ok (Seed seed, { state with failed_searches = 0 })
  | Ok (Id.Seed seed) ->
      let state = { state with failed_searches = 0 } in
      g.log (Printf.sprintf "Wrong seed hit (%04X)." seed);
      if state.previously_hit_held_frame then Ok (Wrong_seed seed, state)
      else Ok (Seed seed, state)

let reset_and_check_seed g state ~target_seed =
  g.log "Resetting Game...";
  let state = { state with resets = state.resets + 1 } in
  if not (g.reset_and_leave ()) then Error no_black
  else if not (g.egg_waiting ()) then (
    g.log "Egg not ready. Resetting...";
    Ok (Not_held, { state with times_not_held = state.times_not_held + 1 }))
  else (
    g.log "Egg ready. Checking seed...";
    identify g { state with times_not_held = 0 } ~target_seed)

let commits state ~target_seed ~seed =
  state.previously_hit_held_frame && seed = target_seed

(* B out of the Summary, back to the man, then the commit rule. *)
let held_frame_check g state ~target_seed ~seed =
  g.return_to_man ();
  if commits state ~target_seed ~seed then (
    g.log "Committing to this Held Frame and saving the game...";
    Result.map (fun () -> true) (g.save ()))
  else Ok false

let after_seed g state ~target_seed ~seed =
  match held_frame_check g state ~target_seed ~seed with
  | Error _ as e -> e
  | Ok true -> Ok (Committed, state)
  | Ok false -> Error check_not_ported

let run g ~target_seed ~max_resets =
  let rec loop state =
    if state.failed_searches >= max_failed_searches then Error no_matches
    else if state.resets >= max_resets then Ok (Out_of_resets, state)
    else
      match reset_and_check_seed g state ~target_seed with
      | Error _ as e -> e
      | Ok ((Not_held | Wrong_seed _ | Seed_unknown _), state) -> loop state
      | Ok (Pond_shiny, state) -> Ok (Shiny_at_pond, state)
      | Ok (Seed seed, state) -> after_seed g state ~target_seed ~seed
  in
  loop start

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

(* The fork's MAX_RARE_CANDIES is an option, 0 by default; the pond's
   seed ID here may use this many. *)
let pond_rare_candies = 5

let identify ~log ~reset_mode ~party ~started_at (plan : Egg_rng_plan.plan)
    (target : Egg_rng_plan.target) () =
  match
    ( Egg_seed_id_steps.search ~log plan ~target_seed:target.egg.held.seed,
      Wild_rng_plan.find_frame_model plan.frame_model )
  with
  | Error e, _ -> Error e
  | Ok _, None -> Error ("unknown frame_model " ^ plan.frame_model)
  | Ok search, Some model ->
      let steps =
        Egg_seed_id_steps.make ~log ~reset_mode
          ~walk:Egg_pond_walk.daycare_to_pond ~from_last:0 ~party ~started_at
      in
      Id.run steps search model ~advances:target.egg.held.advance
        ~max_rare_candies:pond_rare_candies

let live_game_steps ~log ~reset_mode ~party (plan : Egg_rng_plan.plan)
    (target : Egg_rng_plan.target) =
  let t = target.held_timings in
  let started = ref 0. in
  let reset_and_leave () =
    Rng_reset.reset_and_submit ~log reset_mode
      (Wild_rng_steps.title_presses t @ Egg_presses.held_presses t);
    started := Effects.now ();
    Egg_presses.leave_pokecenter ~log ()
  in
  {
    reset_and_leave;
    egg_waiting;
    identify_seed =
      identify ~log ~reset_mode ~party
        ~started_at:(fun () -> !started)
        plan target;
    return_to_man = Egg_pond_walk.return_to_man ~log;
    save = save ~log;
    log;
  }
