(** Reading the dex box planner's two inputs: the layout
    (docs/roadmap/home-swsh-sv-dex-boxes.json: [sections] with [name], [boxes]
    and [national_dex_numbers], the [sv_only] one with [milestones], and an
    optional [odd_box_sync]), and an inventory: an object keyed by HOME box
    number, each an array of 30 slots row by row, [null] (empty), ["unknown"] or
    a Pokémon [{"national_dex", "form", "games"}] ([games]: those HOME lets it
    enter). A box left out is unread; a source box's slot may hold a source
    audit record. *)

val layout : Yojson.Safe.t -> (Home_dex_plan.Dex_layout.t, string) result
(** The layout; an error unless it has the three sections in order
    ({!Home_dex_plan.Dex_layout.section_names}), no species twice, each
    section's box count fits its species, and each odd box range is a game-only
    section's, with exactly its odd boxes and none of its species. *)

val inventory :
  source_boxes:int list ->
  boxes:int list ->
  Yojson.Safe.t ->
  (Home_dex_plan.Home_box.observed, string) result
(** The readings of [boxes] from an inventory; source audit records are read in
    [source_boxes] only. An error names the slot that could not be read, or a
    review whose species differs from its record's. *)
