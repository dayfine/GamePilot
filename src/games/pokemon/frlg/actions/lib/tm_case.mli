(** The TM case, from the bag's Key Items to the party menu and back: opened
    with OPEN on TM CASE, its list read by its rows' text
    ({!Frlg_text.Line_reading} on {!Frlg_text.Text_lines.tm_case_row}, and an
    HM's line 13 pixels right of it, from pokefirered's font widths), a TM or HM
    chosen with USE (pokefirered src/tm_case.c). There is no reader of the
    case's cursor: the list is held UP to its top, the item's row found by
    reading the rows down, and the cursor tapped there; from the list's fourth
    row on, the row under the cursor is read back. The fork's teach step
    (TeachScreenReader on the lab branch frlg/check-levels) reads the case's
    cursor from its arrow instead. Steps fail as {!Menu_input} steps do: run
    them through {!Menu_step.result}. *)

val probes : unit -> (Wire.probe_spec list, Pokemon_engine.Failure.cause) result
(** The list's top row's text, which {!shown} reads; [no_text_data] (repeats)
    when a name cannot be drawn. *)

val shown : Effects.measurements -> bool
(** The TM case's list shows: its top row reads a TM's or an HM's move. Needs
    {!probes}. *)

val taps_to_reveal : int -> int
(** DOWN taps from the list's top before list row [k] (from 0) shows on the
    window's bottom row: 0 for the first five, else [k - 1] (the cursor stops on
    the fourth row, list_menu.c). *)

val open_case : unit -> unit
(** From the overworld: the bag, Key Items, TM CASE, OPEN, until the list
    {!shown}. Fails as {!Bag_items.item_action}, or [no_tm_case]. *)

val select : string -> unit
(** In the open case: UP held to the list's top, then the cursor onto the row
    showing this name (["WATERFALL"]). Fails as [not_in_case], or [not_selected]
    when the row under the cursor reads otherwise. *)

val use_selected : unit -> unit
(** On the selected row: A, then USE, until the party menu shows. Fails as
    [no_party]. *)

val through_scene : unit -> unit
(** After the member was chosen (and a move forgotten): A every second, never B,
    until the list {!shown} again. Fails as [teach_scene]. *)

val close : log:(string -> unit) -> unit -> unit
(** From the case (or a TM's menu over it): B through the case and the bag to
    the overworld. Fails as {!Menu_input.close_through_fades}. *)
