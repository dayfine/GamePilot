(** A simulated walk's state as {!Meadow_run} plays it: the world, the readers'
    late frames, and what has been counted so far. *)

type battle = { at_ms : float; with_ : string; leg : string; seen_before : int }
(** A battle the walk ran into, and whether the reader listed that Pokémon in
    the 5 s before (1) or not (0). *)

type run = {
  world : Meadow_world.t;
  avoid : bool;
  lag_frames : int;  (** how many frames late a reading is *)
  mutable leg : string;
  mutable battles : battle list;
  mutable turns : int;
  mutable near : int;  (** frames with a wild Pokémon near *)
  mutable near_seen : int;  (** of those, with it read *)
  mutable false_sightings : int;
  mutable recent : (string * float) list;  (** the wild ones read, and when *)
  pending : Sv_walk.Dodge_sticks.seen Queue.t;  (** the readings not yet seen *)
  noise : Meadow_noise.t;
  mutable held : float;  (** the turn the walk holds *)
  mutable steer : Meadow_steering.t;
  mutable follow : Meadow_follow.far option;
  fled_camera : bool;  (** a flee leaves the camera at a random heading *)
  reaim : bool;
  curious : bool;
  edges : bool;
  pushed : bool;  (** a flee pushes the player 1 to 3 s *)
  pictures : Meadow_keyframe.picture list;  (** the key frames' poses *)
  mutable keyframe : Meadow_keyframe.probe option;
      (** the key-frame probe the walk holds now *)
  mutable dodge_log : string -> unit;  (** gets the dodge's log lines *)
}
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
  ?pictures:Meadow_keyframe.picture list ->
  unit ->
  run
(** A walk about to start in the world: 3 frames of lag, quiet readers, the
    camera kept and the player left in place through a flee, re-aim and "?"
    marks on, no edges, no key frames placed, unless given. *)
