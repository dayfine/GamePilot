(** Sword and Shield: put party Pokémon into Box 1 from the overworld, through
    the X menu's Pokémon screen and its Box Link (R).

    The box opens with the red cursor on Box 1's top-left slot. Left from box
    column 0 lands on the party row level with the cursor; A on a party Pokémon
    opens its menu, whose first item is Move; A picks it up, Right carries it to
    the box row level with it, and A drops it there. The party then closes the
    gap. The k-th Pokémon goes to box column [first_column] + k, so no two land
    in one slot. Learned on console B (2026-12-05). Those columns of Box 1 must
    be empty and the X menu's cursor on Pokédex, where every other SwSh menu
    flow leaves it. *)

type move = { button : Wire.button; release_ms : int }
(** One press: the button, then how long to wait after its release. *)

val presses :
  ?first_column:int -> party_rows:int list -> unit -> (move list, string) result
(** The presses inside the box screen that deposit the Pokémon at those party
    rows (0-based, as the party reads before the first deposit) into Box 1 from
    column [first_column] (default 0) rightwards, starting from the box's
    top-left slot. [Error] unless the rows are 0 to 4, ascending and distinct,
    and the columns fit in the box's six. Nothing here reads the party, so the
    plan must leave someone in it: rows 0 to 4 of a five-Pokémon party would box
    them all. *)

type args = { party_rows : int list; first_column : int }
(** What a [deposit_party] event names: the party rows, and Box 1's column the
    first of them goes to. *)

val args_of_json : Json_field.obj -> (args, string) result
(** A [deposit_party] event's args: [party_rows], a list of integers, and
    [first_column], an integer that defaults to 0. *)

val run :
  Menu_control.game_steps ->
  ?first_column:int ->
  party_rows:int list ->
  unit ->
  (unit, Engine_run.Failure.cause) result
(** Opens the X menu, the Pokémon screen and the box, deposits, then backs out
    to the overworld with the X menu's cursor on Pokédex again. *)

val in_box :
  Menu_control.game_steps ->
  move list ->
  done_line:string ->
  (unit, Engine_run.Failure.cause) result
(** Opens the X menu, the Pokémon screen and the box (its cursor on Box 1's
    top-left slot), presses the moves, logs [done_line], then backs out to the
    overworld with the X menu's cursor on Pokédex again. {!run} and
    {!Box_withdraw.run} share it. *)

val action :
  Menu_control.game_steps ->
  'context ->
  Json_field.obj ->
  (unit, Engine_run.Failure.cause) result
(** The [deposit_party] game action: {!run} with {!args_of_json}. *)
