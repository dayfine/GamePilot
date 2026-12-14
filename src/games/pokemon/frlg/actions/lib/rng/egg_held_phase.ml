(* Port of EggRng::reset_and_check_seed (its held branch) and the commit of
   EggRng::held_frame_check, PokemonFRLG_EggRng.cpp. *)

type game_steps = {
  reset_and_leave : unit -> bool;
  egg_waiting : unit -> bool;
  identify_seed : unit -> (int, string) result;
  save : unit -> (unit, string) result;
  log : string -> unit;
}

type state = {
  resets : int;
  times_not_held : int;
  previously_hit_held_frame : bool;
}

let start =
  { resets = 0; times_not_held = 0; previously_hit_held_frame = false }

type seed_check = Not_held | Wrong_seed of int | Seed of int
type end_ = Committed | Out_of_resets

let no_black =
  "Down never took the player out of the Day Care: not at the prep's end, so \
   the step count is unsure"

let seed_id_not_ported = "pond seed-ID not ported yet"

let check_not_ported =
  "held-frame check not ported yet: the pickup, hatch and egg search that \
   confirm a held hit before the commit"

(* A wrong seed resets only once the held frame was hit: before that, the
   fork goes on to learn from it. *)
let identify g state ~target_seed =
  match g.identify_seed () with
  | Error _ as e -> e
  | Ok seed when seed = target_seed ->
      g.log "Hit target seed.";
      Ok (Seed seed, state)
  | Ok seed ->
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

let held_frame_check g state ~target_seed ~seed =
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
    if state.resets >= max_resets then Ok (Out_of_resets, state)
    else
      match reset_and_check_seed g state ~target_seed with
      | Error _ as e -> e
      | Ok ((Not_held | Wrong_seed _), state) -> loop state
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

let live_game_steps ~log ~reset_mode (t : Frlg_rng.Rng_timings.t) =
  let reset_and_leave () =
    Rng_reset.reset_and_submit ~log reset_mode
      (Wild_rng_steps.title_presses t @ Egg_presses.held_presses t);
    Egg_presses.leave_pokecenter ~log ()
  in
  {
    reset_and_leave;
    egg_waiting;
    identify_seed = (fun () -> Error seed_id_not_ported);
    save = save ~log;
    log;
  }
