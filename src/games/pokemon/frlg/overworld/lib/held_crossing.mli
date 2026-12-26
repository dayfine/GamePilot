(** A surfed leg across the sight of trainers not beaten yet, held whole: a
    trainer's text is the hold's interrupt; the trainer is fought, and the
    player reckoned on the tile the text's timing puts them on.

    Why whole: pokefirered checks sight on every frame the player takes input
    ([CheckForTrainersWantingBattle]), so a swimmer who turns or paces may see
    the player on any tile at any time. GamePilot's own: the fork walks no
    water. *)

open Grid_maps

type leg = Trainer_crossing.leg
(** A planned leg. *)

(** How a held leg's hold ended. *)
type held =
  | Held_whole  (** The hold ended with nothing seen. *)
  | Stopped_short of { tiles : int }
      (** A wild battle, fled, or a message no battle followed (a Repel's end),
          closed, stopped the hold; [tiles]: how many its timing says were
          walked. *)
  | Trainer_text of {
      elapsed_ms : int;  (** From the hold's start to the text read. *)
      tile_ms : int;  (** The hold's time a tile. *)
      fought : (unit, Pokemon_engine.Failure.cause) result;
          (** The trainer's battle, played from the text. *)
    }  (** A trainer's text stopped the hold, and their battle was fought. *)

(** What the watch after a whole hold saw. *)
type after =
  | Quiet  (** No trainer's battle: nothing showed, or only a message. *)
  | Trainer_after of {
      elapsed_ms : int;  (** From the hold's start to the text read. *)
      tile_ms : int;  (** The hold's time a tile. *)
      fought : (unit, Pokemon_engine.Failure.cause) result;
          (** The trainer's battle, played from the text. *)
    }
      (** A trainer's text, their battle fought: they saw the player on the
          leg's end, or stopped on a tile before it, their text slower than the
          rest of the hold (a swimmer 3 tiles off speaks 1.8s after the stop).
      *)

type game_steps = {
  hold_leg : leg -> (held, Pokemon_engine.Failure.cause) result;
      (** Holds the leg whole, stopping at the first wild battle or text; an
          error for a leg it can't hold. *)
  watch_after : unit -> after;
      (** After a whole hold: watches for a trainer's text, timed from the
          hold's start, closes a message no battle follows, and flees a wild
          battle the last step set off. *)
  log : string -> unit;
}
(** What a held crossing does in the game. *)

type candidate = {
  steps : int;  (** Steps from the leg's start, 0 for the start. *)
  place : Connected_maps.place;
  trainers : Trainer_sight.trainer list;  (** Those who may see it. *)
  earliest_ms : int;
      (** From the hold's start, the earliest a text from a trainer who saw the
          player there may show. *)
  latest_ms : int option;
      (** The latest; [None] on the leg's end, where the player stands on. *)
}
(** A tile a trainer may stop the player on. *)

val candidates :
  Frlg_steps.world ->
  beaten:Trainer_sight.trainer list ->
  tile_ms:int ->
  leg ->
  candidate list
(** The leg's start and its tiles (before a warp) that a trainer not in [beaten]
    may see, in order, up to the first one a trainer always sees
    ({!Trainer_sight.always_sees}), past which the player never gets. *)

val watched :
  Frlg_steps.world -> beaten:Trainer_sight.trainer list -> leg -> bool
(** Whether a trainer not in [beaten] may see the player on the leg: some
    {!candidates}. *)

val passing_preferred_ms : int
(** 60 (under half the 134ms a surfed step toward a trainer moves their text
    by): a text that fits a tile the hold passed within this is taken for that
    tile's, not the leg's end, where the player stands on and any later text
    fits. *)

val stopped_on :
  Frlg_steps.world ->
  beaten:Trainer_sight.trainer list ->
  tile_ms:int ->
  elapsed_ms:int ->
  leg ->
  candidate option
(** Where a text [elapsed_ms] into the hold stopped the player: the candidate
    whose window it misses least (the leg's end counted {!passing_preferred_ms}
    farther); the first on a tie. *)

val walk :
  game_steps ->
  Frlg_steps.world ->
  beaten:Trainer_sight.trainer list ->
  leg ->
  (Trainer_crossing.outcome, Pokemon_engine.Failure.cause) result
(** Holds the leg whole; after a wild battle or a message, the rest of it from
    where its timing puts the player. Fails as the trainer's battle does, or as
    [trainer_unplaced] when a text shows on a leg no trainer may see. *)
