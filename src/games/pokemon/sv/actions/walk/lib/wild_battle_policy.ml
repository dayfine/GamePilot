type game_steps = {
  fight :
    move:int option -> (Map_walk.interrupt, Engine_run.Failure.cause) result;
  flee : unit -> (Map_walk.interrupt, Engine_run.Failure.cause) result;
  last_flee : unit -> float option;
  record_flee : float -> unit;
  now : unit -> float;
  log : string -> unit;
}

(* A battle that begins this soon after a run is the same Pokémon's. *)
let refight_window_ms = 15000.

let soon_after_flee steps =
  match steps.last_flee () with
  | None -> false
  | Some fled_ms ->
      let since = steps.now () -. fled_ms in
      since >= 0. && since < refight_window_ms

let meet steps (wild : Sv_rules.Walk_args.wild) =
  match wild with
  | Fight move ->
      steps.log "wild battle interrupted the walk; fighting.";
      steps.fight ~move
  | Flee when soon_after_flee steps ->
      steps.log "wild battle again soon after a flee; fighting it off.";
      steps.fight ~move:None
  | Flee ->
      steps.log "wild battle interrupted the walk; fleeing.";
      let fled = steps.flee () in
      if Result.is_ok fled then steps.record_flee (steps.now ());
      fled
  | Abort ->
      steps.log
        "wild battle interrupted a replayed stretch: fleeing, then failing.";
      let _ = steps.flee () in
      Error
        (Engine_run.Failure.cause "wild_displaced"
           "a wild battle interrupted a replayed stretch: the player is no \
            longer where the replay goes on from.")
