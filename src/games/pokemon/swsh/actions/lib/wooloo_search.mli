(** Sword and Shield, Turffield's Gym mission: the count board
    ({!Swsh_readers.Wooloo_board}) and the herd's search for wool out of view.
    New code, no fork counterpart.

    The herd reads the board every 4 looks, on every look with the mat in view,
    and on the look after a count it has read only once. A count holds once two
    reads in a row agree (or a read agrees with the count held); the herd keeps
    the last such count (the first is the count the pen started at, 00/20 when
    the pen is new). When the board says Wooloo are left and 3 looks in a row
    show no wool to chase, the herd searches: it starts a new sweep, which walks
    back to the pen's south end and up its lanes from there, rather than walking
    on toward the mat. The search ends when wool shows again. A board never read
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
  empty_looks : int;  (** Looks in a row with no wool to chase. *)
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
    ["SwSh herd: board 17/20 read once; waiting for a second read."] when it
    does not yet; none when the board did not read. *)

val board :
  t -> mat_in_view:bool -> read:(unit -> count option) -> t * string option
(** {!read} the board with [read] when it is {!due}; otherwise as it was. *)

val left : t -> int option
(** The Wooloo left by the last count: total less those herded. *)

(** A change of mode, for the herd to act on. *)
type change =
  | Search  (** Start searching: a new sweep from the south end. *)
  | Found  (** Wool shows again: herd it. *)

val looked : t -> wool_in_view:bool -> t * change option
(** Count a look by whether it shows wool to chase, and the mode it changes to,
    if it does. *)

val change_line : t -> change -> string
(** The log line of a change:
    ["SwSh herd: search, 3 left and no wool in view: back to the south end."] or
    ["SwSh herd: wool in view, herding (3 left)."]. *)
