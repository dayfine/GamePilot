(** Reader: which item sits on each row of SV's Bag (the battle's, or the
    overworld's: the list is drawn in the same place), by its icon's colours, in
    any language; read it only while the Bag shows ({!Battle_bag}). GamePilot's
    own: the fork's SV battles never open the Bag. Items with no recorded icon
    ({!asset}) read as none; Antidote has none yet, as no frame of one was
    captured (neither save holds one). *)

(** An item with a recorded icon. *)
type item =
  | Potion  (** restores 20 HP *)
  | Super_potion  (** restores 60 HP *)
  | Revive  (** revives a fainted Pokemon *)
  | Full_heal  (** cures any status condition *)
  | Ether  (** restores a move's PP *)

val item_name : item -> string
(** ["potion"], ["super_potion"], ["revive"], ["full_heal"], ["ether"], as the
    asset names it. *)

type t
(** The recorded icons. *)

val asset : string
(** From the repo root:
    ["src/games/pokemon/sv/assets/battle-bag/item-icons.json"], written by
    [dev/reader_fixtures/sv_bag_icon_cells.py]. *)

val of_json : Yojson.Safe.t -> (t, string) result
(** The recorded icons:
    [{"items": [{"item", "cells": [{"row", "col", "rgb"}]}]}]; an unknown item,
    a cell off the grid or an item with no cell is an error. *)

val items : t -> item list
(** The items recorded, in file order. *)

val cell_id : row:int -> int -> int -> string
(** [cell_id ~row i j]: the probe id of row [row]'s cell [i] down, [j] across.
*)

val recorded : t -> item -> ((int * int) * Wire.rgb) list
(** The item's recorded cells ([(i, j)], colour); [[]] for an item not recorded.
*)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Every row's cells ([sv.battle_bag.icon<row>.<i>.<j>]): subscribe them only
    while the Bag is read. *)

val distances : t -> Effects.measurements -> int -> (item * float) list
(** Row [r]'s distance to each recorded item, nearest first; [[]] when its cells
    did not read. *)

val max_distance : float
(** The farthest a row reads as an item: 36 (the right item read 31 at most on
    the test frames, colours shifted too; a PP Up 40.6 as a Potion). *)

val min_margin : float
(** How much nearer than the runner-up the item must be: 10. *)

val read_row : t -> Effects.measurements -> int -> item option
(** Row [r]'s item: the nearest, within {!max_distance} and {!min_margin} nearer
    than the next; [None] otherwise (no item, an item with no record, or a lit
    icon caught mid-sway). *)
