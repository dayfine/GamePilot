(** What the member whose turn it is does against the octopus: everyone helps
    [Collector] ({!Farm_party.role}) take its money, then the thief gets the
    party out. Pure. *)

(** One member's move. *)
type move =
  | Use of Octopath0_actions.Battle_turn.skill  (** A skill. *)
  | Bring_reserve  (** ZR: the back partner takes over this turn. *)
  | Escape  (** 脫逃; a failed one costs the party the rest of the turn. *)
  | Defend  (** 防禦. *)

val move :
  party:Farm_party.t ->
  paid:bool ->
  fallen:Octopath0_readers.Party_place.t list ->
  acting_row:int ->
  Farm_party.role option ->
  move
(** The acting member's move; one not known, or with no part in the plan,
    defends. Once [paid], row 3 escapes with [Thief], brought in by ZR; with the
    thief down [Decoy] tries, and with all of row 3 down whoever acts. *)

val takes_money : move -> bool
(** The move is [Collector]'s 收錢. *)

val text : move -> string
(** For the log. *)
