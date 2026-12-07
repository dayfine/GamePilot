(** Sword and Shield checkpoint rules. *)

module Pose = Engine_rules.Zone_pose
(** The player's zone and optional landmark. *)

(** Camera mode for a SwSh walk. *)
type walk_style =
  | Steer
      (** Fixed-camera zone (routes, towns, interiors): each leg holds a steady
          screen-relative direction. *)
  | Free_camera
      (** Free-camera zone (Wild Area, Crown Tundra): a diagonal hold orbits the
          trailing camera, so routes pair short turn legs with straight [0°]
          legs. *)

type walk = {
  legs : Engine_rules.Stick_leg.t list;
      (** Screen-relative stick holds, in route order. *)
  style : walk_style;
      (** Whether the walk runs in a fixed-camera or free-camera zone. *)
  endpoint : Engine_rules.Stick_endpoint.t option;
      (** The event required on the last leg, or [None] to finish all legs. *)
  stop_on_wall : bool;
      (** Treat a stall with confirmed free control as wall arrival instead of
          sidestepping. *)
  stall_check : bool;
      (** Whether motion flow may stop a leg as a stall. [false] holds every leg
          for its full time, for a fixed-camera room where only the small player
          sprite moves and the flow reads as a stall while the player walks;
          screen endpoints, battles and unknown screens still end the walk.
          Never [false] with [stop_on_wall]: only the stall check sees a wall.
      *)
  wait_before_ms : int;  (** Delay before confirming free control. *)
  earliest_end_ms : int;
      (** Ignore an endpoint before this much of the last leg. *)
}
(** A bounded SwSh walk. *)

(** How a waypoint route's leg ends, by the waypoint map's stop names
    ([Pokemon_waypoint.Waypoint_map.stop_mode], which this rules library may not
    link). *)
module Route_stop : sig
  (** One leg's stop. *)
  type t =
    | Wall  (** A motion-flow stall at a wall or corner. *)
    | Dialog  (** A dialog box opens. *)
    | Door  (** A door or area-transition fade. *)
    | Trainer_pan  (** A trainer-sight camera pan or dialog. *)
    | Time  (** The compiled hold runs out. *)

  val all : t list
  (** Every stop, in declaration order. *)

  val name : t -> string
  (** The map's name for the stop (["wall"], ["trainer_pan"]...). *)
end

type walk_route = {
  map : string;
      (** The waypoint map's area, the base name of its file under
          [src/games/pokemon/swsh/maps/] (e.g. ["wedgehurst"]). *)
  from_node : string;
      (** The node the route starts from. The plan must have just localized the
          player there: an earlier event ends on that node by a closed-loop cue
          (a wall corner, a door or a zone entry), never by timing alone. *)
  to_node : string;  (** The node the route walks to. *)
  route_style : walk_style;  (** Fixed-camera or free-camera zone. *)
  last_stop : Route_stop.t option;
      (** Replaces the last leg's map stop (e.g. [Dialog] where a first visit
          starts a cutscene before the door), or [None] to keep the map's. *)
}
(** A route compiled from a waypoint map and walked leg by leg. *)

(** The half of a pen a herd keeps to. *)
type side =
  | West  (** The west half, swept from the west wall. *)
  | East  (** The east half, swept from the east wall. *)

val side_name : side -> string
(** ["west"] or ["east"]. *)

type herd = {
  max_steps : int;
      (** Most steps (one look and one hold) before the herd fails
          [herd_out_of_steps]. *)
  stall_steps : int;
      (** Chase steps in a row without progress before the herd stops chasing
          until the sweep's next goal. *)
  lanes : int;  (** Lanes a sweep walks north, west to east. *)
  step_ms : int;  (** The longest hold of one sweep step, with a look after. *)
  lane_ms : int;
      (** How long the stick is held east from one lane to the next. *)
  max_sweeps : int;
      (** Sweeps in a row without progress before the herd fails [herd_stalled].
      *)
  south_wall : bool;
      (** The pen is closed to the south: sweeps start from its south wall.
          Otherwise from the row the herd starts on, the pen's south edge. *)
  side : side option;
      (** Keep to one half of the pen: sweep only the [lanes] lanes from that
          side's wall, and push wool in the other half (or the middle) toward
          the side before pushing it north. [None] sweeps from the west wall and
          pushes all wool north. *)
}
(** Herding one pen of Turffield's Gym mission. *)

(** SwSh's own checkpoint actions. *)
module Action : sig
  (** A game-specific action in a checkpoint plan. *)
  type t =
    | Walk of walk  (** Steer along timed legs to an optional endpoint. *)
    | Walk_clearing_battles of walk
        (** Steer along timed legs, clearing wild battles until the endpoint. *)
    | Walk_route of walk_route
        (** Compile a route from a waypoint map and walk its legs, each to its
            edge's stop. *)
    | Mash_until_overworld of { b_after_a : bool; timeout_ms : int option }
        (** Mash A (and B when [b_after_a]) until X confirms free control,
            giving up after [timeout_ms] (the step's default when [None]). *)
    | Open_menu  (** Press X until the main menu opens. *)
    | Turn_camera of { x : float; hold_ms : int }
        (** Hold the right stick at [x] (-1 left .. 1 right) for [hold_ms]: in a
            free-camera zone this turns the camera around the player, so the
            next leg's heading 0 points somewhere new. One continuous hold turns
            the same amount each time; the same total split into taps does not.
        *)
    | Align_camera of { landmark : Camera_aim.landmark }
        (** Tap the right stick until the far landmark the plan declares sits
            where the next leg needs it: the closed-loop aim before a leg too
            narrow for {!Turn_camera} alone. *)
    | Herd_wooloo of herd
        (** Push Wooloo north onto the mat of Turffield's Gym mission until the
            field gives way to the cutscene of a full pen. *)

  include Engine_rules.ACTION with type t := t
end

(** A checkpoint's promised end pose. *)
module Postconditions :
  Engine_rules.POSTCONDITIONS
    with type t = (Pose.t, unit) Engine_rules.Promises.with_position
     and type reads = unit

val ends_at : Action.t -> Pose.t option
(** Timed legs do not declare their target pose. *)

val position : Postconditions.t -> Pose.t option
(** The plan's promised end pose. *)

val end_place : Postconditions.t -> Postconditions.t option
(** No early end-place skip is defined. *)

val can_change :
  Action.t Engine_rules.Event_action.t ->
  Engine_postcondition.Postcondition.result ->
  bool
(** Treat any event as potentially changing the promised facts. *)

val camera_tap_rate : Camera_aim.tap_rate
(** How SwSh's free camera answers right-stick taps, for {!Action.Align_camera}:
    about 35 ms per 100 px, taps of 30 to 250 ms, the shortest moving about 60
    px, a right turn moving the scene left. *)
