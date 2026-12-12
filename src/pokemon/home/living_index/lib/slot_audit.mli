(** What syncs observed of each HOME slot, per game: whether its Pokémon entered
    the game. One sync's observations fold into the record; the latest
    observation of a slot under a game replaces the one before
    (docs/design/HOME-Living-Index-Sync.md, "The audit"). *)

open Home_dex_plan

(** A game a HOME box syncs with; each save registers on its own. *)
type game =
  | Scarlet  (** Pokémon Scarlet. *)
  | Violet  (** Pokémon Violet. *)
  | Sword  (** Pokémon Sword. *)
  | Shield  (** Pokémon Shield. *)

val games : game list
(** Every game, in the record's column order. *)

val game_name : game -> string
(** ["scarlet"], ["violet"], ["sword"] or ["shield"]. *)

val game_of_name : string -> (game, string) result
(** The game of a {!game_name}; an error lists the names. *)

(** What a sync saw of one slot. *)
type outcome =
  | Moved  (** Entered the game's box and came back: registered in that save. *)
  | Marked  (** Shows a no-entry badge: stayed in HOME. *)
  | Refused  (** No badge, but HOME refused it alone: stayed in HOME. *)
  | Empty  (** No Pokémon in the slot. *)

val outcome_name : outcome -> string
(** ["moved"], ["marked"], ["refused"] or ["empty"]. *)

val outcomes : outcome list
(** Every outcome. *)

type observation = { place : Home_box.place; outcome : outcome }
(** One slot as one sync saw it. *)

type t
(** The record: for each slot observed, its outcome under each game that saw it.
*)

val empty : t
(** Nothing observed. *)

val fold : t -> game -> observation list -> t
(** The record with a sync's observations under [game] added, each replacing
    that slot's earlier outcome under the same game. *)

val outcome : t -> game -> Home_box.place -> outcome option
(** The slot's outcome under the game; [None] when no sync read it. *)

val places : t -> Home_box.place list
(** Every slot observed under some game, by box, then slot. *)
