(** Sword and Shield: take Pokémon out of Box 1 into the party, the reverse of
    {!Box_deposit}, through the same X menu, Pokémon screen and Box Link.

    In the box, Right from party row [r] lands on box column 0 at row [r], and a
    Pokémon carried Left from box column 0 lands on the party row level with it;
    dropped on the first empty party row, it joins the party's end. A on a box
    Pokémon opens its menu, whose first item is Move. Learned on console B in
    Motostoke (2026-12-06). *)

val presses :
  box_slots:(int * int) list ->
  party_size:int ->
  (Box_deposit.move list, string) result
(** The presses inside the box screen, from Box 1's top-left slot, that move the
    Pokémon at those box slots ((column, row), 0-based) into the party, in
    order, onto a party of [party_size]. [Error] unless each slot is in Box 1's
    6 columns and 5 rows and the party has room. *)

type args = { box_slots : (int * int) list; party_size : int }
(** What a [withdraw_party] event names: the box slots and the party's size
    before the first. *)

val args_of_json : Json_field.obj -> (args, string) result
(** A [withdraw_party] event's args: [box_slots], a list of [[column, row]]
    pairs, and [party_size], an integer. *)

val run :
  Menu_control.game_steps ->
  box_slots:(int * int) list ->
  party_size:int ->
  (unit, Engine_run.Failure.cause) result
(** {!Box_deposit.in_box} with {!presses}. *)

val action :
  Menu_control.game_steps ->
  'event ->
  Json_field.obj ->
  (unit, Engine_run.Failure.cause) result
(** {!run} as a [withdraw_party] game action. *)
