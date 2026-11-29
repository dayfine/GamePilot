(** Each party member as the room policy ({!Room_policy}) and the pre-flight's
    field-move check need it: its species and level on the summary's POKéMON
    INFO page and its moves on the KNOWN MOVES page, all members in one pass
    ({!Summary_paging}). The pages are read as {!Party_species}, {!Member_level}
    and {!Summary_moves} read them (the fork's [read_party_summary()] in
    Programs/AutoStory/PokemonFRLG_AutoStorySummary, [frlg/lean], reads species
    and level the same way; its moves reader is PokemonFRLG_SummaryMovesReader).
*)

val unread_species : string
(** ["?"]: the [species] of a member whose info page did not settle. *)

val read :
  log:(string -> unit) ->
  level_of:(string -> bool) ->
  moves_of:(string -> bool) ->
  unit ->
  Room_policy.member list
(** From the overworld: every member, as many as the party menu shows, back to
    the overworld, in the one pass; on each member its species, its level only
    when [level_of] holds for that species and its moves (the moves page, then
    back to the info page) only when [moves_of] does, else that part is [None].
    A page that does not settle leaves its part [None] ([species]
    {!unread_species}). Logs ["Party: slot 2 is eevee Lv 25 (tackle, ...)."] per
    member. Run it inside {!Menu_input.run}, whose probes it reads. Fails as
    [no_party], [no_member_menu] or [no_summary]. *)

val read_all : log:(string -> unit) -> unit -> Room_policy.member list
(** {!read} with every member's level and moves. *)
