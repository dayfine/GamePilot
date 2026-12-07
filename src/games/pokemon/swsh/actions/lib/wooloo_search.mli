(** Sword and Shield, Turffield's Gym mission: the count board
    ({!Swsh_readers.Wooloo_board}) and the herd's search for wool out of view.
    New code, no fork counterpart.

    The herd reads the board every 4 looks, on every look with the mat in view,
    and on the look after a count it has read only once. A count at or above the
    one held holds at once (counts only go up in normal play, and the total must
    read 20); one below it holds only once two reads in a row agree (a Yamper
    drove Wooloo off the mat). The herd keeps the last such count (the first is
    the count the pen started at, 00/20 when the pen is new). A sweep that ends
    having seen no wool, with the board saying Wooloo are left, does not end the
    pen as empty: the herd searches, sweeping again from the pen's south end. A
    look without wool in the middle of a sweep changes nothing (the flock is
    often out of view while it is chased). The herd also searches when the held
    count has not gained in 60 steps while Wooloo are left: chasing a lone
    Wooloo in view while the rest sit out of view. A search walks to the south
    end without chasing, and ends when wool shows after that. A board never read
    leaves the herd as it was; the pen's end stays its bales' fall. *)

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
(** The log line of a change:
    ["SwSh herd: search, 3 left and the sweep saw no wool: sweeping again from
     the south end."],
    ["SwSh herd: search, 3 left and the board has not gained in 60 steps:
     sweeping again from the south end."] or
    ["SwSh herd: wool in view, herding (3 left)."]. *)
