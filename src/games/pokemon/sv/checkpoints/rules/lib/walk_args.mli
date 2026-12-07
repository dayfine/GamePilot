(** An SV walk as a plan writes it: how the player travels ([by]: on foot or
    riding), then timed legs (each a camera heading and a time with the stick
    up), a waypoint route on a north-up reference map, or camera-relative stick
    moves, then optionally forward until a dialog box. The timed legs and the
    walk to the dialog are those of the fork's tutorial checkpoints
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
  jump : bool;
      (** B held with the stick (a plan's ["jump"] after the time): a jump, as
          the fork boards Cascarrafa's lift (PokemonSV_AutoStory_Segment_16.cpp,
          checkpoint 35). *)
}
(** One camera-relative stick move, for indoor walks with no minimap compass. *)

type point = { x : float; y : float }
(** A point on a north-up reference map, in minimap pixels. *)

type waypoint = { name : string; pin : point; stop_radius : float }
(** One waypoint of a route: its label, map point, and optional stop radius. *)

(** How the player travels on a walk: a plan's [by], on every path form. The
    walk gets into it before it moves (Koraidon or Miraidon mounted with Plus,
    or left with Plus); a plan presses no Plus for it. 01.20-treasure-hunt's
    first mount, the story's ride tutorial, is mashed through its prompt
    instead, and its plan gets off with a [dismount] event. *)
type travel =
  | On_foot  (** A plan's ["on_foot"], the default. *)
  | Ride  (** A plan's ["ride"]: on Koraidon or Miraidon. *)
  | Ride_dash
      (** A plan's ["dash"]: riding, the left stick clicked at the start of each
          hold so the ride dashes ({!ability} [Dash]). A ride and a dash are
          both mounted: going from one to the other presses no Plus. *)

(** What Koraidon's or Miraidon's other abilities add, each unlocked by a Path
    of Legends titan (a plan's [titan_battle] with ["unlocks"]): [Dash] (Klawf)
    is a travel ({!Ride_dash}); [Swim] (Bombirdier), [High_jump], [Glide] and
    [Climb] have no movement yet, and a walk that names one is refused at
    decode. A program's plans may name [Dash] only from the checkpoint after the
    one that unlocks it on, in run order ([Sv_autostory_series.Ability_gate]).
*)
type ability = Dash | Swim | High_jump | Glide | Climb

type route = {
  map : string;
      (** Reference map name under [src/games/pokemon/sv/assets/maps/<map>.pgm]
          (for example ["poco_path"]). *)
  start : point option;
      (** A plan's ["start"]: where the walk starts on [map] (its checkpoint's
          save spot), trusted over a first read more than 30 px from it. *)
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
  | Talk_probe
      (** A plan's ["end": "talk_probe"]: push forward pressing A until a dialog
          box shows, sweeping alternately left and right between pushes, as
          [Enter_door] does: for a small thing to talk to (a base gate's bell)
          that a minimap read cannot put the player squarely in front of. *)
  | Battle
      (** A plan's ["end": "battle"], after a [route] alone: the walk ends when
          a battle's action menu shows, and no battle is fled (a Titan cannot
          be). As the fork's overworld walk that stops at a battle
          (PokemonSV_AutoStoryTools.cpp): the stick held forward (40 s at most)
          until the minimap goes, then up to 60 s for the battle menu, A on each
          dialog box on the way. The walk leaves the player in the battle, so no
          Plus is pressed after it. *)

type t = {
  by : travel;  (** How the whole walk travels. *)
  recenter : bool;
      (** A plan's ["recenter": true]: L pressed once after getting into [by]
          and before the path (the camera swung behind the player), as
          02.05-olive-roll-trainer-1 pressed it by hand. Default [false]. *)
  path : path;  (** Timed legs, a waypoint route, or stick moves. *)
  until : until option;  (** [None]: the path alone. *)
}
(** A walk event's args. *)

val travel_name : travel -> string
(** ["on_foot"], ["ride"] or ["dash"], as a plan writes it. *)

val travel_of_name : string -> travel option
(** {!travel_name} read back. *)

val mounted : travel -> bool
(** On Koraidon or Miraidon: {!Ride} or {!Ride_dash}. *)

val travel_ability : travel -> ability option
(** The ability a travel needs: [Some Dash] for {!Ride_dash}, else [None]. *)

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
    end and mode. *)
