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
(** Each member's target, in order, on the party as read ([None] when
    {!needs_read} is false): a slot is that member, checked against the species
    when given; a species and moves are the last member of it whose moves read
    all of them. Fails as [no_member] when none is. *)

val present :
  Room_policy.member list -> string list -> Pc_deposit_steps.target list
(** Every member of one of these species, by its slot; [[]] when none is in the
    party. *)

val after_deposit :
  Party_roster.t -> Pc_deposit_steps.target list -> Party_roster.t
(** The party after the deposit: a member named by its slot leaves from that
    slot, one by species as the PC picks it. *)
