(** A plan's [mart]: buys {!Sv_rules.Mart_order.t}'s lines at a Pokémon Center's
    shop counter, ported from the fork's Mass Purchase
    (Programs/General/PokemonSV_MassPurchase.cpp): its presses, their order and
    their timings, and its two watches (the overworld, a dialog with its advance
    arrow) for 2 s after the row's A and after the purchase.

    Starts at the clerk's choice prompt with the cursor on "I'd like to buy" (a
    plan's walk into the counter and [mash_until_prompt] put it there) and ends
    at the clerk's "Is there anything else I can do for you?" or after, with a
    plan's [mash_until_overworld] B to follow.

    Where it differs: the fork starts on the shop's list with the cursor on its
    first item and buys a count of rows down from there, each the same quantity;
    this opens the list itself (A on "I'd like to buy", then 1.5 s for the
    list), moves the cursor to each line's row (UP or DOWN, the fork's 160 ms
    and 840 ms) and buys each line's own quantity, always with cash. The fork
    leaves with B five times, then A, B, A; this presses only the five B: an A
    back in the overworld talks to the clerk again. *)

(** What the fork's two watchers saw within their time. *)
type screen =
  | Overworld  (** {!Sv_readers.Overworld.shown}: the fork's error. *)
  | Dialog
      (** A dialog box with its advance arrow: after a row's A, the bag is full
          for that item; after a purchase, a bonus item (a Premier Ball). *)

type game_steps = {
  press : Wire.button -> hold_ms:int -> release_ms:int -> unit;
      (** One press, held then released for those times. *)
  watch : timeout_ms:int -> screen option;
      (** The first frame within [timeout_ms] that shows the overworld, else a
          finished dialog box ({!Sv_readers.Dialog_box.Finished}); [None] when
          neither shows. *)
  wait : int -> unit;  (** Nothing pressed for that many ms. *)
  log : string -> unit;
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the checkpoint words it. *)
}
(** What the purchase reads and does in the game. *)

val walk_and_talk_game_steps :
  Walk_and_talk.game_steps -> name:string -> game_steps
(** The checkpoint's: presses over its [submit]; the watch reads its screen
    every {!Sv_actions.Story_input.poll_ms}, the overworld first, as the fork
    lists its watchers; lines and failures start ["SV <name>: "]. *)

val quantity_presses : int -> (Wire.button * int) list
(** The fork's presses from the quantity box's 1 to [n]: up to 500, RIGHT for
    each 10 then UP for each 1 ([13] -> [[Right, 1; Up, 2]]); above, LEFT once
    (to 999), LEFT for each 10 down and DOWN for each 1. *)

val run :
  game_steps -> Sv_rules.Mart_order.t -> (unit, Engine_run.Failure.cause) result
(** Opens the list, buys each line and leaves; fails with ["mart_in_overworld"]
    when the overworld shows after a row's A, as the fork throws "Stuck in
    Overworld". A line whose item the bag has no room for is skipped, as the
    fork skips it. *)
