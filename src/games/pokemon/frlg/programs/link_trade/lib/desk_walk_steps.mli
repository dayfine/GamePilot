(** The live {!Desk_walk.game_steps} of one console slot: plans through the
    FireRed checkpoint engine ({!Frlg_checkpoints.Checkpoint_run}), the text box
    and 2F column read from the slot's frames, taps on its D-pad. Called inside
    the slot's {!Effects} session. *)

val tutorial_wait_ms : int
(** How long after arriving on 2F the first visit's tutorial text may take to
    show. *)

val make :
  world:Frlg_overworld.Frlg_steps.world ->
  options:Frlg_checkpoints.Checkpoint_run.options ->
  Desk_walk.game_steps
(** The steps over [world]'s maps, plans run with [options] (their log, the
    console's id). *)

val with_probes : (unit -> 'a) -> 'a
(** Runs the walk with the text box's and the 2F column's probes subscribed. *)

val escort_wait_ms : int
(** How long the attendant may take to walk the player out of the Trade Center
    and say goodbye. *)

val door_steps : log:(string -> unit) -> Door_walk.game_steps
(** The live {!Door_walk.game_steps}: the 2F and 1F columns read from the
    frames, taps on the D-pad, the door's room legs ({!Frlg_actions.Room_legs}).
    The 2F column counts once no text box shows and it has stayed the same. *)

val with_door_probes : (unit -> 'a) -> 'a
(** Runs the door walk with the text box's, both columns' and the fade's probes
    subscribed. *)
