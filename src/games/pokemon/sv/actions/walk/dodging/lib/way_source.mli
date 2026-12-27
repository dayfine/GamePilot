(** Where a walk gets the way to run now, while it runs: a leg's landmarks, a
    list of places on a map, the middle of a street. The walker that asks knows
    none of these, and meets battles, wild Pokémon and rocks by itself. A source
    is a value: each event gives the next one. GamePilot's own. *)

(** What happens to the walk. Times are the daemon's, in ms. *)
type event =
  | Picture of Effects.measurements
      (** one of the overworld, several times a second *)
  | Battle_began of float
      (** The game waits. What is worked out now is ready when the walk goes on;
          the answer is not used. Only here a source may wait for the game. *)
  | Fled of float
      (** The battle is over: it moved the player and the camera. *)

val at_ms : event -> float
(** When it happened. *)

type worked_out = {
  asked_ms : float;  (** by the sticks asked for up to then *)
  start_ms : float;  (** for where those have the player at this time *)
}
(** What a stretch was reckoned from. *)

(** Some seconds of the way. *)
type stretch =
  | Moves of Sv_rules.Walk_args.stick_move list
      (** sticks, as the walk's own way has them; a dodge turns them *)
  | Path of Sv_ways.Planned_path.t
      (** the walker lays the sticks, from where the player is by then *)

type run = { stretch : stretch; worked_out : worked_out }
(** A stretch to run, and what it was reckoned from. *)

(** What a source says to one event. *)
type answer =
  | Nothing_new  (** what runs is right, or the answer is still worked on *)
  | Unknown of string
      (** why the picture tells no way; the walk goes on along what runs *)
  | Run of run  (** in the place of what runs, from its start on *)
  | Give_up of string  (** not known for too long: the walk fails, for this *)

type camera = {
  probes : Wire.probe_spec list;  (** as the source's *)
  on : event -> camera;  (** each event *)
  wish :
    Sv_place.Walk_estimate.t ->
    on_level_ground:(t_ms:float -> bool) ->
    t_ms:float ->
    start_ms:float ->
    Sv_ways.Path_sticks.camera_wish * camera;
      (** Asked at [t_ms] for sticks that start at [start_ms], and at the
          pictures in between: what it wishes is laid into them. *)
}
(** What the way wishes of the walk's camera. *)

type t = {
  probes : Wire.probe_spec list;
      (** what it needs of the pictures, read like the wild Pokémon *)
  on : Sv_place.Walk_estimate.t -> event -> told;
      (** All it learns of the game. Except when a battle begins it must answer
          at once and take no step in the game: one that needs longer answers
          [Nothing_new] until it is ready, then with the way from the old
          picture. *)
  course : Sv_place.Walk_estimate.t -> t_ms:float -> float option;
      (** The heading the walk runs in, when that is not the camera's. *)
  on_level_ground : Sv_place.Walk_estimate.t -> t_ms:float -> bool;
      (** Whether the walk is known to be on level ground then. *)
  ground : Sv_avoid.Rock_room.points;
      (** Known not to be run on, on the estimate's plane: no dodge turns there.
      *)
  camera : camera;
}
(** Where the way comes from. It gets the walk's estimate, the sticks sent and a
    dodge's turns in it. *)

and told = {
  answer : answer;
  estimate : Sv_place.Walk_estimate.t;  (** corrected by what the source read *)
  next : t;  (** the source from now on *)
}
(** What an event comes to. *)

val probes : t -> Wire.probe_spec list
(** The source's and its camera's. *)

val hears : t -> Sv_place.Walk_estimate.t -> event -> told
(** The event told to its camera, then to the source. *)

val camera_wish :
  t ->
  Sv_place.Walk_estimate.t ->
  t_ms:float ->
  start_ms:float ->
  Sv_ways.Path_sticks.camera_wish * t
(** What its camera wishes. *)

val camera_left_alone : camera
(** It reads nothing and wishes nothing. *)
