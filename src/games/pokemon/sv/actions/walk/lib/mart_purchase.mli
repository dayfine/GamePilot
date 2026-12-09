(** A plan's [mart]: buys {!Sv_rules.Mart_order.t}'s lines at a Pokémon Center
    counter, ported from the fork's Mass Purchase
    (Programs/General/PokemonSV_MassPurchase.cpp): its presses, timings and two
    watches. Starts at the clerk's menu on "I'd like to buy", ends after five B.
    Where it differs: it opens the list itself, checks the clerk's menu and the
    list ({!Sv_readers.Mart_screens}), moves to each line's row, buys each
    line's own quantity with cash, and leaves without the fork's A, B, A. *)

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
  clerk_on_buy : unit -> bool;
      (** {!Sv_readers.Mart_screens.clerk_on_buy} on a fresh frame. *)
  list_row : timeout_ms:int -> int option;
      (** {!Sv_readers.Mart_screens.list_row} on the first frame within
          [timeout_ms] that shows the buying list; [None] when none does. *)
  wait : int -> unit;  (** Nothing pressed for that many ms. *)
  log : string -> unit;
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the checkpoint words it. *)
}
(** What the purchase reads and does in the game. *)

val quantity_presses : int -> (Wire.button * int) list
(** The fork's presses from the quantity box's 1 to [n]: up to 500, RIGHT for
    each 10 then UP for each 1 ([13] -> [[Right, 1; Up, 2]]); above, LEFT once
    (to 999), LEFT for each 10 down and DOWN for each 1. *)

val run :
  game_steps -> Sv_rules.Mart_order.t -> (unit, Engine_run.Failure.cause) result
(** Opens the list, buys each line and leaves. Fails as ["mart_not_at_clerk"],
    ["mart_no_list"], ["mart_in_overworld"] or ["mart_not_bought"]; a line is
    logged bought only when the list comes back after paying, and skipped on the
    fork's full bag (a dialog right after a row's A on the list). *)

val run_in_checkpoint :
  Walk_and_talk.game_steps ->
  picture:Wire.box ->
  name:string ->
  Sv_rules.Mart_order.t ->
  (unit, Engine_run.Failure.cause) result
(** {!run} with the checkpoint's steps, {!Sv_readers.Mart_screens}' probes held
    while it runs: presses over its [submit], reads every
    {!Sv_actions.Story_input.poll_ms}; lines and failures start ["SV <name>: "].
*)
