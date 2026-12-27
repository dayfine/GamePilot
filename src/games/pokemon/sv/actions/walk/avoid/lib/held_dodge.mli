(** One turn away from the wild Pokémon ahead, held until it is passed or gone
    for a while: few, sizeable turns, as a person makes, not one a picture. The
    side once chosen is kept, unless a battle, or ground not to run on, waits on
    every way there. Past several at once the caller's {!order} decides instead,
    anew each time. GamePilot's own. *)

type t = {
  deg : float;
      (** the turn held, plus how far the unturned stick had been turned in all
          when it was made *)
  side : float;  (** the last turn held that was not 0; 0 before any *)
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

type room = float -> float
(** How much further than needed the way turned so many degrees stays from every
    wild Pokémon, seconds of running: 0 is just clear, and -1 or less means that
    it runs onto ground not to run on. *)

type order = held:float -> float list -> float list
(** Past several: of these turns, 0 among them, those to take, best first. The
    first is taken, whatever was held; none ends the dodge. *)

val next :
  t option ->
  restarted:float ->
  t_ms:float ->
  own_way:float ->
  room:room ->
  in_sight:room ->
  in_front:(float -> bool) ->
  through:order option ->
  t option
(** The dodge to hold now; none to run the walk's own way, whose room is
    [own_way]. [in_sight]: the room from those read just now alone. [in_front]:
    whether a way turned so passes before a walking one. [through]: while there
    are several to pass. *)
