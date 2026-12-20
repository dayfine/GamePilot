(** Each party member's species, level and moves off the summary's pages, all
    members in one pass ({!Summary_paging}), as the room policy ({!Room_policy})
    and the pre-flight's field-move check need them. The pages are read as
    {!Party_species}, {!Member_level} and {!Summary_moves} read them (the fork's
    [read_party_summary()] in Programs/AutoStory/PokemonFRLG_AutoStorySummary,
    [frlg/lean], and its PokemonFRLG_SummaryMovesReader). GamePilot's own:
    {!read} turns to the moves page only where the caller asks. *)

val unread_species : string
(** ["?"]: the [species] of a member whose info page did not settle. *)

val reads_more_pages : (string -> bool) -> string -> bool
(** Whether a page past the info page (level, moves) is read for a member of
    this species: as the caller asks, but never for an egg
    ({!Party_species.egg}), whose summary has no other page. *)

val read :
  log:(string -> unit) ->
  read_level:(string -> bool) ->
  read_moves:(string -> bool) ->
  unit ->
  Room_policy.member list
(** From the overworld and back, in one pass: every member, its level only when
    [read_level] holds for its species, its moves only when [read_moves] does
    (else [None]); an egg's only its species ({!Party_species.egg}), no level or
    moves. Run it inside {!Menu_input.run}. Fails as [no_party],
    [no_member_menu] or [no_summary]. *)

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

val read_after :
  log:(string -> unit) -> known:int -> unit -> int * Room_policy.member list
(** From the overworld and back: the member count the party menu shows, and
    every member after the first [known], as {!read_all} reads them (none when
    the party shows no more). Run it inside {!Menu_input.run}. *)

(** What {!read_unless_unchanged} found. *)
type menu_read =
  | Unchanged of Frlg_readers.Party_menu_text.t
      (** The party menu looked as the kept look: no summary opened. *)
  | Read of {
      look : Frlg_readers.Party_menu_text.t option;
          (** The menu's look; [None] when it did not settle. *)
      members : Room_policy.member list;  (** As {!read_all} reads them. *)
    }  (** It looked otherwise, or no look was kept: every member read. *)

val read_unless_unchanged :
  log:(string -> unit) ->
  kept:Frlg_readers.Party_menu_text.t option ->
  unit ->
  menu_read
(** From the overworld and back: the party menu's settled look
    ({!Frlg_readers.Party_menu_text}); when it is [kept], no summary opened,
    else every member read in the same pass. Run it inside {!Menu_input.run};
    fails as {!read}. *)
