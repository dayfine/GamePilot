(** What a box census presses on each screen it reads, from the overworld facing
    a Pokémon Center's PC to the overworld again, having read every slot of all
    14 boxes, withdrawing nothing. Pure, so it runs in tests against looks made
    up by hand. New: the fork has no census.

    It opens the PC and walks each box's 30 slots with {!Pc_box_walk}, as the
    withdraw does, reading PKMN DATA's species. From the box the PC opens on it
    goes RIGHT through the box title to the next box, 13 times, so all 14 are
    walked once (pokefirered [TOTAL_BOXES_COUNT]; the title wraps from the last
    box to the first). A slot whose species [check] holds, or whose panel shows
    a Pokémon but no species on a box screen that reads (an egg), gets its
    summary; one whose panel leaves no box screen read at all (a glitch
    Pokémon's "?" and garbled name, console B 2026-11-30) is kept unread and not
    opened. The summary: A, DOWN to SUMMARY (a box Pokémon's menu in WITHDRAW:
    WITHDRAW, SUMMARY, MARK, RELEASE, CANCEL; pokefirered
    pokemon_storage_system_data.c, [SetMenuTextsForMon]), A, the info page read
    until two looks agree on the species, then B. The summary opens on the
    hand's slot and B puts the hand back on the slot last viewed
    ([InitSummaryScreenData], [SetSelectionAfterSummaryScreen]); the census
    never pages the summary, so that is the same slot and the walk goes on from
    it. Paging with DOWN would reach the box's next Pokémon directly
    (pokemon_summary_screen.c, [PokeSum_SeekToNextMon], through
    pokemon_storage_system.c [SeekToNextMonInBox], which skips empty slots), but
    the walk visits every slot anyway, to read the others by PKMN DATA, so the
    census does not use it. Last, B through "Continue BOX operations?" (NO), the
    storage menu and the PC list to the overworld, seen twice. Fails as
    {!Pc_deposit_steps} on a screen that does not settle, or when a Pokémon's
    menu does not show in 20 looks, does not read or is not on SUMMARY. *)

type summary = {
  species : string option;  (** The info page's species, when read. *)
  shiny : bool;  (** {!Frlg_readers.Shiny_star.shiny}. *)
}
(** A summary page on screen. *)

type look = {
  box : Pc_box_walk.look;  (** The PC's screens, as the withdraw reads. *)
  summary : summary option;  (** [Some] while a summary page shows. *)
}
(** One frame: the PC's screens, or a summary page over them. *)

type entry = {
  box : int;
      (** Absolute box (1..14) once resolved by {!Box_numbering}, or relative
          walked box (0..13) while walking; [-1] the party ({!Box_census}). *)
  walked : int;
      (** Relative to the walk: 0 the box the PC opened on, 1 the one after it,
          ...; [-1] the party. *)
  slot : int;  (** The slot in the walk's order (0..29; party 0..5). *)
  position : int;
      (** Row-major position in the box (0..29, {!Pc_box_walk.slot_position};
          party 0..5). *)
  species : string option;
      (** The summary's species where one was opened, else PKMN DATA's; [None]
          when neither read. *)
  shiny : bool option;  (** [None] where no summary was opened. *)
}
(** One occupied slot. *)

type t
(** Where the census is, and the slots read so far. *)

val total_boxes : int
(** 14. *)

val max_looks : t -> int
(** The looks {!next} may take so far: the opening's 240, every slot twice, 60
    for each box change, and 57 for each summary opened and one more, so a
    census that opens every slot's summary has its budget. *)

val box : t -> int option
(** The box being walked (as an {!entry}'s [box]), when on one. *)

val start : check:(string -> bool) -> t
(** At the PC, nothing pressed; a slot whose species [check] holds gets its
    summary read. *)

val next : t -> look -> t * Pc_deposit_steps.press
(** The press for this look, and where the census is once it went in. *)

val entries : t -> entry list
(** The occupied slots read so far, in the walk's order. *)
