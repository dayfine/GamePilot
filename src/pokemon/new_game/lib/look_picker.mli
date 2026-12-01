(** A Pokémon new game's look picker: a grid of portraits moved by the left
    stick, opening with no highlight; the first tilt highlights a look that
    varies from launch to launch. Moved out of PLZA's new game
    (PokemonLZA_AutoStoryNewGame.cpp's pick_look) for the second game's new
    game, its steps, order, presses and waits:

    + the picker must show within 20 s;
    + at most 24 settled reads (two reads 150 ms apart agreeing, 14 reads at
      most), tilting the stick left on a read with no highlight (at most 6
      times), A (80 ms, 500 after) on the look, else one tilt toward it, column
      first (a full tilt 150 ms, 500 after: the D-pad does not move it). *)

type 'screen picker = {
  shown : 'screen -> bool;  (** The picker is on screen. *)
  highlighted : 'screen -> int option;
      (** The highlighted look, from 1, when one reads. *)
  columns : int;
      (** Looks per row: 1 to [columns] along the top row, left to right. *)
}
(** How a game's picker reads and is laid out. *)

(** Why the pick stopped. *)
type error =
  | Not_shown  (** The picker did not show within 20 s. *)
  | Not_reached of int
      (** The highlight did not read on that look within the tries. *)

val cell : columns:int -> int -> int * int
(** A look's (column, row), from (0, 0). *)

val read_settled :
  'screen Switch.Menu_input.game_steps -> 'screen picker -> int option
(** The highlighted look once two reads in a row agree, 150 ms apart, within 14
    reads. *)

val pick :
  'screen Switch.Menu_input.game_steps ->
  log:(string -> unit) ->
  'screen picker ->
  int ->
  (unit, error) result
(** Picks the look; logs ["look <n>: A."] before its A. *)

val message : error -> string
(** The error as a failure's text:
    ["the look picker did not show within 20 s of the language's A."] or
    ["the look picker's highlight was not read on look <n>."]. *)
