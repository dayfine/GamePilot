(** The sandwich minigame's plates, ported from the fork's
    [make_sandwich_preset] and [run_sandwich_maker]
    (Programs/Sandwiches/PokemonSV_SandwichRoutines.cpp): the order the fillings
    come on plates, how many plates and pieces there are, and which plate on
    screen holds a filling. The plate labels are read on the console; this is
    the arithmetic around them. *)

val game_order : string list
(** The fork's [fillings_game_order]: the order the game lays the fillings'
    plates out. *)

val sorted_fillings : Recipe.t -> string list
(** The recipe's fillings in {!game_order}; a slug not in it sorts first, as the
    fork's comparator ranks it 0. *)

val plate_amounts : Recipe.t -> (int list, string) result
(** Pieces on each plate, plate by plate in {!sorted_fillings}' order: a filling
    fills [servings / servings_per_plate] full plates, then one plate with the
    rest. Its length is the plate count. An [Error] for a slug that is no
    filling, or one with no servings a plate (baguette). *)

val pieces_to_place : string -> servings:int -> (int, string) result
(** The pieces the hand places for that many servings of the filling. *)

(** Where a plate is on screen. *)
type side =
  | Centre  (** The middle plate, read first. *)
  | Left  (** The left plate, and the plates paged to its spot. *)
  | Right  (** The right plate. *)

type plate_target = {
  side : side;
  r_presses : int;
      (** R presses to bring the plate to the left spot first (L as many after),
          for plates 3 to 6. *)
  box : Wire.box;  (** Where the free hand goes to grab. *)
}
(** How the hand reaches plate [i]. *)

val first_plate : Wire.box
(** The centre plate's box: the fork's [target_plate] before the first plate. *)

val plate_target : previous:Wire.box -> int -> plate_target
(** Plate [i] as the fork's [switch] counts: 0 centre, 1 left, 2 right, 3 to 6
    the left spot after [i - 2] R presses. Otherwise, as its [default]: the
    [previous] box ({!first_plate} at first), no R, the centre label. *)

val plate_indices :
  plate_order:string list -> string -> (int list, string) result
(** The plates whose label names the filling. With none: plate 0 when there is
    only one plate (the fork assumes it is the filling), else an [Error]. *)
