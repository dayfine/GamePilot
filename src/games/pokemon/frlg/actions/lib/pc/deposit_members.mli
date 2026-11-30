(** Which party members a deposit that names them by who they are
    ({!Action_requests.Identified}) stores: each resolved to its slot on the
    party as read just before, so the PC stores that member and not the last of
    its species ({!Pc_deposit_steps.in_slot}). Pure. GamePilot's own: the fork
    deposits by slot from its program's settings. *)

val needs_read : Action_requests.identity list -> bool
(** Some member is named by a move, or by a slot with no species: the party's
    summaries must be read first. *)

val read_moves : Action_requests.identity list -> string -> bool
(** Whether the read needs this species' moves: some member of it is named by a
    move. *)

val resolve :
  Room_policy.member list option ->
  Action_requests.identity list ->
  (Pc_deposit_steps.target list, Pokemon_engine.Failure.cause) result
(** Each member's target, in order, on the party as read ([None]: not read, when
    {!needs_read} is false). A slot is that member, checked against the species
    when given; a species and moves are the last member of that species whose
    moves read all of them. Fails as [no_member] naming the member when none is,
    or when a slot is not in the party as read. *)

val stored_slots : Pc_deposit_steps.target list -> int list
(** The slots the targets name, as read before the deposit. *)

val emptied_slots :
  Party_roster.t -> Pc_deposit_steps.target list -> int list option
(** The slots (from 1) a deposit empties, on the party as reckoned before it: a
    member named by its slot, else the last of its species not stored already,
    as the PC picks it ({!Party_roster.remove}). [None] when a species is not in
    the party as reckoned (not read, or reckoned wrong). *)
