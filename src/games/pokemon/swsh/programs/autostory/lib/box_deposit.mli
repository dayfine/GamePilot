(** Sword and Shield: put party Pokémon into Box 1 from the overworld, through
    the X menu's Pokémon screen and its Box Link (R). The k-th Pokémon goes to
    box column [first_column] + k, so no two land in one slot. Those columns of
    Box 1 must be empty, the X menu's cursor on Pokédex (where every other SwSh
    menu flow leaves it), and someone must stay in the party: nothing here reads
    it. *)

val presses :
  ?first_column:int ->
  party_rows:int list ->
  unit ->
  (Box_screen.move list, string) result
(** The presses inside the box screen, from its top-left slot, that deposit the
    Pokémon at those party rows (0-based, before the first deposit) into Box 1
    from column [first_column] (default 0) rightwards. [Error] unless the rows
    are 0 to 4, ascending, distinct and fit the box's six columns. *)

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

val action :
  Menu_control.game_steps ->
  'context ->
  Json_field.obj ->
  (unit, Engine_run.Failure.cause) result
(** The [deposit_party] game action: {!run} with {!args_of_json}. *)
