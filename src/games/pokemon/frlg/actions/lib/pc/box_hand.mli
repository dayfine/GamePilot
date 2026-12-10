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
(** Where one press takes the hand, as the game's box screen moves it (LEFT and
    RIGHT wrap within a row). [None] for a press that does not move the hand,
    such as LEFT or RIGHT on the title, which change the box. *)

val path :
  ?start:bool ->
  ?avoid:int list ->
  from:spot ->
  to_:spot ->
  unit ->
  (Wire.button list, string) result
(** The fewest presses from [from] to [to_] (START only when [~start] is not
    false and it is strictly shorter), never stopping on a slot of [avoid] on
    the way. Fails for a spot off the screen or a [to_] that [avoid] walls off.
*)
