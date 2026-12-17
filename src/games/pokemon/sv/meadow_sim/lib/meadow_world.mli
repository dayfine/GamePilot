(** The simulated meadow: the player run by the left stick and turned by the
    camera, rocks and walls slid along, drops fallen over, and the things that
    stand or walk there, the wild ones noticing the player in a cone and
    charging. GamePilot's own, to test a steered walk offline. *)

type vec = Meadow_geometry.vec = { x : float; y : float }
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

type size = { tall : float; wide : float; base : float }
(** A thing's height, width and height off the ground (a flyer's), in seconds of
    running. *)

val size : kind -> size
(** A kind's size, as run frames show it. *)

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
  | Home of { until_ms : float; speed : float }
      (** comes at where the player is, every step *)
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
(** Something in the meadow. *)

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

type camera = {
  focal : float;
  behind : float;
  pitch_deg : float;
  feet_row : float;
  turn_deg_per_ms : float;
  press_dead_ms : float;
      (** a press's first ms that turn the camera nothing, on top of a short
          tap's loss ({!Sv_rules.Camera_turn.turned_ms}): none measured *)
  tap_spread : float;
      (** each press turns its rate times [1 + tap_spread * N(0, 1)] *)
  auto_follow_deg_per_ms : float;
      (** camera yaw rate when running with sideways left stick and no right
          stick (~0.012 deg/ms measured in SV Area Zero) *)
}
(** The game's camera: its fit, and how fast the right stick turns it. *)

val fitted : camera
(** The camera the meadow bars' recordings were fitted to:
    {!Sv_walk.Meadow_camera}'s geometry, turning 0.092 deg/ms after 60 ms a
    press (and a short tap's loss), exactly. *)

val measured : camera
(** The camera as measured: [fitted]'s geometry, turning
    {!Sv_rules.Camera_turn.deg_per_ms} with no dead time but a short tap's loss,
    each press 2% off at random: the closed circles' tap totals spread 0.6% over
    8 to 14 taps. *)

type t = {
  mutable t_ms : float;
  mutable player : vec;
  mutable camera : float;  (** heading *)
  mutable turn_gain : float;  (** the press under way's rate, times the rate *)
  mutable moving : float;  (** heading the player last ran *)
  mutable fell : string option;
  mutable wedged_ms : float;
  mutable friend_ms : float;  (** time pressed against a trailing friend *)
  mutable trace : vec list;  (** the player's places, newest first *)
  mutable samples : Nav_metrics.sample list;
      (** per-step places and durations, newest first *)
  speed : float;
  cam : camera;
  tilt : vec;  (** the ground's rise for each second of running east, north *)
  things : thing list;
  hazards : hazard list;
  herd_colour : kind -> float;  (** how often the herd probe returns a kind *)
  rng : Random.State.t;
}
(** The meadow at a moment. *)

val make :
  ?cam:camera ->
  ?speed:float ->
  ?camera:float ->
  ?tilt:vec ->
  herd_colour:(kind -> float) ->
  rng:Random.State.t ->
  hazards:hazard list ->
  thing list ->
  t
(** The player at the plane's origin among these things. *)

val camera_yaw : t -> dead_ms:float -> Sv_rules.camera_yaw
(** The camera's turn as the walk integrates it: the world's rate, standing or
    running, after [dead_ms] each press. *)

val still : float
(** A stick this small does not move the player. *)

val step : t -> left:float * float -> right:float * float -> dt_ms:float -> unit
(** [dt_ms] on, the sticks held. *)

val friend_reach : float
(** A trailing friend's centre stops the player's this near: the player slides
    round it, and stands against it running straight at it. *)

val frame_ms : float
(** The steps a trailing friend's lag is counted in: {!Meadow_run}'s frames. *)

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
