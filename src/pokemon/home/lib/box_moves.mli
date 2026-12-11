(** Moving a Pokémon from the game's box to the first empty slot of a HOME box,
    on the box screen with the cursor on HOME's first slot (the left pane keeps
    the L/R box switch). Each step is checked before the next press (the game's
    slot holds a Pokémon, the cursor reads on it before Y and back home after,
    the HOME slot holds it after the drop); a failed check is an error with
    nothing more pressed. *)

type source = {
  box : int;
      (** 1-based game box (currently box 1 only; multi-box switching is left to
          future game-specific adapters). *)
  row : int;  (** 0-based row in the game's box (0 to 4). *)
  col : int;  (** 0-based column in the game's box (0 to 5). *)
}
(** Where to pick up the Pokémon in the game's boxes. *)

type scan = {
  start_box : int;  (** First HOME box to inspect (1 to 300). *)
  max_box : int;  (** Last HOME box to inspect, inclusive (1 to 300). *)
}
(** Range of HOME boxes scanned when primary and fallback boxes are full. *)

type destination = {
  boxes : int list;  (** Primary HOME boxes to try in order, e.g. [166; 167]. *)
  fallback : int list;
      (** Fallback HOME boxes tried in order when every primary box is full. *)
  scan : scan option;
      (** Optional scan from [start_box] to [max_box] for the first box that has
          room and is empty or holds only Pokémon matching the source icon. *)
  order : Box_view.order;  (** The scan order over each HOME box. *)
}
(** Where to deposit the Pokémon in Pokémon HOME. *)

type t = {
  name : string;  (** For log lines, e.g. "Vivillon". *)
  source : source;  (** The slot in the game's box. *)
  destination : destination;  (** The primary and fallback HOME boxes. *)
}
(** One Pokémon to move: from the game's box into the first empty slot of the
    first HOME box (primary, then fallback) that has one. *)

type move_error = {
  message : string;  (** Human-readable reason the move stopped. *)
  holding : bool;
      (** [true] when the failure happened after picking up the Pokémon and
          before confirming it landed; callers must not save HOME in this state.
      *)
}
(** Why a move failed, with whether the cursor may still hold a Pokémon. *)

val box_matches_source : source_icon:string -> Effects.measurements -> bool
(** [true] when HOME's box is completely empty or every occupied slot's icon
    matches [source_icon] ({!Box_icon} + {!Icon_match}). *)

val cursor_probes : t list -> Wire.probe_spec list
(** The cursor's probes over HOME's first slot and each move's game slot, plus
    icon probes when any move uses {!scan}. *)

val home_first : Box_view.slot
(** HOME's box, row 1, column 1: where every move starts and ends. *)

val read_home_number : unit -> (int, string) result
(** Read HOME's current box number from the counter probes within 1.5 s. *)

val run : log:(string -> unit) -> t -> (unit, move_error) result
(** One move, from the cursor on {!home_first}. *)
