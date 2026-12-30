(** The simulated overworld: the player run by the left stick and turned by the
    camera ({!Sim_camera}), rocks and walls slid along, drops fallen over, and
    the things that stand or walk there, the wild ones noticing the player in a
    cone and charging. GamePilot's own, to test a steered walk offline. *)

type vec = Sim_geometry.vec = { x : float; y : float }
(** A point, in seconds of running. *)

val distance : vec -> vec -> float
(** Between two points. *)

val radians : float -> float
(** Degrees to radians. *)

(** What a thing is, for the readers. *)
type kind =
  | Herd  (** a Pokémon of the herd's colour *)
  | Pale  (** a pale or flying one, which the herd probe misses *)
  | Companion  (** a friend walking along *)
  | Item  (** an item's beam *)

type size = Sim_camera.size = { tall : float; wide : float; base : float }
(** A thing's height, width and height off the ground (a flyer's), in seconds of
    running. *)

val size : kind -> size
(** A kind's size. Only a [Herd] one's fits run frames at this camera; the
    others are too big for it. *)

type notice = {
  range : float;
  half_cone : float;  (** degrees either side of where it faces *)
  around : float;  (** the range it notices at in any direction *)
  charge_speed : float;  (** a share of the player's speed *)
  charge_ms : float;
}
(** How a wild Pokémon notices the player and runs at it. *)

type curious = {
  within : float;  (** it wonders about a player this near, any direction *)
  ask_ms : float;  (** how long its "?" shows before it comes *)
  home_speed : float;  (** a share of the player's speed *)
  home_ms : float;  (** how long it comes at the player *)
}
(** How a curious Pokémon (a Venomoth) shows a "?" and then comes at the player
    wherever the player goes. *)

(** How a thing moves. *)
type motion =
  | Stand  (** stays put *)
  | Walk of { heading : float; speed : float; wakes_within : float }
      (** sets off when the player comes within [wakes_within] *)
  | Follow of { ahead : float; side : float }  (** a friend at the player *)
  | Trail of { lag_ms : float; side : float }
      (** a friend walking with the player: heads for where the player was
          [lag_ms] ago, [side] to the right of its way, once the player sets
          off; it stands in the player's way ({!friend_reach}) *)
  | Charge of { until_ms : float; speed : float; heading : float }
      (** runs straight at where the player was when it noticed *)
  | Home of { from_ms : float; until_ms : float; speed : float }
      (** stands, then from [from_ms] on comes at where the player is, every
          step *)
  | Ambush of { at_ms : float }
      (** at [at_ms] it is where the player is: a battle the readers never saw
          coming *)

type thing = {
  name : string;
  kind : kind;
  mutable at : vec;
  mutable facing : float;
  mutable motion : motion;
  notice : notice option;
  mutable noticed_at : float option;
  mutable noticed_player : vec;  (** where the player was then *)
  mutable calm_until : float;  (** no battle before: just fled *)
  mutable awake : bool;  (** a walker set off *)
  curious : curious option;
  mutable curious_at : float option;  (** when its "?" showed *)
  unseen_beyond : float;
      (** the readers miss it farther than this: hidden by the player's body,
          beyond the frame's edge, or a colour no reader knows *)
}
(** Something in the overworld. *)

val thing :
  ?notice:notice ->
  ?curious:curious ->
  ?facing:float ->
  ?motion:motion ->
  ?unseen_beyond:float ->
  string ->
  kind ->
  vec ->
  thing
(** A thing standing at a place. *)

(** A hazard's kind. *)
type hazard_kind =
  | Rock  (** an area slid along *)
  | Drop  (** a line fallen over *)
  | Wall  (** a line slid along *)

type hazard = { id : string; what : hazard_kind; points : vec list }
(** A hazard of the plane file. *)

(** What a point of the ground is. *)
type surface =
  | Open  (** run on *)
  | Solid  (** slid along, whichever way its side faces *)
  | Over_an_edge  (** fallen from *)

type t = {
  mutable t_ms : float;
  mutable player : vec;
  mutable camera : Sim_camera.t;
  mutable moving : float;  (** heading the player last ran *)
  mutable moved_ms : float;
      (** when it last got on: pressed against something it does not *)
  mutable fell : string option;
  mutable wedged_ms : float;
  mutable friend_ms : float;  (** time pressed against a trailing friend *)
  mutable trace : (float * vec) list;
      (** when the player was where, newest first *)
  speed : float;
  things : thing list;
  hazards : hazard list;
  surface : vec -> surface;
  rng : Random.State.t;
}
(** The overworld at a moment. *)

val make :
  ?speed:float ->
  ?tilt:float ->
  ?rng:Random.State.t ->
  ?hazards:hazard list ->
  ?surface:(vec -> surface) ->
  thing list ->
  t
(** The player at the plane's origin among these things, the camera looking
    along y and [tilt] down (24 degrees, as on most walks, if not given). The
    ground is open but for the hazards, unless told. The things are the world's
    own from here on: they move. *)

val still : float
(** A stick this small does not move the player. *)

val run : heading:float -> left:float * float -> dt_ms:float -> vec
(** How far the left stick takes a player on open ground, the camera heading so:
    at once, and in proportion to the push. The simulator's own rule, not
    {!Sv_motion.Motion}'s. *)

val step : t -> left:float * float -> right:float * float -> dt_ms:float -> unit
(** [dt_ms] on, the sticks held. *)

val hold : t -> right:float * float -> dt_ms:float -> unit
(** [dt_ms] on while a battle or a scene holds the overworld: the player and the
    Pokémon stand, and the right stick still turns and tilts the camera. That it
    does so in a battle's opening is taken, not measured: a walk counts the turn
    until it knows of the battle. *)

val friend_reach : float
(** A trailing friend's centre stops the player's this near: the player slides
    round it, and stands against it running straight at it. *)

val wild : thing -> bool
(** Whether a thing starts a battle on touch. *)

val touch : float
(** How near a wild Pokémon's centre comes to the player's for a battle. *)

val touching : t -> thing option
(** The wild Pokémon touching the player, if any. *)

val alert_ms : float
(** How long a "!" shows. *)

val asking : t -> thing -> bool
(** Whether a thing shows its "?" now. *)

val free : t -> from:vec -> vec -> bool
(** Whether a step from [from] meets no drop, rock or wall. *)
