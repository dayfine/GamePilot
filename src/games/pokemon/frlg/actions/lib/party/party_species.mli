(** Each party member's species read off the summary's POKéMON INFO page, the
    line right of NAME ({!Frlg_text.Text_lines.summary_species}), with every
    species name a candidate ({!Frlg_text.Line_reading}): the species, not the
    nickname the party menu shows (CH'DING is a Spearow). Not in the fork, which
    reads the species only in battle and through its party tracker
    (Programs/MailGlitch/PokemonFRLG_MailGlitchActions.cpp). English species
    names only. *)

val egg : string
(** ["egg"]: what {!read_shown} names an egg, whose info page prints EGG on the
    species line, so a plan's [party_includes] can name one. *)

val read_shown : unit -> string option
(** The species slug on the open info page, {!egg} for an egg; [None] when the
    line shows no species name (another screen). *)

val read_all : log:(string -> unit) -> string option list
(** From the overworld: each member's species in one pass over the summaries
    ({!Summary_paging}), each read until two reads {!Summary_moves.reread_ms}
    apart agree ([None] after {!Summary_moves.max_reads}); then out to the
    overworld. Fails as [no_party], [no_member_menu] or [no_summary]. *)
