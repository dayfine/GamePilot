(** Where a wild Pokémon is after a catch that did not get it, which decides
    whether a reset would lose a shiny. GamePilot's own (not in the fork). *)

(** Where the uncaught foe is. *)
type t =
  | On_screen of string  (** Still in its battle, for this reason. *)
  | Gone of string  (** Its battle is over, for this reason. *)

val of_outcome : Pokemon_catch.Catch_runner.outcome -> t option
(** [None] when it was caught. A catch that paused or failed partway counts as
    [On_screen]: nothing showed the battle's end. *)
