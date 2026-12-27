(** A wide-gap walk's left stick: where it points at a time, its moves turned,
    and what a frame shows as seen along it. GamePilot's own. *)

type turn_cfg = {
  min_turn_ms : float;
      (** a turn is held at least this long before another, but not when fleeing
          a "!" *)
  min_turn_change_deg : float;
      (** a change of turn is at least this much, but a turn may always go back
          to 0 *)
  corridor_turn_change_deg : float;  (** the same while centring *)
  still : float;  (** a stick this small is a pause: nothing is run at *)
  flee_change_deg : float;  (** the least change that turns at once from a "!" *)
}
(** When one turn follows another. *)

val tcfg : turn_cfg
(** The times and angles every dodging walk turns by. *)

val still : float
(** [tcfg.still]. *)

val stick_at : ms:int -> Sv_rules.Walk_args.stick_move list -> float * float
(** The left stick the moves hold this many ms in. *)

val rocks_along :
  float * float ->
  Sv_avoid.Overworld_camera.pokemon list ->
  Sv_avoid.Overworld_camera.pokemon list
(** Ground seen from the player, as from this stick's way; none at a pause. *)

val pokemon_along :
  float * float ->
  Sv_readers.Overworld_pokemon.sighting list ->
  Sv_avoid.Overworld_camera.pokemon list
(** The same for the Pokémon in the picture. *)

val turned_moves :
  float ->
  Sv_rules.Walk_args.stick_move list ->
  Sv_rules.Walk_args.stick_move list
(** The moves turned by this many degrees, each turned stick longer than 1
    shortened to 1. A turn of 0 leaves the moves as they are. *)

val presses :
  float ->
  Sv_rules.Walk_args.stick_move list ->
  (Wire.command list, string) result
(** {!turned_moves} as presses, by {!Sv_actions.Story_input.stick_move_presses}:
    a move of 0 ms is no press; a stick the daemon would refuse is an error. *)
