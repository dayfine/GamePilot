(** Uses every Exp. Candy in the Bag on one party member (Scarlet and Violet, no
    fork counterpart). From the overworld: X opens the main menu, which keeps
    the row it was left on, so its cursor is read and moved one press at a time
    to the Bag (from the party card, Right, then Up to the top row); A opens the
    Bag, and Left or Right moves one pocket at a time to Other Items (the 5th)
    as read. The pocket sorted by type lists the Exp. Candies first.

    While the top row is an Exp. Candy (read on its icon): the cursor is moved
    up to the top row; A, and the submenu shows on Use; A, and the party column
    asks whom; its cursor is moved to the slot; A, and the quantity box shows at
    1: Down wraps it to the most the member can take; A. Then
    {!Pokemon_battle.Level_up} answers what follows with
    {!Candy_level_up_steps}, its evolutions let run
    ({!Pokemon_battle.Level_up_policy}, [evolve = true]), until the list is
    back. When the top row is not an Exp. Candy the uses stop: no A goes on
    another item (in the user's run, A pressed on past the candies used a PP
    Up). B then leaves the Bag and the menu, one press per screen read.

    Every press waits for the screen it is meant for; a screen none of these
    reads gets no A, and the run fails when it stays. *)

type screen = {
  menu : Sv_readers.Menu_rows.t option;  (** {!Sv_readers.Menu_rows.read} *)
  bag : Sv_readers.Bag_screen.t;  (** {!Sv_readers.Bag_screen.read} *)
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read} *)
  yes_no : Sv_readers.Yes_no.t;  (** {!Sv_readers.Yes_no.read} *)
  overworld : bool;  (** {!Sv_readers.Overworld.shown} *)
}
(** What the uses read. *)

val nothing : screen
(** No screen read: no frame. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Sv_actions.Story_input.submit;
  now : unit -> float;  (** The daemon's clock, ms. *)
  log : string -> unit;
}
(** What the uses read and do in the game. *)

val max_uses : int
(** 10: uses before the run fails with candies still on top (five sizes, and a
    stack the member could not take whole). *)

val run :
  game_steps ->
  slot:int ->
  (Pokemon_battle.Level_up.outcome list, Engine_run.Failure.cause) result
(** Use every Exp. Candy on party slot [slot] (1 to 6) from the overworld and
    come back to it; each use's outcome in order, none when the pocket has no
    candy. [exp_candies_failed] when a screen it waits for does not come, a move
    to learn is asked, or {!max_uses} uses leave a candy on top. *)
