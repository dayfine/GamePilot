(** How to carry a list of moves through a game's box (the staging box) in
    batches, with the fewest cursor presses: each batch picks every spare up
    into a staging slot, box by box, then drops each into its target, box by
    box, and is saved before the next.

    The cursor walks a grid of HOME's box (columns 0–5) beside the game's box
    (columns 6–11), one press per step, starting and ending each box visit on
    HOME's first slot. The plain route keeps the moves in source order, stages
    each in the game's slot matching its source slot and walks each box in that
    order. The planner also tries the moves ordered by source or by target box,
    in batches of 15, 20, 25 or the limit, staging each where the walk is
    shortest and visiting the nearest slot next, and keeps the quickest of all
    by {!cursor_seconds} per press and 11 s per box visit. *)

type staged = { move : Spare_moves.move; slot : int  (** The staging slot. *) }
(** A move with the game's slot it waits in between pickup and drop. *)

type visit = {
  box : int;
  order : int list;  (** National Dex numbers, in the order handled. *)
  cursor_inputs : int;
}
(** One HOME box's turn in a batch. *)

type batch = {
  staged : staged list;
  pickup : visit list;  (** By box number. *)
  drop : visit list;  (** By box number. *)
}
(** Moves carried together between two saves: every pickup, then every drop. *)

type t = {
  batches : batch list;
  baseline_inputs : int;  (** Cursor presses on the plain route. *)
  baseline_visits : int;  (** Box visits on the plain route. *)
  limit : int;  (** The most moves in one batch. *)
}
(** The chosen route, and the plain route's cost to compare it with. *)

val default_batch_size : int
(** 10 moves per batch. *)

val cursor_seconds : float
(** 0.36 s per cursor press, measured on the console. *)

val route : limit:int -> Spare_moves.move list -> t
(** The quickest route for [moves], at most [limit] in a batch. *)

val batch_cursor_inputs : batch -> int
(** The cursor presses of a batch's visits. *)

type estimate = {
  cursor_inputs : int;
  pickup_and_drop_inputs : int;  (** 4 per move. *)
  box_visits : int;
  handling_seconds : float;
      (** Cursor presses, and pickups and drops at 0.5 s each. *)
  move_seconds : float * float;
      (** Handling plus 8–14 s per box visit (switching boxes). *)
  saved_batch_seconds : float * float;
      (** Moving plus 30–45 s per batch to save and reopen HOME. *)
}
(** How long the route takes on the console. *)

val estimate : t -> estimate
(** The route's presses, box visits and time. *)
