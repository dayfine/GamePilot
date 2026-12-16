(** A steered walk's legs played in the simulated meadow by the real walk code
    ({!Sv_walk.Dodge_sticks}), its readers fed from {!Meadow_view} a few frames
    late, and the outcome counted. *)

type leg = {
  name : string;
  moves : Sv_rules.Walk_args.stick_move list;
  steered : bool;  (** the event asks for [dodge_pokemon] *)
  follow : Meadow_follow.far option;  (** the landmark the camera follows *)
}
(** A plan event's timed sticks. *)

type battle = Meadow_run_state.battle = {
  at_ms : float;
  with_ : string;
  leg : string;
  seen_before : int;
}
(** A battle the walk ran into, and whether the reader listed that Pokémon in
    the 5 s before (1) or not (0). *)

type outcome = {
  battles : battle list;
  fell : string option;  (** the drop fallen over *)
  wedged_ms : float;  (** time against a rock or wall *)
  ended : Meadow_world.vec;
  turns : int;
  failure : string option;
  trace : Meadow_world.vec list;
  frames_wild_near : int;  (** frames with a wild Pokémon within 3 s *)
  frames_wild_near_seen : int;  (** of those, with it read *)
  false_sightings : int;  (** sightings of a friend, an item or a stray *)
  steering : Meadow_steering.t;
  ran_ms : float;  (** the walk's time, battles' fleeing left out *)
}
(** How a run went. *)

val play :
  Meadow_world.t ->
  avoid:bool ->
  ?lag_frames:int ->
  ?noise:Meadow_noise.t ->
  ?fled_camera:bool ->
  ?reaim:bool ->
  ?curious:bool ->
  ?edges:bool ->
  ?pushed:bool ->
  leg list ->
  outcome
(** The legs walked in order, with or without avoidance, a battle fled: with
    [fled_camera] from a random camera heading, [reaim] (default) re-aimed
    ({!Sv_walk.Flee_reaim}), [curious] (default) shown the "?" marks, [edges]
    shown where the ground ends, [pushed] moved by each flee ({!Meadow_push}).
*)

type run = Meadow_run_state.run
(** A walk under way. *)

val start :
  Meadow_world.t ->
  avoid:bool ->
  ?lag_frames:int ->
  ?noise:Meadow_noise.t ->
  ?fled_camera:bool ->
  ?reaim:bool ->
  ?curious:bool ->
  ?edges:bool ->
  ?pushed:bool ->
  unit ->
  run
(** A walk about to start, for a walk other than legs ({!Meadow_goal}). *)

val dodge_steps : run -> Sv_walk.Dodge_sticks.game_steps
(** The real dodge's steps on the simulated world. *)

val turn : run -> deg:float -> unit
(** The camera turned this many degrees right, standing. *)

val camera_dead_ms : float
(** A press's first ms that turn the camera nothing. *)

val outcome : run -> string option -> outcome
(** How the walk went, with its failure if any. *)

val followed : leg -> leg list
(** The leg cut before each of its recording's camera turns, each piece
    following a landmark down its own heading ({!Meadow_follow.stretches}). *)
