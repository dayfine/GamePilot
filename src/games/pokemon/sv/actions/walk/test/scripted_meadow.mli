(** A daemon in script with a meadow behind it: a picture each 10 ms of its
    clock, each showing what the camera would see from where the sticks have
    taken the player, and a walk event run on it through the live race. Places
    are in seconds of running from the walk's start, north the way it faces. *)

type point = { north : float; east : float }

type wild = {
  from : point;
  speed : float;  (** the player's is 1 *)
  wakes_ms : float;  (** it stands until then, and comes at the player after *)
  companion : bool;
}

type rock = { near : float; far : float; left : float; right : float }
(** A block of ground the player cannot enter: it is pressed against it. *)

type running
type played = { at_ms : float; left : float * float; right : float * float }

type t = {
  mutable t_ms : float;
  mutable player : point;
  mutable camera_deg : float;
  mutable tilt : float;  (** how far down it looks *)
  mutable others : (wild * point) list;
  running : running;
  mutable frames : int;
  mutable menu : bool;  (** a battle's menu shows, until A on Run *)
  mutable talk : bool;  (** a person's grey box shows *)
  mutable gone : bool;  (** neither: a door's scene, or a loading screen *)
  mutable nearest : float;  (** the least way to a wild Pokémon so far *)
  mutable played : played list;  (** the sticks of each picture, latest first *)
  mutable calls : (float * Wire.call) list;  (** latest first *)
  mutable lines : string list;  (** the walk's log, latest first *)
  mutable held : Wire.probe_spec list;
  each_frame : t -> unit;
  swap_ms : float;
  due : Session.event Queue.t;
  mutable starting : (float * Wire.command list) option;
  rock : rock option;
  mutable moved_ms : float;  (** when the player last moved *)
  mutable read_from : float;  (** when the ground's motion was turned on *)
  search : t -> Wire.probe_spec -> Wire.probe_result;
      (** a map search's answer; a map's hash is its points *)
}

val frame_ms : float
(** Between two pictures. *)

val make :
  ?others:wild list ->
  ?swap_ms:float ->
  ?rock:rock ->
  ?tilt:float ->
  ?search:(t -> Wire.probe_spec -> Wire.probe_result) ->
  (t -> unit) ->
  t
(** The function is asked before each picture is shown. The camera looks [tilt]
    down at first, 24 unless told, and the right stick tilts it. *)

val walk :
  ?until:Sv_rules.Walk_args.until ->
  t ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, string) result
(** Plays a walk of these moves to its end. *)

val walks_route :
  maps:Sv_walk.Point_map_files.t option ->
  routes:(string * Sv_walk.Place_way.route) list ->
  t ->
  string ->
  (unit, string) result
(** Plays a plan's walk by the places of this one of the routes, as on the
    console: these maps held, the meadow's [search] looking in them. *)

val asks_its_way :
  t ->
  Sv_walk.Way_source.t ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, string) result
(** Plays a walk that asks this source its way, these moves first, until a talk
    ends it; the [Error] is the failure's code. *)

val apart : point -> point -> float
(** Between two places, in seconds of running. *)

val let_go_ms : ?until:float -> t -> float list
(** When the left stick was let go before [until], from its first push to its
    last. *)

val opens_a_battle : ?opening_ms:float -> at:float -> t -> unit
(** For [each_frame]: a wild battle's opening from [at] on. The overworld goes,
    the menu comes after [opening_ms] (4.9 s unless told). *)
