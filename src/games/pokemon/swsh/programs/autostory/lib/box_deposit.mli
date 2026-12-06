(** Sword and Shield: put party Pokémon into Box 1 from the overworld, through
    the X menu's Pokémon screen and its Box Link (R).

    The box opens with the red cursor on Box 1's top-left slot. Left from box
    column 0 lands on the party row level with the cursor; A on a party Pokémon
    opens its menu, whose first item is Move; A picks it up, Right carries it to
    the box row level with it, and A drops it there. The party then closes the
    gap. The k-th Pokémon goes to box column k, so no two land in one slot.
    Learned on console B (2026-12-05). Box 1's first columns must be empty and
    the X menu's cursor on Pokédex, where every other SwSh menu flow leaves it.
*)

type move = { button : Wire.button; release_ms : int }
(** One press: the button, then how long to wait after its release. *)

val presses : party_rows:int list -> (move list, string) result
(** The presses inside the box screen that deposit the Pokémon at those party
    rows (0-based, as the party reads before the first deposit), from the box's
    top-left slot. [Error] unless the rows are 0 to 4, ascending and distinct.
    Nothing here reads the party, so the plan must leave someone in it: rows 0
    to 4 of a five-Pokémon party would box them all. *)

val party_rows_of_args : Json_field.obj -> (int list, string) result
(** A [deposit_party] event's args: [party_rows], a list of integers. *)

val run :
  Menu_control.game_steps ->
  party_rows:int list ->
  (unit, Engine_run.Failure.cause) result
(** Opens the X menu, the Pokémon screen and the box, deposits, then backs out
    to the overworld with the X menu's cursor on Pokédex again. *)

val action :
  Menu_control.game_steps ->
  'context ->
  Json_field.obj ->
  (unit, Engine_run.Failure.cause) result
(** The [deposit_party] game action: {!run} with {!party_rows_of_args}. *)
