(** One frame of a wide-gap walk ({!Dodge_sticks}): what it shows, and the turn
    it asks for from the wild Pokémon in view, a "!" and the walkable ground.
    GamePilot's own. *)

type seen = {
  pokemon : Sv_readers.Overworld_pokemon.sighting list;
      (** The wild Pokémon in the walking camera's view. *)
  marks : Sv_readers.Alert_mark.mark list;
      (** The "!" of the Pokémon that have noticed the player. *)
  curious : Sv_readers.Curious_mark.mark list;
      (** The "?" of the Pokémon about to come at the player. *)
  rocks : Sv_avoid.Overworld_camera.pokemon list;
      (** Ground not to run on (rock, wall, a drop's edge) in the walking view,
          placed from the player like a Pokémon's feet; none until a reader
          gives them. *)
  walkable_ground : Sv_readers.Walkable_ground.reading option;
      (** Symmetric walkable-ground shares and wall/cliff flags for live
          centring ({!Sv_avoid.Ground_centering}). *)
}
(** What a frame of the race shows. *)

type state = {
  gap : Sv_avoid.Pokemon_dodge.t;
  alert : Alert_escape.t;
  deg : float;  (** the turn the batch is sent with *)
  battles : int;
  tail_left : int;  (** ms the walk may still run past its recording *)
  tail : bool;  (** whether this batch is that run *)
  blind_until : float;  (** no sighting placed before: the camera swings *)
  fled_at : float option;  (** when the last battle was fled *)
  ground_center : Sv_avoid.Ground_centering.state;
      (** smoothed walkable-ground centring state ({!Sv_avoid.Ground_centering})
      *)
}
(** A wide-gap walk between batches. *)

val motion : Sv_motion.Motion.t
(** How the walk's recorded sticks are counted. *)

type watch = {
  mutable gap : Sv_avoid.Pokemon_dodge.t;
  mutable alert : Alert_escape.t;
  mutable seen_at : float;
  mutable want : float;
  mutable ground_center : Sv_avoid.Ground_centering.state;
      (** updated walkable-ground centring state across the batch's frames *)
}
(** What a batch's frames add up to: the walk's place off its line and the turn
    the last frame asked for. *)

val on_frame :
  watch ->
  start:float ->
  state:state ->
  Sv_rules.Walk_args.stick_move list ->
  t_ms:float ->
  seen ->
  bool
(** A frame of a batch of these moves sent at [start]: [watch] updated, and
    whether to stop the batch for another turn. *)

val turn_text : watch -> left:int -> at_ms:float -> string
(** The turn the watch asks for, for the log. *)
