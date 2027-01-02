(** A walk by timed sticks that dodges: the moves are played, turned off their
    line around the wild Pokémon in view, away from one that shows a "!" and
    from a rock, and back onto it, and gone on with after a battle that starts
    anyway. Each batch of sticks runs until it is over or a frame asks for the
    next ({!Dodge_batch}). GamePilot's own. *)

(** Why a race stopped before its batch ran out. *)
type stop =
  | Battle of float
      (** Something other than the overworld is up, for [check_interrupt]: the
          daemon time of the first frame off the overworld before it. *)
  | Turn of float  (** [turn] ended the batch, at this daemon time. *)
  | Fell
      (** A separation dialog appeared on a black screen off the overworld. *)

type game_steps = {
  race :
    Wire.command list ->
    course:(t_ms:float -> float option) ->
    downhill:bool ->
    started:(float -> unit) ->
    turn:(Effects.measurements -> Sv_avoid.Seen_on_run.t -> bool) ->
    keep:(unit -> bool) option ->
    stop option;
      (** Send the batch: [started] gets the time its sticks go out, [turn] each
          overworld frame. [course] and [downhill] are {!Way_source.t}'s, by the
          way taken as it begins. None when it ran out. After a [turn] stop on
          which [keep] holds, the sticks run on to the next race's. *)
  check_interrupt :
    unit -> (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result;
      (** What is on screen, met as the walk says. *)
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of this code, for this reason. *)
  log : string -> unit;
}
(** What the walk reads and does in the game. *)

val play :
  game_steps ->
  room:Sv_avoid.Free_way.measured ->
  estimate:Sv_place.Walk_estimate.t ref ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, Engine_run.Failure.cause) result
(** These moves, with [room] beside them, on after each battle or dialog that
    lets it. [Ok] also at a talk or battle that ends the walk. [estimate] is
    told all that is sent. Fails by [stick_refused], [leg_interrupted], [fell]
    ({!Dodge_failures}) and as [check_interrupt] does. *)

(** Whether a scene is sure to start where a way ends. *)
type scene =
  | Must_come  (** without one the walk fails *)
  | May_come  (** a save past it has none: the walk has arrived *)

val play_asking :
  game_steps ->
  room:Sv_avoid.Free_way.measured ->
  estimate:Sv_place.Walk_estimate.t ref ->
  scene:scene ->
  Way_source.t ->
  Way_source.stretch ->
  (unit, Engine_run.Failure.cause) result
(** The same for a walk that asks its way as it runs: it sets off on this until
    its source's first way. [Ok] only at a talk or battle that ends it, or at
    the way's end if a scene [May_come]. Fails too by [way_lost], [fell], or by
    [unknown_screen] and [no_way] ({!Dodge_failures}). *)
