(** An SV walk as a plan writes it: travel mode ([by]), a path (timed legs,
    waypoint route, or camera-relative stick moves), and an optional end
    condition. Timed legs and dialog ends follow PokemonSV_AutoStoryTools.cpp
    and PokemonSV_WorldNavigation.cpp; waypoint routes add closed-loop minimap
    positioning (docs/design/Waypoint-Movement.md). *)

type leg = Engine_rules.Stick_leg.t = { angle_deg : float; walk_ms : int }
(** One timed leg of a walk: the camera turned, then the stick up. *)

type stick_move = {
  x : float;
      (** Left stick X in [[-1., 1.]] (negative left, positive right). *)
  y : float;  (** Left stick Y in [[-1., 1.]] (negative down, positive up). *)
  right_stick : float * float;
      (** Right stick (camera) [(x, y)], each in [[-1., 1.]]; [(0., 0.)],
          centred, unless a plan's item is [[x, y, right x, right y, ms]]. *)
  hold_ms : int;
      (** How long the stick is held: 800 ms released after under [Sticks], none
          under [Timed_sticks]. *)
  jump : bool;
      (** B held with the stick (a plan's ["jump"] after the time): a jump, as
          the fork boards Cascarrafa's lift (PokemonSV_AutoStory_Segment_16.cpp,
          checkpoint 35). *)
  dash : bool;
      (** The left stick clicked and held with the move (a plan's ["dash"] after
          the time): a ride dashes, as the hand drives it. *)
}
(** One camera-relative stick move, for walks with no minimap compass. *)

type point = { x : float; y : float }
(** A point on a north-up reference map, in minimap pixels. *)

type waypoint = {
  name : string;
  pin : point;
  stop_radius : float;
  confirm : bool;
      (** A plan's ["confirm": true]: a high-risk waypoint (a ramp's foot under
          a cliff) the walk arrives at only on a read that stands. *)
  steady : bool;
      (** A plan's ["steady": true] on a ride: the leg into this waypoint runs
          on a narrow stretch (a ridge over the sea) and is ridden steadily, in
          short slow holds from reads that agree and lie on the route
          ([Sv_walk.Steady_ride]). *)
  aim : bool;
      (** A plan's ["aim": true] on a ride: a straight hold into this waypoint,
          no minimap correction; aim points in a row, up to a confirm one, share
          one hold with no camera turn. A confirm reads the map and aims again
          until the read is within its radius (12 px at least). *)
}
(** One waypoint of a route: its label, map point, optional stop radius, whether
    its arrival must be confirmed, and whether it is ridden steadily or aimed.
*)

