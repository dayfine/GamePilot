(** How long a box sync takes on the console, from what its ranges move: an
    estimate for plans, built from the phases {!Pokemon_home.Box_sync} runs
    (launch, per range a deposit, a save, a reopen, a return and a save, then
    close). *)

(** How one HOME box moves. *)
type box_move =
  | Whole  (** No Pokémon stays: the box is carried as one. *)
  | Groups of int  (** Around the Pokémon that stay, in this many groups. *)

type model = {
  launch : float;  (** Opening HOME to the game's boxes. *)
  close : float;  (** Closing HOME after the last range. *)
  reopen : float;  (** Reopening the game's boxes from HOME's menu. *)
  first_box : float;  (** Reaching a range's first box. *)
  whole_box : float;  (** A whole box, there and back. *)
  partial_box : float;
      (** A box moved in groups, there and back, less its groups. *)
  per_group : float;  (** Each group, there and back. *)
  first_save : float;  (** The save after a deposit, less its boxes. *)
  first_save_per_box : float;  (** Added to it per box deposited. *)
  second_save : float;  (** The save after a return, less its boxes. *)
  second_save_per_box : float;  (** Added to it per box returned. *)
}
(** Seconds per phase. *)

val measured : model
(** Medians of 22 passed dex-sync runs on the console. *)

val session : model -> box_move list list -> float
(** Seconds for one HOME session syncing these ranges in turn, each a list of
    its boxes' moves. *)
