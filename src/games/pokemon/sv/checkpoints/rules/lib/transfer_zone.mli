(** The transfer zone: the box slots a team crosses through between an SV game
    and Pokémon HOME, both ways. Box [box], row [row], slots [0] to [count - 1].
    Outbound, the game's deposit needs the zone empty and fills it left to right
    in party order, and HOME takes exactly those slots; inbound, HOME drops into
    exactly those slots, and the game's withdraw takes them and needs the zone
    empty after. Both sides check the zone with {!check_empty} and
    {!check_filled}, each through its own reader of a slot. Not a port: the fork
    has no transfer between a game and HOME. *)

type t = private {
  box : int;  (** 1 to {!boxes}. *)
  row : int;  (** 0 (the top row) to 4. *)
  count : int;  (** Slots [0] to [count - 1], 1 to 6. *)
}
(** A zone: one box row's leading slots. *)

val boxes : int
(** SV's boxes: 32. *)

val make : box:int -> row:int -> count:int -> (t, string) result
(** The zone; [Error] when [box], [row] or [count] lies outside the box. *)

val default : count:int -> (t, string) result
(** Box 31's top row: [make ~box:31 ~row:0 ~count]. Not box 1, which new catches
    fill. *)

val to_string : t -> string
(** ["transfer zone box 31 row 0"]: the start of every error about the zone. *)

val check_empty : t -> slot:(int -> bool option) -> (unit, string) result
(** Every zone slot reads empty; [slot col] is whether column [col] of the
    zone's row holds a Pokémon, [None] when it is not read. [Error] names the
    first slot that is filled or not read, such as
    ["transfer zone box 31 row 0 slot 3 not empty."]. *)

val check_filled : t -> slot:(int -> bool option) -> (unit, string) result
(** Every zone slot reads filled; [Error] as {!check_empty}'s. *)
