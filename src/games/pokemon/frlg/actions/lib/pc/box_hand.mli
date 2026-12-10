(** Where the PC box screen's hand (cursor) goes on each press, and the shortest
    presses between two of its spots. Pure. The moves are pret pokefirered's
    [src/pokemon_storage_system_data.c]: [HandleInput_InBox_Normal] (a slot),
    [HandleInput_BoxTitle] (the title) and [HandleInput_OnButtons] (PARTY
    POKéMON and CLOSE BOX). The multiple-move modes (SELECT's quick hand held
    over a group) move otherwise and are not modelled. New: the fork moves the
    hand along fixed rows and columns. *)

(** Where the hand can be on the box screen. *)
type spot =
  | Title  (** the box title, over the grid *)
  | Slot of int  (** a box slot, row-major 0..29, six a row *)
  | Button of int  (** under the grid: 0 PARTY POKéMON, 1 CLOSE BOX *)

val columns : int
(** Slots a row: 6. *)

val slots : int
(** Slots a box: 30. *)

val spot_to_string : spot -> string
(** ["title"], ["slot 7"] (row-major, from 0), ["button 1"]. *)

val step : spot -> Wire.button -> spot option
(** Where one press takes the hand. UP from the top row goes to the title and
    DOWN from the bottom row to the button below (columns 0-2 PARTY POKéMON, 3-5
    CLOSE BOX); LEFT and RIGHT wrap within the row; START goes to the title from
    a slot or a button. [None] for a press that does not move the hand: LEFT and
    RIGHT on the title (they change the box), START on the title, any other
    button, or a spot off the screen. *)

val path :
  ?start:bool ->
  ?avoid:int list ->
  from:spot ->
  to_:spot ->
  unit ->
  (Wire.button list, string) result
(** The fewest presses of UP, DOWN, LEFT, RIGHT and (unless [~start:false])
    START from [from] to [to_], by breadth-first search; among equally short
    paths the one whose presses come first in that order, so START only when it
    is strictly shorter. The hand never stops on a slot of [avoid] on the way;
    [from] and [to_] themselves may be avoided slots (the hand must start or end
    there). Never LEFT or RIGHT on the title. Fails for a spot off the screen or
    a [to_] that [avoid] walls off. *)
