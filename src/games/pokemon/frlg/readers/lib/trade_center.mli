(** Pure probe-result classifiers for FireRed/LeafGreen's Cable Club Trade
    Center screens.

    Combines Trade Table header/cursor probes with {!Dialog}, {!Screen_facts},
    and {!Evolution_screen} to classify Trade Table grids, [SUMMARY]/[TRADE]
    action menus, trade confirmation dialogs, evolutions, and black fades. *)

(** Choice highlighted in the Trade Table's [SUMMARY]/[TRADE] popup menu. *)
type action_choice =
  | Summary  (** First row: view the selected Pokémon's summary. *)
  | Trade  (** Second row: offer the selected Pokémon for trade. *)

(** Cursor position on the 2-column Trade Table party grid. *)
type cursor =
  | Slot of int  (** 1-based party slot ([1..6]) on the left-hand party grid. *)
  | Cancel  (** The [CANCEL] button at the bottom right of the Trade Table. *)

(** Classified screen inside the Cable Club and Trade Center flow. *)
type screen =
  | Trade_table of cursor option
      (** Trade Table party grid, with the highlighted slot or [CANCEL] if
          readable. *)
  | Action_menu of action_choice option
      (** [SUMMARY]/[TRADE] popup menu over the Trade Table, with the active row
          if readable. *)
  | Confirm_yes_no of bool option
      (** Trade confirmation prompt over the Trade Table ([Some true] on YES,
          [Some false] on NO). *)
  | Evolution
      (** Evolution scene in progress; callers must not press B when evolution
          is allowed. *)
  | Dialog_prompt of {
      advance_arrow : bool;  (** Whether the red advance arrow is showing. *)
      yes_no : bool option;
          (** YES/NO cursor ([Some true] on YES, [Some false] on NO) if a choice
              box is up. *)
    }
      (** White dialog box outside the Trade Table (receptionist, saving, link
          standby, or post-evolution prompts). *)
  | Black_fade  (** Full-frame black fade during room or trade transitions. *)
  | Other
      (** Overworld, animation, or any screen not matching the states above. *)

val header_left_id : string
(** Probe id for the Trade Table's top-left blue header band. *)

val header_right_id : string
(** Probe id for the Trade Table's top-right blue header band. *)

val action_box_id : string
(** Probe id for the [SUMMARY]/[TRADE] popup menu's white right margin. *)

val slot_probe_id : int -> string
(** Probe id for the highlight border of 1-based party slot [1..6]. *)

val cancel_probe_id : string
(** Probe id for the highlight border of the [CANCEL] button. *)

val probes : Wire.probe_spec list
(** Deduplicated probes required by every classifier in this module. *)

val trade_table_shows : Effects.measurements -> bool
(** Whether the blue Trade Table header bands are visible. *)

val highlighted_cursor : Effects.measurements -> cursor option
(** The uniquely highlighted party slot ([1..6]) or [Cancel] on the Trade Table,
    or [None] when no highlight stands out. *)

val action_menu_shows : Effects.measurements -> bool
(** Whether the [SUMMARY]/[TRADE] popup menu is visible over the Trade Table. *)

val action_menu_choice : Effects.measurements -> action_choice option
(** The highlighted row in the [SUMMARY]/[TRADE] popup menu, if readable. *)

val confirm_yes_no : Effects.measurements -> bool option
(** The YES/NO cursor when a trade confirmation prompt is showing over the Trade
    Table or dialog box. *)

val evolution_shows : Effects.measurements -> bool
(** Whether the evolution screen is currently showing. *)

val classify : Effects.measurements -> screen
(** Classifies one frame's measurements into a Trade Center {!screen}. *)
