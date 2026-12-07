(** Sword and Shield, Turffield's Gym mission: the count board
    ({!Swsh_readers.Wooloo_board}) and the herd's search for wool out of view.
    While the board says Wooloo are left, a sweep that saw none, or 60 steps
    without the count gaining, sends the herd to the pen's south end, not
    chasing, to sweep again. A board never read changes nothing. New code, no
    fork counterpart. *)

type count = Swsh_readers.Wooloo_board.count
(** The board's numbers. *)

(** What the herd is doing about the wool left. *)
type mode =
  | Herding  (** Chasing wool, or sweeping as usual. *)
  | Searching  (** Gone back south for wool the board says is left. *)

type t = {
  first : count option;  (** The first count read. *)
  last : count option;  (** The last count confirmed. *)
  pending : count option;  (** A count read once, not yet confirmed. *)
  since_read : int;  (** Looks since the board was last read. *)
  since_gain : int;
      (** Looks since the held count last rose (or was first held). *)
  mode : mode;
}
(** The board as the herd knows it. *)

val start : t
(** No count read, herding. *)

val due : t -> mat_in_view:bool -> bool
(** Whether this look reads the board. *)

val read : t -> count option -> t * string option
(** Note a board read (taken when {!due}), and its log line:
    ["SwSh herd: board 17/20, 3 left."] when it holds,
    ["SwSh herd: board 15/20 read once; waiting for a second read."] for a drop
    not yet read twice; none when the board did not read. *)

val board :
  t -> mat_in_view:bool -> read:(unit -> count option) -> t * string option
(** {!read} the board with [read] when it is {!due}; otherwise as it was. *)

val left : t -> int option
(** The Wooloo left by the last count: total less those herded. *)

(** A change of mode, for the herd to act on. *)
type change =
  | Search  (** Start searching: sweep again from the south end. *)
  | Stale  (** As [Search], the count not having gained in a while. *)
  | Found  (** Wool shows again: herd it. *)

val looked : t -> wool_in_view:bool -> to_south_end:bool -> t * change option
(** Count a look: [Stale] when the held count has not gained in 60 looks while
    Wooloo are left; [Found] when a search, no longer walking to the south end
    ([to_south_end]), sees wool to chase. *)

val swept : t -> saw_wool:bool -> t * change option
(** A sweep ended: [Search] when it saw no wool and the board says Wooloo are
    left. *)

val change_line : t -> change -> string
(** The log line of a change, as ["SwSh herd: wool in view, herding (3 left)."].
*)
