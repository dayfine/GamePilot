(** Trainer battles in a row on FireRed: the plan's [train] event. Each battle
    is waited for through the lines before it, fought with {!script} to its end,
    and the lines after the last one are pressed through to a quiet overworld. A
    scene that chains battles (pokefirered data/maps/ThreeIsland/scripts.inc:
    three Biker goons, then Cue Ball Paxton, each with their lines before and
    after) is one [train] event.

    Ported from the fork's Elite Four farmer
    (Programs/Farming/PokemonFRLG_EliteFourFarmer.cpp): the attacker attacks at
    each battle menu and the text is pressed through until the menu comes back
    or the battle ends, a fainted attacker is a lost run, and B is pressed until
    the trainer's last lines close. Where we differ:
    - the move is the first of the lead's slots not out of PP, where the farmer
      picks one per opposing species from its plan;
    - the prompts are read and answered ({!Frlg_battle.Event_rule}) where the
      farmer mashes B;
    - the battles are not walked to, a scene brings each one, and the lines
      before each are pressed through until the battle shows
      ({!Scene_readings.until_battle}), where the farmer mashes B until the
      battle menu;
    - there is no turn cap: the farmer fails a battle that runs past three turns
      per Pokémon the trainer has, while the plan here does not know the
      trainers' teams, so a battle ends only by its end or a battle step's
      timeout;
    - the settle after the last battle passes on a quiet overworld, where the
      farmer fails when no dialogue shows within 20 s. *)

type outcome =
  | Won of int  (** this many battles, each to its end *)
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
(** Every action menu: the lead's moves in slot order, each until the game
    refuses it for want of PP. No member is sent in, so a fainted lead fails the
    battle, as it ends the farmer's run. Moves to learn are not learned, and a
    trainer's "Will ... change POKéMON?" (the Shift battle style, read by
    {!Switch_offer}) gets NO, as {!Pokemon_battle.Scripted_battle} answers every
    {!Pokemon_battle.Battle.Switch_offer}. *)

val damage_script :
  Frlg_battle.Attack_choice.plan ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t
(** As {!script}, but the lead attacks only with its damaging moves, strongest
    first, and once none is left with PP (or it has none) the plan's backups
    come in, in turn, each with its own
    ({!Pokemon_battle.Battle_script.backup}). For a party read before the
    battle, slot 1 its lead (a fainted slot 1 is not handled: the game leads
    with the first healthy member). Where we differ from the farmer: it names a
    move per opposing species, where the plan here knows no trainer's team. *)

val run :
  ?script:Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t ->
  game_steps ->
  battles:int ->
  (outcome, Pokemon_engine.Failure.cause) result
(** [battles] battles fought with [script] ({!script} by default), then the
    settle. [Error] when a battle never came (the overworld went quiet first) or
    the settle failed; a battle fought and not won is [Ok (Lost _)], for the
    caller to judge. A battle that leaves the screen counts as won: losing one
    shows the party list first (the lead fainted, members left), which fails the
    script. A whiteout with no member left would count as won; the checkpoint's
    money and position catch it. *)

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