(** How the player travels on a walk (a plan's [by]): the walk mounts or
    dismounts Koraidon/Miraidon as needed before moving. *)
type travel =
  | On_foot  (** A plan's ["on_foot"], the default. *)
  | Ride  (** A plan's ["ride"]: on Koraidon or Miraidon. *)
  | Ride_dash
      (** A plan's ["dash"]: riding, the left stick clicked at the start of each
          hold so the ride dashes ({!ability} [Dash]). A ride and a dash are
          both mounted: going from one to the other presses no Plus. *)

(** Ride abilities unlocked by Path of Legends titans: [Dash] is {!Ride_dash}
    (gated after its unlocking checkpoint); [Swim], [High_jump], [Glide] and
    [Climb] are not yet playable and refused at decode. *)
type ability = Dash | Swim | High_jump | Glide | Climb

type route = {
  map : string;
      (** Reference map name under [src/games/pokemon/sv/assets/maps/<map>.pgm]
          (for example ["poco_path"]). *)
  start : point option;
      (** A plan's ["start"]: where the walk starts on [map] (its checkpoint's
          save spot), e.g. ["start": [452, 794]]. The walk fails [off_start]
          before moving unless two agreeing reads fall within 30 px of it. *)
  waypoints : waypoint list;
      (** Map points walked in order, in minimap pixels of [map]. *)
  dash_from_px : float option;
      (** A plan's ["dash_from_px"] on a ride: a steered ride dashes ({!ability}
          [Dash]) when the route left to its next stop (a confirm waypoint or
          the end) is this many minimap px or more, a held move when it is.
          [None]: rides. GamePilot's own; the fork's walks do not dash. *)
  start_unread : bool;
      (** A plan's ["start_unread": true]: [start] is where no reader sees the
          player (icons over the minimap, a cave roof), so the walk takes it as
          given and makes no first read; a later read or confirm waypoint proves
          the place. *)
  ride_speed : float option;
      (** A plan's ["ride_speed"] on a ride with no [dash_from_px]: the mount's
          speed here in minimap px per second, at which the route's steered
          runs, held walks and aim holds are sized and reckoned (a steady
          stretch keeps its own). [None]: the usual ({!Sv_walk.Map_walk}). *)
}
(** A closed-loop waypoint route on a reference map. *)

(** How the walk moves before its optional [until] stop. *)
type path =
  | Legs of leg list
      (** Timed legs played in order; each after the first is skipped once the
          talk has started (a dialog box, or no overworld). *)
  | Route of route  (** Waypoints walked closed-loop. *)
  | Sticks of stick_move list
      (** Camera-relative indoor stick moves played in order; each after the
          first is skipped once a dialog starts. *)
  | Timed_sticks of stick_move list
      (** A plan's ["timed_sticks"]: a recorded stick sequence played back to
          back with no rest (the fork's Snow Slope Run, Segment_30.cpp, stops
          when the minimap goes); [(0, 0)] waits. With a [wild_move], a wild
          battle's menu cuts it and the rest plays after the battle. *)
  | Way_from of { route : string }
      (** A plan's ["way_from"]: along this route's places, by where maps show
          the player while the walk runs, until a talk. On foot, with
          [Flee_and_go]. *)

(** How the walk goes forward until the dialog, as the fork's walks choose. *)
type mode =
  | Directional  (** A plan's ["directional"], the default: the stick only. *)
  | Directional_spam_a
      (** A plan's ["directional_spam_a"]: the stick held while A is mashed. *)

(** What ends the walk after its path. *)
type until =
  | Dialog of mode
      (** A plan's ["end": "dialog"]: polled 500 ms forward steps until a dialog
          box shows (kept for recorded early-tutorial wire logs). *)
  | Dialog_race of { mode : mode; stick : float * float }
      (** A plan's ["end": "dialog_race"]: one continuous stick hold in [stick]
          (default [(0., 1.)] forward), cancelled via [Effects.race] the moment
          a dialog box shows. *)
  | Dialog_if_any
      (** A plan's ["end": "dialog_if_any"] (on foot, after a [route] ending on
          a confirm waypoint): as [Dialog]'s route, a talk stops it; with no
          talk the confirmed arrival stands, for a scene a save past it skips
          ({!Walk_end}; its events' [skip_if] ["no_talk_shows"]). *)
  | Enter_door
      (** A plan's ["end": "enter_door"]: push straight forward until the
          overworld minimap disappears, sweeping alternately left and right on
          retry if blocked by a door frame. *)
  | Area_change
      (** A plan's ["end": "area_change"] (after ["legs"]): the legs stop at the
          fade into a load (a tunnel, stairs) and hold nothing after it;
          [no_area_change] when they run out with no fade
          ({!Sv_walk.Area_change_hold}). *)
  | Talk_probe
      (** A plan's ["end": "talk_probe"]: push forward pressing A until a dialog
          box shows, sweeping alternately left and right between pushes, as
          [Enter_door] does: for a small thing to talk to (a base gate's bell)
          that a minimap read cannot put the player squarely in front of. *)
  | Battle
      (** A plan's ["end": "battle"] (after a [route]): walks forward until a
          battle action menu shows (PokemonSV_AutoStoryTools.cpp), without
          fleeing or dismounting. *)
  | Orthworm_in_sight
      (** A plan's ["end": "orthworm_in_sight"]: after the path, Orthworm in
          sight ({!Sv_readers.Orthworm_in_sight}) or the walk fails, so a missed
          Titan chase never saves. GamePilot's own; the fork checks nothing. *)
  | Gym_icon_door of { aim_offset_px : float * float }
      (** A plan's ["end": "gym_icon_door"]: on foot toward the minimap's Gym
          icon plus [aim_offset_px] (1080p minimap px, x right, y down) until
          the door's fade. Reads only Glaseado's Ice badge today
          ({!Sv_readers.Minimap_gym_icon}). GamePilot's own. *)
  | Titan_battle
      (** A plan's ["end": "titan_battle"]: the path's legs ride at a Titan and
          go through its talk to its battle's menu (no ball button); the walk
          fails unless the path ends there. GamePilot's own. *)
  | Objective_marker_shown
      (** A plan's ["end": "objective_marker_shown"]: after the path, an
          objective's marker reads on the minimap or the walk fails, so a ride
          that missed a Titan's ground never saves. GamePilot's own. *)
  | Objective_marker_near
      (** A plan's ["end": "objective_marker_near"]: after the path, a ride at
          the objective's marker until it reads close by. GamePilot's own. *)

(** What a walk does with a wild battle that interrupts it. *)
type wild =
  | Fight of int option
      (** A plan's ["wild_move"]: the move slot (0..3) the battle fights with
          first, then the slots after it up to 3 as each is refused, never
          lower. [None], the default: A on the cursor's move, where SV puts it
          (slot 0 when a battle starts, else last turn's move). *)
  | Flee
      (** A plan's ["wild": "flee"]: Run at once, for a stretch whose wild
          Pokémon are many and not worth the PP; a battle that starts soon after
          a flee is fought, as the Pokémon fled from stays beside the player
          ({!Sv_walk.Wild_battle_policy}). *)
  | Flee_and_go
      (** A plan's ["wild": "flee_and_go"]: Run from every battle and go on at
          once, with no camera turn back, where standing still draws the next
          battle and the N gives no heading (Area Zero). GamePilot's own. *)
  | Abort
      (** A plan's ["wild": "abort"]: Run, then fail the walk, for a replayed
          stretch a battle displaces (a take-off for a glide): the checkpoint
          reloads instead of replaying on from the wrong spot. *)

type stay_centred = { max_ratio : float }
(** A plan's ["stay_centred": {"max_ratio": r}] on legs: the walk fails
    [off_centre] when two minimap reads in a row put the player further than [r]
    half widths from a corridor's centre line ({!Sv_readers.Minimap_corridor}).
*)

(** Walkable Area Zero floor palette for corridor edge steering. *)
type corridor_surface =
  | Grass  (** Green Area Zero meadow grass. *)
  | Rock_trail  (** Brown/tan dirt and rock ramp surface. *)
  | Cave_stone  (** Blue-grey Crystal Cavern stone floor. *)

type t = {
  by : travel;  (** How the whole walk travels. *)
  recenter : bool;
      (** A plan's ["recenter": true]: press L once after entering [by] and
          before the path to swing the camera behind the player. Default
          [false]. *)
  path : path;  (** Timed legs, a waypoint route, or stick moves. *)
  until : until option;  (** [None]: the path alone. *)
  wild : wild;  (** How a wild battle met on the walk ends. *)
  stay_centred : stay_centred option;
      (** Legs' holds checked against a corridor's centre; [None]: unchecked. *)
  steer : bool;
      (** A plan's ["steer": true] on legs: the camera's heading read once and
          each leg's heading played with the stick from it, back to back, with
          no camera turn. Default [false]: the camera turns to each leg. *)
  dodge_pokemon : bool;
      (** A plan's ["dodge_pokemon": true] on timed sticks with
          ["wild": "flee_and_go"]: the sticks turned around wild Pokémon and
          from a rock that holds the player, then back to their line. On foot
          every [wild] but [Fight] does so without it. GamePilot's own. *)
  follow : Camera_aim.landmark option;
      (** A plan's ["follow": {landmark}] on timed sticks with
          ["wild": "flee_and_go"]: the camera tapped toward the landmark's
          target while the sticks play, with no stop. GamePilot's own. *)
  arrive_x_px : int option;
      (** A plan's ["arrive_x_px"] with [follow]: the walk ends at once when the
          followed landmark shows at or right of this x (1920-wide pixels), as a
          near item beam slides past the player's right. GamePilot's own.
          Default [None]: the sticks' time alone. *)
  lanes : bool;
      (** A plan's ["lanes": true] on timed sticks with ["wild": "flee_and_go"],
          the camera at its top pitch: the sticks turned to where the ground
          ahead is grass ({!Sv_readers.Ground_ahead}) and back onto their line.
          GamePilot's own. Default [false]. *)
  rim : float;
      (** A plan's ["rim": "right"] ([1.]) or ["left"] ([-1.]) with [lanes]: a
          ledge's rim runs along that side, and the ground past it is a drop, so
          the sticks never turn to that side around what is not grass. Default
          [0.]: no rim. *)
  no_dialog : bool;
      (** A plan's ["no_dialog": true] on timed sticks with
          ["wild": "flee_and_go"]: a dialog that cuts the leg (on open ground, a
          fall's warp back) fails it instead of ending it. Default [false].
          GamePilot's own. *)
  keyframe : Keyframe_gate.t option;
      (** A plan's ["end": "keyframe"] with its gate, on timed sticks with
          ["wild": "flee_and_go"]: the walk stops once the gate holds, and fails
          [keyframe_not_reached] if the sticks run out first. *)
  keyframe_steer : Keyframe_steer.t option;
      (** A plan's ["keyframe_steer"] on timed sticks with
          ["wild": "flee_and_go"]: the camera tapped back onto the heading its
          waypoint key frames want while the sticks play, and after a fled
          battle turned to the nearest one. GamePilot's own. *)
  corridor : corridor_surface option;
      (** A plan's ["corridor"] (["grass"], ["rock_trail"], ["cave_stone"]) on
          timed sticks with ["wild": "flee_and_go"]: subscribes live surface
          edge sectors to steer away from walls/drops and visual stall
          detection. GamePilot's own. Default [None]. *)
}
(** A walk event's args. *)

val default : t
(** Each field neutral: on foot, no recenter, no legs, no end, a wild battle
    fought with the cursor's move, no centre check, no steer. A walk is written
    as [{ Walk_args.default with <the fields it sets> }]. *)

val travel_name : travel -> string
(** ["on_foot"], ["ride"] or ["dash"], as a plan writes it. *)

val travel_of_name : string -> travel option
(** {!travel_name} read back. *)

val mounted : travel -> bool
(** On Koraidon or Miraidon: {!Ride} or {!Ride_dash}. *)

val travel_ability : travel -> ability option
(** The ability a travel needs: [Some Dash] for {!Ride_dash}, else [None]. *)

val walk_ability : t -> ability option
(** The ability a walk needs: its {!travel_ability}, or [Some Dash] for a
    route's [dash_from_px]. *)

val ability_name : ability -> string
(** ["dash"], ["swim"], ["high_jump"], ["glide"] or ["climb"], as a plan would
    write it. *)

val ability_of_name : string -> ability option
(** {!ability_name} read back. *)

val stick_of_direction : string -> (float * float) option
(** A plan's named stick direction, camera-relative: ["forward"] [(0., 1.)],
    ["back"] [(0., -1.)], ["left"] [(-1., 0.)], ["right"] [(1., 0.)]. *)

val mode_name : mode -> string
(** ["directional"] or ["directional_spam_a"], as a plan writes it. *)

val mode_of_name : string -> mode option
(** {!mode_name} read back. *)

val to_string : t -> string
(** Human-readable summary of the walk: ["by ride"] or ["by dash"] when it
    rides, ["recenter"] when it recenters, its legs, route or sticks, then its
    end and mode, then ["wild_move N"] or ["wild flee"] when it names one, then
    ["stay_centred R"] when it checks. *)
