(** A walk's ["timed_sticks"] with ["dodge_pokemon": true]: the recorded sticks
    played back, turned off their line around the wild Pokémon in view and back
    onto it ({!Sv_avoid.Pokemon_dodge}), turned away from one that shows a "!"
    ({!Alert_escape}), and gone on with at once after a battle that starts
    anyway. GamePilot's own: the fork walks Area Zero's overworld by a trained
    object detector's landmarks. *)

(** Why a race stopped before its batch ran out. *)
type stop =
  | Battle of Timed_sticks.cut  (** The battle's action menu showed. *)
  | Turn of float  (** [turn] asked for another turn, at this daemon time. *)

type seen = Dodge_frame.seen = {
  pokemon : Sv_readers.Overworld_pokemon.sighting list;
      (** The wild Pokémon in the walking camera's view. *)
  marks : Sv_readers.Alert_mark.mark list;
      (** The "!" of the Pokémon that have noticed the player. *)
  curious : Sv_readers.Curious_mark.mark list;
      (** The "?" of the Pokémon about to come at the player. *)
  rocks : Sv_avoid.Overworld_camera.pokemon list;
      (** Ground not to run on in the walking view, placed from the player. *)
  walkable_ground : Sv_readers.Walkable_ground.reading option;
      (** Symmetric walkable-ground shares and wall/cliff flags for live
          centring ({!Sv_avoid.Ground_centering}). *)
}
(** What a frame of the race shows. *)

type game_steps = {
  race :
    Wire.command list ->
    started:(float -> unit) ->
    turn:(t_ms:float -> seen -> bool) ->
    stop option;
      (** Send the batch: [started] gets the daemon time the sticks go out,
          [turn] the sightings of each overworld frame the dodge's readers ran
          on. [Some] when the battle menu showed or [turn] said to stop, [None]
          when the batch ran out. *)
  check_interrupt :
    unit -> (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result;
      (** The battle on screen met as the walk's [wild] says. *)
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What a wide-gap piece reads and does in the game. *)

val play :
  game_steps ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, Engine_run.Failure.cause) result
(** The moves turned by the gap's turn; after a battle the time left. [Ok] also
    at a talk or the walk's own battle; [leg_interrupted] after 3 battles,
    [stick_refused] for a refused stick. *)
