(** Trainer battles in a row on FireRed: the plan's [train] event. Each battle
    is waited for through the lines before it, fought with {!script} to its end,
    and the lines after the last one are pressed through to a quiet overworld.
    Ported from the fork's Elite Four farmer
    (Programs/Farming/PokemonFRLG_EliteFourFarmer.cpp). Unlike the farmer: the
    move is the lead's first with PP, prompts are answered
    ({!Frlg_battle.Event_rule}), a scene brings each battle, and there is no
    turn cap (the plan knows no trainer's team). *)

type outcome =
  | Won of int  (** this many battles counted, each to its end *)
  | Lost of { battle : int; why : string }
      (** battle [battle] (from 1) failed: the lead fainted, or the script had
          no answer; the game is left in that battle *)

type game_steps = {
  await_battle : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** The lines before a battle pressed through until it starts; [Ok] at
          once if one is on the screen. *)
  fight :
    Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t ->
    Pokemon_battle.Scripted_battle.outcome;
      (** The battle played to its end. *)
  settle : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** The lines after the last battle pressed through to a quiet overworld.
      *)
  log : string -> unit;
}

val script : Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t
(** Every action menu: the lead's moves in slot order, each until it is out of
    PP. No member is sent in, so a fainted lead fails the battle, as it ends the
    farmer's run. Moves to learn are not learned, and a trainer's switch offer
    ({!Switch_offer}) gets NO. *)

val damage_script :
  Frlg_battle.Attack_choice.plan ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t
(** As {!script}, but the lead attacks only with its damaging moves, strongest
    first, then the plan's backups come in, in turn
    ({!Pokemon_battle.Battle_script.backup}). Slot 1 leads; a fainted slot 1 is
    not handled. *)

val battler_script :
  Frlg_battle.Attack_choice.plan ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t
(** As {!damage_script}, for a plan led by a battler
    ({!Frlg_battle.Attack_choice.led_by}): the battler is switched in on the
    first turn, and when it faints the backups after it are sent in, in turn. *)

val run :
  ?script:Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t ->
  game_steps ->
  battles:int ->
  (outcome, Pokemon_engine.Failure.cause) result
(** [battles] battles fought with [script] ({!script} by default), then the
    settle. [Error] when the first battle never came or the settle failed; a
    battle not won is [Ok (Lost _)]. A battle that leaves the screen counts as
    won. A quiet overworld after at least one ends the row: two battles close
    together can count as one. *)

val failure : outcome -> (unit, Pokemon_engine.Failure.cause) result
(** [Won] passes; [Lost] fails as [battle_lost], naming the battle and why. *)

val live_game_steps :
  log:(string -> unit) ->
  fight:
    (Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t ->
    Pokemon_battle.Scripted_battle.outcome) ->
  game_steps
(** The settles on the screen ({!Scene_readings}), and [fight] for the battle.
*)

val play :
  ?script:Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t ->
  log:(string -> unit) ->
  fight:
    (Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t ->
    Pokemon_battle.Scripted_battle.outcome) ->
  battles:int ->
  unit ->
  (unit, Pokemon_engine.Failure.cause) result
(** {!run} on {!live_game_steps}, judged by {!failure}. *)
