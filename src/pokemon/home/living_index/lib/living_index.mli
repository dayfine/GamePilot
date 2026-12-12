(** The living dex in Pokémon HOME's odd boxes
    (docs/design/HOME-Living-Index-Sync.md): box [2k - 1] holds National Dex
    [30(k - 1) + 1] to [30k], one species per slot, so a slot of an odd box is
    its species. *)

open Home_dex_plan

val last_national : int
(** The last National Dex number the living dex holds: 1025. *)

val place : int -> Home_box.place
(** The slot that holds a National Dex number's copy. *)

val national : Home_box.place -> int option
(** The National Dex number a slot holds; [None] for an even box, a box past the
    living dex, or a slot past {!last_national}. *)

val slots : int -> int list
(** The slots of an odd box that hold a species, from 1: all 30 but in the last
    box. *)
