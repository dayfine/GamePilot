(** What the member whose turn it is does against the octopus: everyone helps
    [Collector] take its money, then the thief gets the party out. Pure. *)

(** One member's move. *)
type move =
  | Use of Octopath0_actions.Battle_turn.skill  (** A skill. *)
  | Bring_reserve  (** ZR: the back partner takes over this turn. *)
  | Escape  (** 脫逃; a failed one costs the party the rest of the turn. *)
  | Defend  (** 防禦. *)

val move :
  paid:bool ->
  fallen:Octopath0_readers.Party_member.place list ->
  acting_row:int ->
  Octopath0_readers.Party_member.t option ->
  move
(** The move of the member read as acting; one who is not known, or has no part
    in the plan (a partner who stepped in for a fallen member), defends. Once
    [paid], row 3 escapes with [Thief], who comes in by ZR unless already in
    front; with the thief down [Decoy] tries, and with all of row 3 down whoever
    acts. *)

val takes_money : move -> bool
(** The move is [Collector]'s 收錢. *)

val text : move -> string
(** For the log. *)
