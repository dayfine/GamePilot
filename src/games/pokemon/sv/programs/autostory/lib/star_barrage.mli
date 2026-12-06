(** A Team Star base's Star Barrage, ported from checkpoint_33 in
    [VideoGames/PokemonSV/Programs/AutoStory/PokemonSV_AutoStory_Segment_15.cpp]
    in the fork: the plan's script of forward walks, camera turns and Let's Go
    presses (R, then a wait while the lead fights the Pokémon ahead), played
    until the minimap goes (the barrage won, the boss's scene starts), then a
    last wait for it.

    Where it differs: the fork runs the script under a no-minimap watcher that
    stops it at any moment; this checks the minimap before each step and every
    second of the last wait, and takes three reads without it, 250 ms apart, as
    the minimap gone (the fork's watcher holds 250 ms). A camera turn that fails
    with the minimap gone ends the barrage, as the fork's catch around its last
    turns does. *)

type game_steps = {
  minimap_shown : unit -> bool;
      (** Whether the overworld's minimap is on screen. *)
  face : heading_deg:float -> (unit, Engine_run.Failure.cause) result;
      (** Turn the camera to a compass heading. *)
  walk_forward : hold_ms:int -> unit;
      (** The left stick forward for [hold_ms], then 800 ms centred. *)
  lets_go : unit -> unit;  (** R: send the lead out with Let's Go. *)
  wait_ms : int -> unit;  (** Nothing pressed for [ms]. *)
  log : string -> unit;
}
(** What the barrage reads and does in the game. *)

val run :
  game_steps ->
  steps:Sv_rules.Barrage_step.t list ->
  lets_go_wait_ms:int ->
  end_wait_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** Plays [steps] in order, waiting [lets_go_wait_ms] after each Let's Go, then
    [end_wait_ms]; [Ok ()] as soon as the minimap is gone, a
    [star_barrage_not_won] failure when the script and the wait end with it
    still up, or the camera turn's failure while it is up. *)

val story_game_steps :
  submit:Sv_actions.Story_input.submit ->
  minimap_shown:(unit -> bool) ->
  face:(heading_deg:float -> (unit, Engine_run.Failure.cause) result) ->
  log:(string -> unit) ->
  game_steps
(** The fork's timings over a checkpoint's [submit]: a walk's 800 ms centred
    after it, R held 160 ms and 160 ms after. *)
