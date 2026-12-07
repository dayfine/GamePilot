(** A party member's level read on its summary ({!Frlg_text.Summary_level}), as
    the fork's story reads it:
    Programs/AutoStory/PokemonFRLG_AutoStoryMember.cpp ([frlg/lean]) opens the
    member's summary and takes the level from page 1
    (PokemonFRLG_AutoStorySummary.cpp, Inference/PokemonFRLG_StatsReader.cpp).
    Opened the way {!Summary_moves} opens it; only the level is read. *)

val read_shown : unit -> int option
(** The level on the open summary page; [None] when it does not read. *)

val read : log:(string -> unit) -> slot:int -> int option
(** From the overworld: the level on [slot]'s (from 1) summary, once two reads
    {!Summary_moves.reread_ms} apart agree ([None] after
    {!Summary_moves.max_reads} that don't), then back to the overworld. Fails as
    [no_party], [no_member_menu] or [no_summary]. *)
