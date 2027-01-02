(** Where a walk gets the way to run, while it runs. A source is a value: each
    event gives the next one. GamePilot's own. *)

(** What happens to the walk. Times are the daemon's, in ms. *)
type event =
  | Picture of Effects.measurements
      (** one of the overworld, several times a second *)
  | Battle_began of float
      (** The game waits, so a source may too. The answer is not used, and no
          way asked for before the flee is taken. *)
  | Fled of float
      (** The battle is over: it moved the player and the camera. A way must be
          asked for at this time or later, and [Give_up] and [At_the_end] are
          not heeded. *)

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
      (** why the picture tells no way; the walk goes on along what runs, or
          takes the way that waits *)
  | Run of run  (** in the place of what runs, from its start on *)
  | Give_up of string  (** not known for too long: the walk fails, for this *)
  | At_the_end  (** the whole way is run, and no scene has ended the walk *)

val camera_still_turns : answer
(** [Unknown], for as long as no stretch can begin ({!Way_start.find}). *)

type camera = {
  probes : Wire.probe_spec list;  (** as the source's *)
  on : event -> camera;  (** each event *)
  wish :
    Sv_place.Walk_estimate.t ->
    on_level_ground:(t_ms:float -> bool) ->
    downhill:bool ->
    t_ms:float ->
    start_ms:float ->
    Sv_ways.Path_sticks.camera_wish * camera;
      (** What it wishes, asked at [t_ms], of the sticks that start at
          [start_ms]; [on_level_ground] and [downhill] are the source's. *)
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
  downhill : bool;
      (** Whether the ground is known to fall the way the walk runs: a wild
          Pokémon ahead then stands farther off than its feet show on level
          ground, and a level camera looks along the ground. *)
  beside : Sv_rules.Route_legs.beside;
      (** What is known to lie beside the way: a dodge gets no room beyond the
          walk's line on a side to fall from, and a push off a rock goes away
          from a wall on one side alone, else from the one side to fall from. *)
  ground : Sv_avoid.Rock_room.points;
      (** Known not to be run on, on the estimate's plane: no dodge turns there.
      *)
  companions : bool;
      (** Whether companions walk along from the start and should be placed in
          continuity as objects that do not need dodging. *)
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
