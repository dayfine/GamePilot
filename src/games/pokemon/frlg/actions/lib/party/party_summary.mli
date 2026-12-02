(** Each party member as the room policy ({!Room_policy}) and the pre-flight's
    field-move check need it: its species and level on the summary's POKéMON
    INFO page and its moves on the KNOWN MOVES page, all members in one pass
    ({!Summary_paging}). The pages are read as {!Party_species}, {!Member_level}
    and {!Summary_moves} read them (the fork's [read_party_summary()] in
    Programs/AutoStory/PokemonFRLG_AutoStorySummary, [frlg/lean], reads species
    and level the same way; its moves reader is PokemonFRLG_SummaryMovesReader).
    GamePilot's own: {!read}'s choice of the species whose level and moves are
    read, so the end checks' pass turns to the moves page only where a promise
    needs it. *)

val unread_species : string
(** ["?"]: the [species] of a member whose info page did not settle. *)

val read :
  log:(string -> unit) ->
  read_level:(string -> bool) ->
  read_moves:(string -> bool) ->
  unit ->
  Room_policy.member list
(** From the overworld: every member, as many as the party menu shows, back to
    the overworld, in the one pass; on each member its species, its level only
    when [read_level] holds for that species and its moves (the moves page, then
    back to the info page) only when [read_moves] does, else that part is
    [None]. A page that does not settle leaves its part [None] ([species]
    {!unread_species}). Logs ["Party: slot 2 is eevee Lv 25 (tackle, ...)."] per
    member. Run it inside {!Menu_input.run}, whose probes it reads. Fails as
    [no_party], [no_member_menu] or [no_summary]. *)

val read_all : log:(string -> unit) -> unit -> Room_policy.member list
(** {!read} with every member's level and moves. *)

val read_slot :
  log:(string -> unit) ->
  read_level:(string -> bool) ->
  read_moves:(string -> bool) ->
  slot:int ->
  unit ->
  Room_policy.member
(** From the overworld: opens only [slot]'s summary (from 1), reads its species
    and optionally its level and moves, then returns to the overworld. *)
