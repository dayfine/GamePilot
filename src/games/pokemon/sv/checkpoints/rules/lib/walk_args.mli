(** An SV walk as a plan writes it: either timed legs (each a camera heading and
    a time with the stick up) or a waypoint route on a north-up reference map,
    then optionally forward until a dialog box. The timed legs and the walk to
    the dialog are those of the fork's tutorial checkpoints
    (PokemonSV_AutoStoryTools.cpp, PokemonSV_WorldNavigation.cpp); waypoint
    routes extend that with closed-loop minimap positioning
    (docs/design/Waypoint-Movement.md). Pure: [Sv_plan_format]'s [Walk_decode]
    reads it from a plan. *)

type leg = Engine_rules.Stick_leg.t = { angle_deg : float; walk_ms : int }
(** One timed leg of a walk: the camera turned, then the stick up. *)

type stick_move = {
  x : float;
      (** Left stick X in [[-1., 1.]] (negative left, positive right). *)
  y : float;  (** Left stick Y in [[-1., 1.]] (negative down, positive up). *)
  hold_ms : int;  (** How long the stick is held, 800 ms released after. *)
}
(** One camera-relative stick move, for indoor walks with no minimap compass. *)

type point = { x : float; y : float }
(** A point on a north-up reference map, in minimap pixels. *)

type waypoint = { name : string; pin : point; stop_radius : float }
(** One waypoint of a route: its label, map point, and optional stop radius. *)

(** How a route is moved. *)
type move_method =
  | Walk  (** On foot, stick alone. *)
  | Run  (** On foot, faster pace. *)
  | Ride  (** Mounted on Koraidon or Miraidon. *)
  | Ride_dash  (** Mounted dash. *)
  | Glide  (** Gliding. *)
  | Fly  (** Fast-travel on the fly map. *)

type route = {
  map : string;
      (** Reference map name under [src/games/pokemon/sv/assets/maps/<map>.pgm]
          (for example ["poco_path"]). *)
  by : move_method;
      (** How the whole route is moved (currently [Walk] or [Ride]). *)
  waypoints : waypoint list;
      (** Map points walked in order, in minimap pixels of [map]. *)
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
  | Enter_door
      (** A plan's ["end": "enter_door"]: push straight forward until the
          overworld minimap disappears, sweeping alternately left and right on
          retry if blocked by a door frame. *)

type t = {
  path : path;  (** Timed legs or a waypoint route. *)
  until : until option;  (** [None]: the path alone. *)
}
(** A walk event's args. *)

val mode_name : mode -> string
(** ["directional"] or ["directional_spam_a"], as a plan writes it. *)

val mode_of_name : string -> mode option
(** {!mode_name} read back. *)

val to_string : t -> string
(** Human-readable summary of the walk's legs or route, plus its end and mode.
*)
