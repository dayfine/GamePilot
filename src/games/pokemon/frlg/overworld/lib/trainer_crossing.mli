(** A walk leg that crosses the sight of a trainer not beaten yet
    ({!Trainer_sight}), walked a piece at a time, each ending on the next tile a
    trainer may see, with a watch for the trainer. A trainer who speaks is
    fought, and the walk stops there for the caller to plan round them.

    Ported from the fork's Overworld/PokemonFRLG_OverworldTrainerCrossing,
    OverworldRecoveryWalk and OverworldReanchor. Where we differ: the fork holds
    the whole leg and reckons the stop from its timing; a wandering trainer may
    see more than one tile, so here the tile is fixed first. *)

open Grid_maps

(** What the watch after a step onto a seen tile saw. *)
type sighting =
  | Spoke  (** A text: a trainer's, or a message such as a Repel's end. *)
  | Wild_battle  (** A battle with no text first, set off by the step. *)
  | Nobody  (** Nothing by the end of the watch. *)

(** What counting a piece from the screen found. *)
type piece_end =
  | Whole
      (** All its tiles walked, or no clear count: of an open piece only when no
          wild battle was fled since its hold. *)
  | Held_again
      (** Someone stood in the way: its last tiles were held again, to be
          watched and counted in turn. *)

(** What a text on the screen turned out to be, once closed. *)
type text_end =
  | Trainer_fought  (** A trainer's: their battle followed and is over. *)
  | Message_closed  (** A message no battle follows, such as a Repel's end. *)

type game_steps = {
  walk_piece : seen:bool -> Connected_maps.place Grid_planning.Leg.t -> unit;
      (** Walks a piece from its start to its end; [seen]: it ends on a tile a
          trainer may see, so its text is not pressed through after it, and its
          tiles are left to [count_piece]. *)
  count_piece : unit -> (piece_end, Pokemon_engine.Failure.cause) result;
      (** Counts the last [seen] piece's tiles, no text on the screen
          ({!Walked_tiles.count_hold}, a battle [flee] ran from since the hold
          its [late_battle]). *)
  await_trainer : watch_ms:int -> sighting;
      (** Watches for [watch_ms] for what a trainer's sight sets off. *)
  flee : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** Runs from a wild battle a step set off, back to the overworld. *)
  answer_text : unit -> (text_end, Pokemon_engine.Failure.cause) result;
      (** Closes the text on the screen and plays the battle that follows it, if
          any, to the overworld after it. *)
  log : string -> unit;  (** Where the crossing says what it saw. *)
}
(** What a crossing reads and does in the game. *)

(** How a crossed leg ended. *)
type outcome =
  | Walked  (** On the leg's end, no trainer fought. *)
  | Stopped_by_trainer of {
      world : Frlg_steps.world;
          (** The world with the trainer on the tiles they may have walked up to
              ({!Frlg_steps.with_walked_up}), and off their own when only one
              may have come ({!Trainer_sight.away_from_home}). *)
      at : Connected_maps.place;
          (** Where the trainer stopped the player, facing the leg's way. *)
      fought : Trainer_sight.trainer list;
          (** The trainers who may have seen the player there, now beaten. *)
    }

type leg = Connected_maps.place Grid_planning.Leg.t
(** A planned leg between places on the connected maps. *)

val leg_steps :
  Frlg_steps.world ->
  leg ->
  int ->
  Connected_maps.place Grid_planning.Leg.step list
(** The steps of that many presses of the leg from its start, up to one that
    goes nowhere. *)

val piece :
  leg ->
  Connected_maps.place Grid_planning.Leg.step list ->
  count:int ->
  tiles:int ->
  to_wall:bool ->
  leg
(** The first [count] of the leg's [tiles] steps as a leg of its own: the leg's
    end, warp and facing only when they are all of it. *)

val after_trainer :
  log:(string -> unit) ->
  Frlg_steps.world ->
  Connected_maps.place ->
  Trainer_sight.trainer list ->
  outcome
(** {!Stopped_by_trainer} on the place, once the trainers who may see it have
    fought the player: each beaten, standing on a tile beside the player they
    may have walked up to ({!Trainer_sight.walked_up}). *)

val crosses :
  Frlg_steps.world ->
  beaten:Trainer_sight.trainer list ->
  Connected_maps.place Grid_planning.Leg.t ->
  bool
(** Whether a walk leg steps onto a tile a trainer not in [beaten] may see
    (after its start, before a warp). *)

val walk :
  game_steps ->
  Frlg_steps.world ->
  beaten:Trainer_sight.trainer list ->
  Connected_maps.place Grid_planning.Leg.t ->
  (outcome, Pokemon_engine.Failure.cause) result
(** Walks the leg in pieces, watching for the trainers not in [beaten]. Fails as
    [count_piece], [flee] or [answer_text] does. *)

val await_on_screen : watch_ms:int -> sighting
(** [await_trainer] on the screen: the white text box, or a battle's screen with
    no box ({!Frlg_readers.Dialog}, {!Frlg_readers.Battle_screen}). *)

val answer_on_screen :
  message_ms:int ->
  fight_trainer:(unit -> (unit, Pokemon_engine.Failure.cause) result) ->
  unit ->
  (text_end, Pokemon_engine.Failure.cause) result
(** [answer_text] on the screen, as a walk clears a message
    ({!Walk_interrupts.message}, [message_ms] its delay): [fight_trainer] plays
    the battle. Raises as its [clear] does. *)
