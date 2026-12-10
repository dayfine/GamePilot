(** A status move the catch just used, and what the next action menu shows it
    did: a status on the foe, a miss, or HP the foe lost. A status move never
    hurts the foe, so a healthy foe that lost HP was hit by another move: the
    member on the field is not the status user, or the move slot is not its
    status move (as when a fainted status user's slot is taken for the lead's).
    GamePilot's own (not in the fork). *)

type t = {
  fallback : bool;  (** [fallback_status_setter]'s move, not the main one. *)
  slot : int;  (** The party slot taken to be on the field. *)
  move_slot : int;  (** The move slot used. *)
  foe_hp : float option;  (** The foe's HP ratio read before the move. *)
}
(** A status move just used, as the next action menu scores it. *)

(** What the next action menu shows the move did. *)
type verdict =
  | Landed  (** The foe shows a status: the miss count starts over. *)
  | Missed  (** No status, and the foe lost no HP. *)
  | Hurt_foe  (** No status, and the foe lost more than {!hurt_drop}. *)
  | Unread  (** The foe's status did not read: nothing is scored. *)

val hurt_drop : float
(** The least drop in the foe's HP ratio (0.04, above the HP bar's read noise)
    taken as a hit. *)

val verdict : t -> Catch_state.t -> verdict
(** The move's verdict from the state at the next action menu. *)

val of_move : fallback:bool -> Catch_state.t -> int -> t option
(** The status move [move_slot] used from the state's active slot. *)

type misses = {
  main : int;  (** [status_setter]'s misses in a row. *)
  fallback : int;  (** [fallback_status_setter]'s misses in a row. *)
}
(** Each status move's consecutive misses, as {!Catch_runner} keeps them. *)

val no_misses : misses
(** No miss yet. *)

type scored = {
  misses : misses;  (** The counts after the turn. *)
  move_out : (int * int) option;
      (** [(slot, move slot)] to keep out for the battle: the move hurt the foe
          ({!Hurt_foe}), which gives its status user up. *)
}
(** A status turn scored. *)

val score :
  log:(string -> unit) -> t option -> Catch_state.t -> misses -> scored
(** The last status move's {!verdict} applied to the counts, each miss and a
    move that hurt the foe logged; [None] (no status move): unchanged. *)
