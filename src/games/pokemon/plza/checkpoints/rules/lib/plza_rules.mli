(** PLZA's rules for the checkpoint engine ({!Engine_rules.GAME_RULES}). PLZA
    moves in 3D with a camera that follows the player, so there is no tile grid:
    a plan's pose is a zone (a place, and maybe a spot in it), its actions are
    timed walks ({!Walk_args}), and a checkpoint promises what the screen shows
    where it ends. They are over the engine alone, not the Pokémon rules
    ([src/pokemon/checkpoints], [docs/roadmap/plza-autostory-port.md]). Pure,
    and each part prints itself: how a plan writes them is [Plza_plan_format],
    and what a run keeps [Plza_event_snapshot]; [Plza_engine] applies the engine
    to the three. *)

module Walk_args = Walk_args
(** {!Walk_args}: a walk's legs and end. *)

(** Where the player stands: a zone ({!Engine_rules.Zone_pose}). A pose without
    a spot holds anywhere in its place. The fork's
    [PokemonLZA_AutoStoryGame.cpp] checks no pose; PLZA reads none yet, so its
    game tells no position ([None]) and the runner checks nothing until a zone
    reader comes. *)
module Pose :
  Engine_rules.POSE
    with type t = Engine_rules.Zone_pose.t
     and type observed = Engine_rules.Zone_pose.observed

(** PLZA's actions: its own event kinds. *)
module Action : sig
  type t = Walk of Walk_args.t  (** A timed walk: a plan's [walk]. *)

  include Engine_rules.ACTION with type t := t
end

module Screen_signature = Screen_signature
(** {!Screen_signature}: what the screen shows where a checkpoint starts or
    ends. *)

(** A story flag PLZA reads where a checkpoint ends. *)
type readable_flag =
  | Mystery_gift
      (** The main menu's Link Play row, drawn from 03.15-mable-reward on. *)

val readable_flags : (string * readable_flag) list
(** The story flags a PLZA checkpoint can promise at its end, by the name a plan
    gives them, each one the game reads there ([Story_flag_read] in the
    autostory): ["mystery_gift"]. The one list of them: a plan naming another
    does not decode. The story flags of [docs/design/Story-Flags.md] as the end
    reads them. *)

(** What a PLZA checkpoint promises: its [place], what the screen shows where it
    ends (unset, the series takes the next checkpoint's start signature, as a
    Pokémon checkpoint's end is the next one's start), and its [flags], story
    flags set by its end, as a Pokémon plan promises them. *)
module Postconditions : sig
  type t = { place : Screen_signature.t option; flags : string list }

  type reads = {
    screen : Screen_signature.t;  (** What the screen shows of the place. *)
    flags_read : (string * bool) list;
        (** Each promised flag read, set or clear; a flag left out was not read,
            and is not checked (so unmet). *)
  }

  include Engine_rules.POSTCONDITIONS with type t := t and type reads := reads
end

val ends_at : Action.t -> Pose.t option
(** [None]: a PLZA walk is timed legs, with no target. *)

val position : Postconditions.t -> Pose.t option
(** [None]: PLZA promises no zone. *)

val end_place : Postconditions.t -> Postconditions.t option
(** The promises when they name a [place] or [flags] (PLZA promises nothing
    else): both are read from the game where the checkpoint ends, and neither is
    a change from its start. *)

val can_change :
  Action.t Engine_rules.Event_action.t ->
  Engine_postcondition.Postcondition.result ->
  bool
(** [true]: any event may make any promise of a change. *)
