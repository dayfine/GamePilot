(** A daemon in script with the simulated overworld ({!Sv_overworld_sim}) behind
    it as a meadow: a picture each 10 ms of the world's clock, each showing what
    the camera would see there, and a walk event run on it through the live
    race. The world holds the player, the camera, what stands and walks there
    and the time; here are the daemon's side, what the readers read, and what a
    test scripts: a battle, a talk, a scene. The sticks swap as late as the walk
    is told ({!Sv_motion.Loop_delays.on_console}), and the bodies in a picture
    are as late as it is told; the rest a picture shows is of its own time. *)

module World = Sv_overworld_sim.Sim_world

type rock = { near : float; far : float; left : float; right : float }
(** A block of ground: from [near] to [far] ahead of the walk's start, from
    [left] to [right] of it. *)

val boulder : rock
(** One on the way straight ahead, 3 s from the start, 0.5 to each side. *)

type running
type played = { at_ms : float; left : float * float; right : float * float }

type t = {
  world : World.t;
  swap_ms : int;
  lag_ms : float;
  falls_deg : float;
  mutable shown : (float * Wire.Blob_find.blob list) list;
      (** the bodies pictures showed, the last first *)
  running : running;
  mutable frames : int;
  mutable menu : bool;  (** a battle's menu shows, until A on Run *)
  mutable talk : bool;  (** a person's grey box shows *)
  mutable teal : bool;
      (** a teal dialog box reads as printing, as a fade to black does *)
  mutable gone : bool;  (** neither: a door's scene, or a loading screen *)
  mutable nearest : float;  (** the least way to a wild Pokémon so far *)
  mutable played : played list;  (** the sticks of each picture, latest first *)
  mutable calls : (float * Wire.call) list;  (** latest first *)
  mutable lines : string list;  (** the walk's log, latest first *)
  mutable held : Wire.probe_spec list;
  each_frame : t -> unit;
  due : Session.event Queue.t;
  mutable late : (float * (unit -> unit)) option;
      (** an answer the daemon gives only from then on *)
  mutable read_from : float;  (** when the ground's motion was turned on *)
  mutable shifts_from : float;
      (** and the picture's movement, whose first result comes late *)
  search : t -> Wire.probe_spec -> Wire.probe_result;
      (** a map search's answer; a map's hash is its points *)
  grass_ahead : t -> bool;  (** whether the ground ahead shows as grass *)
}

val frame_ms : float
(** Between two pictures. *)

val make :
  ?others:World.thing list ->
  ?swap_ms:int ->
  ?lag_ms:float ->
  ?rock:rock ->
  ?tilt:float ->
  ?falls_deg:float ->
  ?search:(t -> Wire.probe_spec -> Wire.probe_result) ->
  ?grass_ahead:(t -> bool) ->
  ?surface:(World.vec -> World.surface) ->
  (t -> unit) ->
  t
(** The function is asked before each picture is shown. The camera looks [tilt]
    down at first, as on most walks unless told, and the right stick tilts it.
    The ground falls by [falls_deg] the way the camera looks, level unless told.
    A swap takes [swap_ms] and a body shows after [lag_ms], as the walk is told
    unless given. *)

val attacker :
  ?kind:World.kind -> ?from:World.vec -> ?speed:float -> unit -> World.thing
(** A Pokémon that stands a little right of the way 4 s ahead and after 1.5 s
    comes at the player at 0.3 of its speed, unless told otherwise. *)

val walk :
  ?until:Sv_rules.Walk_args.until ->
  t ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, string) result
(** Plays a walk of these moves to its end. *)

val walks_route :
  ?until:Sv_rules.Walk_args.until ->
  maps:Sv_walk_live.Point_map_files.t option ->
  routes:(string * Sv_rules.Goal_route.t) list ->
  t ->
  string ->
  (unit, string) result
(** Plays a plan's walk by the places of this one of the routes, as on the
    console: these maps held, the meadow's [search] looking in them. *)

val by_legs :
  readers:(module Sv_walk_live.Landmark_reader.S) list ->
  routes:(string * Sv_rules.Route_legs.t) list ->
  t ->
  Sv_walk_live.Live_leg_route.t
(** What plays the meadow's walks by the legs of these routes, with these
    readers. *)

val walks_by_legs :
  Sv_walk_live.Live_leg_route.t -> t -> string -> (unit, string) result
(** Plays a plan's walk by the legs of its route of this name, as on the
    console. *)

val runs_by :
  ?from:Sv_motion.Goal_walk.pose ->
  t ->
  Sv_dodging.Way_source.t ->
  Sv_dodging.Way_source.stretch ->
  (unit, string) result
(** Plays a walk that this source leads, on foot from a lowered camera, this
    stretch first, until a talk ends it; the [Error] is the failure's code. It
    reckons from [from], the origin unless told; the world's player and camera
    are the test's to place. *)

val asks_its_way :
  ?camera:
    (Scripted_source.asked -> start_ms:float -> Sv_ways.Path_sticks.camera_wish) ->
  t ->
  (Scripted_source.asked -> Scripted_source.answer) ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, string) result
(** Plays a walk that asks this its way, on foot from a lowered camera, these
    moves first, its camera moved as [camera] wishes, until a talk ends it; the
    [Error] is the failure's code. *)

val let_go_ms : ?until:float -> t -> float list
(** When the left stick was let go before [until], from its first push to its
    last. *)

val battle_opening_ms : float
(** How long a wild battle opens before its menu comes. *)

val opens_a_battle : ?opening_ms:float -> at:float -> t -> unit
(** For [each_frame]: a wild battle's opening from [at] on. The overworld goes,
    the menu comes after [opening_ms] ({!battle_opening_ms} unless told). *)

val dodges : t -> int list
(** Each turn of a dodge in the log so far, the last first, in degrees. *)

val ahead : int -> Sv_rules.Walk_args.stick_move
(** The left stick straight up for these ms, the camera left alone. *)

val above : float -> float Matchers.matcher
val below : float -> float Matchers.matcher
