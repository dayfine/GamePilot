(** Reading the dex box planner's two inputs.

    The layout is docs/roadmap/home-swsh-sv-dex-boxes.json: [sections], each
    with its [name], [boxes] and [national_dex_numbers]; the [sv_only] section
    also has [milestones], each with the [end_index] it fills to.

    An inventory is one object keyed by HOME box number, each an array of 30
    slots read row by row: [null] for empty, ["unknown"] for unread, or a
    Pokémon [{"national_dex", "form", "games"}] whose [games] are the ones HOME
    lets it enter (["sv"], ["swsh"]). A box left out is unread. In a source box,
    a slot may instead hold a source audit record: its [national_dex] and
    [violet_blocked] as a scan saw them and, once the copy was checked in HOME,
    a [review] (a Pokémon as above). An unreviewed record is unread; a reviewed
    one is its review, without ["sv"] when [violet_blocked]. *)

val layout : Yojson.Safe.t -> (Home_dex_plan.Dex_layout.t, string) result
(** The layout; an error unless it has the three sections in order
    ({!Home_dex_plan.Dex_layout.section_names}), no species twice, and each
    section's box count fits its species. *)

val inventory :
  source_boxes:int list ->
  boxes:int list ->
  Yojson.Safe.t ->
  (Home_dex_plan.Home_box.observed, string) result
(** The readings of [boxes] from an inventory; source audit records are read in
    [source_boxes] only. An error names the slot that could not be read, or a
    review whose species differs from its record's. *)
