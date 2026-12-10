(** Which moves a wild battle's move menu refused this turn. A move with no PP
    left (or disabled) leaves the menu up whatever A does: a cursor slot whose
    menu is still up {!refuse_ms} after its first A is refused, and the cursor
    goes Down to the next slot. Each of the 4 slots is tried once a turn; the
    tries restart once the menu has gone for {!gap_ms} (a move was taken).
    GamePilot's own: the fork's walk battles ([select_top_move] in
    PokemonSV_WorldNavigation.cpp) press Down after a move has been chosen more
    than 3 times in a row, and never give up. *)

type t
(** The cursor's slot and since when A has been pressed on it, the slots refused
    this turn, and when the menu last showed. *)

(** What to press on the move menu. *)
type step =
  | Press_a  (** the cursor's move: A (again, as A can drop on the menu) *)
  | Next_slot  (** the cursor's move was refused: Down to the next slot *)
  | All_refused  (** every move was refused: the fight cannot go on *)

val gap_ms : int
(** A menu gone this long has closed: the tries start again. *)

val refuse_ms : int
(** Longer than a move menu's normal life after A (the turn starts). *)

val empty : t
(** No move menu seen yet: a fight's start and each battle menu. *)

val step : t -> now:float -> move:int option -> step option * t
(** One look at the screen at [now] (ms), [move] the move menu's cursor slot
    when it shows: what to press on the menu, [None] off it. *)

val refused : t -> int list
(** The slots refused this turn, the latest first. *)
