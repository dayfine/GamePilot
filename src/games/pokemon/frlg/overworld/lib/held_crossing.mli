(** A surfed leg across the sight of trainers not beaten yet, held whole: a
    trainer who sees the player stops them, and their text is the hold's
    interrupt, read by the dialog box ({!Frlg_readers.Dialog}) as any message on
    a leg. The trainer is fought, and the player reckoned on the tile the text's
    timing puts them on, among the tiles a trainer may see; the walk then goes
    on from there, round where the trainer may stand.

    pokefirered checks trainers' sight on every frame the player takes input
    ([ProcessPlayerFieldInput] calls [CheckForTrainersWantingBattle],
    src/field_control_avatar.c), each trainer only the way they face
    ([GetTrainerApproachDistance], src/trainer_see.c). A swimmer who looks
    around (Route 20's Shirley) or paces a loop (Barry, Darrin) may so see the
    player on any tile of their sight, at any time, even standing still after a
    leg: a watch after each step cannot tell where they will. The player stops
    on the tile they stood on when seen; the text follows by
    {!Trainer_sight.text_shows_ms}.

    GamePilot's own: the fork walks no water, and on land walks a crossed leg a
    piece at a time ({!Trainer_crossing}), which stays the land walk's. *)

open Grid_maps

type leg = Trainer_crossing.leg
(** A planned leg. *)

(** How a held leg's hold ended. *)
type held =
  | Held_whole  (** The hold ended with nothing seen. *)
  | Wild_stop of { tiles : int }
      (** A wild battle stopped the hold and was fled; [tiles]: how many the
          battle's timing says were walked. *)
  | Trainer_text of {
      elapsed_ms : int;  (** From the hold's start to the text read. *)
      tile_ms : int;  (** The hold's time a tile. *)
      fought : (unit, Pokemon_engine.Failure.cause) result;
          (** The trainer's battle, played from the text. *)
    }  (** A trainer's text stopped the hold, and their battle was fought. *)

(** What the watch after a whole hold saw. *)
type after =
  | Quiet  (** Nothing showed. *)
  | Trainer_after of (unit, Pokemon_engine.Failure.cause) result
      (** A trainer's text, their battle fought: they saw the player standing on
          the leg's end. *)

type game_steps = {
  hold_leg : leg -> (held, Pokemon_engine.Failure.cause) result;
      (** Holds the leg whole, stopping at the first wild battle or text; an
          error for a leg it can't hold. *)
  watch_after : unit -> after;
      (** After a whole hold: watches for a trainer who sees the player standing
          there, and flees a wild battle the last step set off. *)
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
(** Holds the leg whole; after a wild battle, the rest of it from where the
    battle's timing puts the player. Fails as the trainer's battle does, or as
    [trainer_unplaced] when a text shows on a leg no trainer may see. *)
