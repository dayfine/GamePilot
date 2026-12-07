(** A Team Star base's Star Barrage, ported from checkpoint 33 in
    [VideoGames/PokemonSV/Programs/AutoStory/PokemonSV_AutoStory_Segment_15.cpp]
    in the fork: the plan's script of forward walks, camera turns and Let's Go
    presses, played from when the minimap shows until it goes (the barrage won,
    the boss's scene starts). Where it differs from the fork's watcher is in the
    .ml. *)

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
(** Plays [steps], [lets_go_wait_ms] after each Let's Go, then [end_wait_ms];
    [Ok ()] once the minimap is gone. Fails [star_barrage_not_started] (no
    minimap at the start), [star_barrage_not_won] (still up at the end), or with
    a camera turn's failure while it is up. *)

val story_game_steps :
  submit:Story_input.submit ->
  minimap_shown:(unit -> bool) ->
  face:(heading_deg:float -> (unit, Engine_run.Failure.cause) result) ->
  log:(string -> unit) ->
  game_steps
(** The fork's timings over a checkpoint's [submit]: a walk's 800 ms centred
    after it, R held 160 ms and 160 ms after. *)
