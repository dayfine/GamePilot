(** One turn away from the wild Pokémon ahead, held until it is passed or gone
    for a while: few, sizeable turns, as a person makes, not one a picture. The
    side once chosen is kept, unless a battle waits on every way there.
    GamePilot's own. *)

type t = {
  deg : float;  (** the turn held *)
  side : float;  (** the last turn held that was not 0 *)
  clear_since : float option;
      (** since when the walk's own way has been clear *)
}
(** A dodge. *)

val sizes : float list
(** The turns a dodge may take, degrees to either side, smallest first. *)

val widest : float
(** The last of {!sizes}. *)

val on_new_line : turn:float -> t -> t
(** With [turn] degrees added to the turn held, for a changed unturned stick:
    the way run and the side stay the same. *)

val next :
  t option ->
  t_ms:float ->
  own_way:float ->
  room:(float -> float) ->
  in_sight:(float -> float) ->
  in_front:(float -> bool) ->
  through:(held:float -> float list -> float list) option ->
  t option
(** The dodge to hold now, after the one held; none to run the walk's own way.
    [own_way] and [room]: {!Dodge_ways}' room of that way and of one turned so;
    [in_sight]: by the Pokémon read just now. [through]: past several, it alone
    chooses ({!Way_through.best}), maybe 0. *)
