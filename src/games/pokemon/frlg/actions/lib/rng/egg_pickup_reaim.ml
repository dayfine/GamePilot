(* GamePilot's own: the fork's EggRng (PokemonFRLG_EggRng.cpp) checks the held
   frame before its pickup phase, so it never has to change its aim. *)

let ( let* ) = Result.bind

(* The console's saved file, not the run's start: the timing the pickups before
   this aim taught. *)
let latest (p : Rng_miss_calibration.persistence) =
  let module C = Frlg_rng.Switch_rng_calibration in
  match C.load_console ?path:p.path ~console_id:p.console_id () with
  | Ok (Some _ as saved_entry) -> { p with saved_entry }
  | Ok None | Error _ -> p

let live_game_steps ~log ~reset_mode persistence (plan : Egg_rng_plan.plan) =
  let* target = Egg_rng_plan.target plan in
  let history =
    Option.map
      (fun p ->
        Egg_history_persistence.make (latest p)
          ~compatibility:plan.compatibility target.egg)
      persistence
  in
  Ok (Egg_rng.live_game_steps ~log ~reset_mode ?history plan target)

let rec run ~log ~steps_for (plan : Egg_rng_plan.plan) ~party =
  let* steps = steps_for plan in
  let r = Egg_rng.run steps plan ~party in
  match r.Egg_rng.end_ with
  | Held_missed frame when r.attempts < plan.attempts ->
      Ok (reaim ~log ~steps_for plan ~party r frame)
  | _ -> Ok r

(* The save is untouched by the pickup's resets, so the attempts left go on
   from it at the frame it holds. *)
and reaim ~log ~steps_for plan ~party missed frame =
  let plan = Egg_held_handoff.aim_at_frame plan frame ~verified:false in
  let plan = { plan with attempts = plan.attempts - missed.attempts } in
  log
    (Printf.sprintf
       "Egg RNG: the save holds held %04X@%d: aiming at it, %d attempt(s) left."
       frame.seed frame.advance plan.attempts);
  match run ~log ~steps_for plan ~party with
  | Ok r -> { r with attempts = missed.attempts + r.attempts }
  | Error why ->
      log ("Egg RNG: no aim from that held frame: " ^ why);
      missed
