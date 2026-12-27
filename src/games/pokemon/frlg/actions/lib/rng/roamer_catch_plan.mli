(** The ["roamer_catch"] action's plan and its catch policy: a trapping move on
    turn 1, one fixed-damage chip while the foe's HP is high, a status move
    re-applied whenever it wears off, then balls. In ["mode": "bank"] no ball:
    once the foe reads asleep at or below [chip_above], RUN, so the save keeps
    its HP and sleep for the catch tries ({!decide}). Pure. GamePilot's own: the
    fork catches a roamer with a Master Ball on turn 1. *)

(** What the battle is for. *)
type mode =
  | Catch  (** catch it with the plan's ball (the default) *)
  | Bank
      (** wind it down and put it to sleep, then run: a roamer keeps its HP and
          status after a battle we ran from (pret battle_main.c,
          UpdateRoamerHPStatus), and the save that follows keeps them *)
  | Chip
      (** one chip and no trap: the untrapped roamer runs on its first turn
          (AI_Roaming), so it never gets a turn to Roar; it keeps the HP lost,
          and the save that follows keeps it *)

type t = {
  capture : Capture_plan.t;
      (** The roamer (["species"], or ["species_option"]'s run option), the ball
          and the ball budget (["balls"]). *)
  catcher : string;  (** The lead that traps and sleeps it, e.g. haunter. *)
  catcher_level : int;
      (** Its lowest level, e.g. 100: high enough to move before the roamer
          flees. *)
  trap_move : string;  (** Used on turn 1, e.g. mean-look. *)
  chip_move : string;  (** Used while the foe's HP is high, e.g. night-shade. *)
  status_move : string;  (** e.g. hypnosis. *)
  chip_above : float;
      (** The foe's HP ratio above which the chip is used: 0.67 keeps a fixed
          100 damage off a Lv 50 roamer's last 150 HP. *)
  medicines : string list;  (** HP medicines for the catcher, by slug. *)
  status_cures : string list;
      (** Cures for the catcher's status, by slug ({!Catch_medicines}): Spark's
          paralysis lets the roamer move first, and its Roar ends the battle. *)
  from_fly_spot : bool;
      (** The event before landed on Celadon City's fly spot: the first search
          does not fly there again. *)
  lost_battles : int;
      (** Flights before the catch fails for a reload: a roamer that fled is
          hunted again, its HP and status kept (a Roar always reloads). *)
  mode : mode;  (** ["mode"]: ["catch"], ["bank"] or ["chip"]. *)
  x_accuracy : int;
      (** ["x_accuracy"], default 0: X Accuracies a catch uses in each battle
          before its first ball. *)
  taunt_move : string option;
      (** ["taunt_move"], e.g. taunt: a catch uses it on the turns the roamer
          may wake and Roar ({!Taunt_turns}); none by default. *)
  saved_sleep : int;
      (** ["saved_sleep"], default 0: the sleep turns the save holds for the
          roamer. *)
}
(** One roamer catch: what is caught with what, and by whom. *)

type moves = { trap : int; chip : int; status : int; taunt : int option }
(** The moves' slots (from 1) on the catcher's move list; [taunt] only with a
    [taunt_move]. *)

val default_lost_battles : int
(** 30: flights hunted again before the catch reloads. *)

val decode :
  ?options:Run_options.t ->
  Json_field.obj ->
  (t, Pokemon_engine.Failure.cause) result
(** The plan's fields as {!t} names them (["chip_above_percent"] 1-99, default
    67; ["catcher_level"] 1-100; optional ["medicines"], ["status_cures"],
    ["lost_battles"], ["from_fly_spot"] and ["mode"]), and
    {!Capture_plan.read}'s fields with [--options] applied. *)

val banks : Json_field.obj -> bool
(** The plan's args say ["mode": "bank"] or ["chip"] (read without decoding the
    rest): no ball is used and no one joins. *)

val moves : t -> string list -> (moves, string) result
(** The slots of the plan's moves among the catcher's known moves, in order;
    [Error] naming each move it does not know. *)

val policy : t -> moves -> Pokemon_catch.Catch_state.policy
(** The catcher alone in slot 1, no send-in after a faint (the catch pauses), no
    wall: Mean Look as a one-use setup, the chip as a heavy chipper down to
    [chip_above], the status move re-applied, then balls up to the budget. *)

val banked : t -> Pokemon_catch.Catch_state.t -> bool
(** The foe reads asleep with its HP read at or below [chip_above]: what a bank
    leaves in the save. *)

val decide :
  t ->
  moves ->
  Pokemon_catch.Catch_state.policy ->
  Pokemon_catch.Catch_state.t ->
  Pokemon_catch.Catch_state.command
(** The command at an action menu, for one battle: the policy's, but a catch
    puts a due [taunt_move] ({!Taunt_turns.due}), then its [x_accuracy] X
    Accuracies, in its balls' place; a bank runs once {!banked} (on turn 1 from
    a banked save) and pauses in theirs. *)
