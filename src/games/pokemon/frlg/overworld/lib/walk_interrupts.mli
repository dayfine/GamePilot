(** What stops the player part-way through a leg on FireRed, as the walker's
    {!Grid_walker.Leg_interrupt.t}s. Ported from the fork's
    Overworld/PokemonFRLG_OverworldWalk ([LateWildBattleInterrupt],
    [WildBattleInterrupt], [LateWildBattleInterrupt], [MessageInterrupt]) and
    PokemonFRLG_OverworldWalkWatches. A wild battle is seen by its first flashes
    ({!Battle_flash}), within half a tile, else roughly by its screen
    ({!Frlg_readers.Battle_screen}) seconds later. *)

val probes : Wire.probe_spec list
(** What the interrupts read: the fade (the flash), the dialog box and the
    battle's start ({!Frlg_readers.Screen_facts.probes}). The battle itself
    subscribes its own in the flee. *)

exception Trainer_battle
(** A battle started after a message: a trainer saw the player. It can't be
    fled, so the walk stops for the caller. *)

exception Message_stuck
(** A message on the overworld did not close after its presses. *)

val late_wild_battle_delay_ms : int
(** 3700: from the step that set a wild battle off to its screen, on the Switch.
*)

val wild_flash_delay_ms : console:bool -> int
(** From the step that set a wild battle off to {!Battle_flash} firing: 250 on
    mGBA, 380 on the console (its capture shows the flash later). *)

val flash_watch_ms : int
(** 600: how long a hold on a leg with wild battles is watched after its
    release, so a battle set off by its last steps is seen by its flashes and
    timed from the hold's start like one during it. *)

val trainer_battle_watch_ms : int
(** 6000: after a message closes, how long a trainer's battle may take to show;
    the watch ends sooner once the screen stands still for 1 s with no dip
    ({!Leg_end_still}): a sign's or a Repel's message starts no battle. *)

val message_delay_ms : console:bool -> int
(** From the step that set a message off to its box being seen: 400 on mGBA (the
    sim's, not calibrated), 250 on the console. *)

type delays = { flash_ms : int; message_ms : int }
(** A wild battle's flash and a message's box, each from the step that set it
    off to its being seen ({!wild_flash_delay_ms}, {!message_delay_ms}): how an
    open leg's walker places the player when one stops it. *)

val delays : console:bool -> delays
(** mGBA's, or the console's. *)

val wild_flash :
  ?delay_ms:int ->
  flee:(unit -> (unit, Pokemon_engine.Failure.cause) result) ->
  unit ->
  Grid_walker.Leg_interrupt.t
(** A wild battle's first flashes, cleared by [flee] (which leaves the player on
    the overworld), timed back by [delay_ms] (default mGBA's). Each call watches
    with a fresh {!Battle_flash.t}. *)

val wild_battle :
  flee:(unit -> (unit, Pokemon_engine.Failure.cause) result) ->
  Grid_walker.Leg_interrupt.t
(** A wild battle's screen, when its flashes were missed; cleared by [flee]. *)

val message :
  ?delay_ms:int ->
  ?fight_trainer:(unit -> (unit, Pokemon_engine.Failure.cause) result) ->
  unit ->
  Grid_walker.Leg_interrupt.t
(** The white text box (a sign, someone speaking, a trainer who saw the player):
    B until it closes, then a watch for a trainer's battle. With
    [fight_trainer], fights the trainer (raising its failure if it fails); else
    raises {!Trainer_battle}. Raises {!Message_stuck} if the box does not close.
*)

val for_leg :
  ?delays:delays ->
  flee:(unit -> (unit, Pokemon_engine.Failure.cause) result) ->
  wild:bool ->
  unit ->
  Grid_walker.Leg_interrupt.t list
(** A battle's flashes, its screen, then a message, on a leg where a wild battle
    can start; else only a message; timed back by [delays] (default mGBA's). *)

val for_leg_fighting :
  ?delays:delays ->
  flee:(unit -> (unit, Pokemon_engine.Failure.cause) result) ->
  fight_trainer:(unit -> (unit, Pokemon_engine.Failure.cause) result) ->
  wild:bool ->
  unit ->
  Grid_walker.Leg_interrupt.t list
(** As {!for_leg}, but a trainer's battle after a message is fought with
    [fight_trainer] instead of raising {!Trainer_battle}. *)

val watched : (unit -> 'a) -> ('a, Pokemon_engine.Failure.cause) result
(** Runs the holds in [f] with {!probes} subscribed: what [f] returns, or the
    failure its interrupts stopped it with ([interrupted], [trainer_battle],
    [message_stuck], or the cause [flee] failed with). *)
