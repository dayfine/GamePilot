type game_steps = {
  fight :
    move:int option ->
    (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result;
  flee : unit -> (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result;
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

(* Run, then fail: the player has left the spot a replayed stretch goes on
   from. A flee that fails is that failure instead. *)
let displaced =
  Engine_run.Failure.cause "wild_displaced"
    "a wild battle interrupted a replayed stretch: the player is off the spot \
     the replay goes on from."

let abort steps =
  steps.log "wild battle interrupted a replayed stretch: fleeing, then failing.";
  Result.bind (steps.flee ()) (fun _ -> Error displaced)

let meet steps (wild : Sv_rules.Walk_args.wild) =
  match wild with
  | Fight move ->
      steps.log "wild battle interrupted the walk; fighting.";
      steps.fight ~move
  | Flee when soon_after_flee steps ->
      steps.log "wild battle again soon after a flee; fighting it off.";
      steps.fight ~move:None
  | Flee | Flee_and_go ->
      steps.log "wild battle interrupted the walk; fleeing.";
      let fled = steps.flee () in
      if Result.is_ok fled then steps.record_flee (steps.now ());
      fled
  | Abort -> abort steps
