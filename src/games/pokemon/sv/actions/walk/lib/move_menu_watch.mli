(** Which moves a wild battle's move menu refused this turn, after the cursor
    went to the walk's first move ({!start}). A cursor slot whose menu is still
    up {!refuse_ms} after its first A is refused (no PP, or disabled), and the
    cursor goes Down, at most to slot 3 from the first move. Each slot is tried
    once a turn; the tries restart once the menu has gone for {!gap_ms}.
    GamePilot's own: the fork's walk battles (PokemonSV_WorldNavigation.cpp)
    press A on the cursor's move, Down after 3 tries of a move, and never give
    up. *)

type t
(** The move to start on, the cursor's slot and since when A has been pressed on
    it, the slots refused this turn, and when the menu last showed. *)

(** What to press on the move menu. *)
type step =
  | Press_a  (** the cursor's move: A (again, as A can drop on the menu) *)
  | Next_slot  (** the cursor's move was refused: Down to the next slot *)
  | All_refused  (** every move (from the first) was refused: flee *)
  | Up_to_first  (** the cursor is below the first move: Up *)
  | Down_to_first  (** the cursor is above the first move: Down *)

val gap_ms : int
(** A menu gone this long has closed: the tries start again. *)

val refuse_ms : int
(** Longer than a move menu's normal life after A (the turn starts). *)

val start : first:int option -> t
(** No move menu seen yet at a fight's start: the cursor goes to move slot
    [first] (0..3) before the first A, as long as it is not refused, at most 4
    presses (a lead with fewer moves never reaches it: A then goes on the
    cursor's move). [None]: A on the cursor's move. *)

val restart : t -> t
(** Each battle menu: no move menu seen yet, the same first move. *)

val step : t -> now:float -> move:int option -> step option * t
(** One look at the screen at [now] (ms), [move] the move menu's cursor slot
    when it shows: what to press on the menu, [None] off it. *)

val refused : t -> int list
(** The slots refused this turn, the latest first. *)
