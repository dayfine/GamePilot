(** One turn away from the wild Pokémon ahead, held until it is passed or gone
    for a while: few, sizeable turns, as a person makes, not one a picture. The
    side once chosen is kept, unless a battle waits on every way there.
    GamePilot's own. *)

type t = {
  deg : float;
      (** the turn held, plus how far the unturned stick had been turned in all
          when it was made *)
  side : float;  (** the last turn held that was not 0 *)
  clear_since : float option;
      (** since when the walk's own way has been clear *)
}
(** A dodge. *)

val sizes : float list
(** The turns a dodge may take, degrees to either side, smallest first. *)

val widest : float
(** The last of {!sizes}. *)

val turn : t -> restarted:float -> float
(** The turn held, from where the unturned stick points now: [restarted] is how
    far it has been turned in all since the walk began, degrees right. *)

val next :
  t option ->
  restarted:float ->
  t_ms:float ->
  own_way:float ->
  room:(float -> float) ->
  in_sight:(float -> float) ->
  in_front:(float -> bool) ->
  through:(held:float -> float list -> float list) option ->
  t option
(** The dodge to hold now; none to run the walk's own way. [own_way] and [room]:
    how much further than needed that way, and one turned so, stay from every
    wild Pokémon; [in_sight]: from those read just now. [in_front]: whether it
    passes before a walking one. [through]: orders the turns past several. *)
