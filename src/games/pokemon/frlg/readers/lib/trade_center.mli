(** Reader: FireRed/LeafGreen's Trade Center screens, from the trade screen's
    party grids to the trade and evolution scenes, as two consoles in a wireless
    link through the Switch's GBA app show them. GamePilot's own. The trade
    screen shows two orange name tags at the top, an orange name bar under the
    chosen Pokémon and an orange CANCEL button, lighter when chosen; its
    SUMMARY/TRADE menu and YES/NO boxes are white windows at the bottom right.
*)

(** Where the trade screen's cursor is. *)
type cursor =
  | Slot of int  (** 1-based party slot ([1..6]) of the player's own grid. *)
  | Cancel  (** The CANCEL button at the bottom right. *)

(** One frame of the Trade Center flow. *)
type screen =
  | Trade_table of cursor option
      (** The trade screen, with its cursor when it is on the player's own grid
          or CANCEL ([None] on the partner's grid or under a message). *)
  | Action_menu  (** The SUMMARY/TRADE menu over the trade screen. *)
  | Confirm
      (** A YES/NO box over the trade screen ("Is this trade okay?", "Cancel
          trade?"); both open on YES. *)
  | Scene_text
      (** The trade or evolution scene's dark blue text box ("sent over",
          "Congratulations!"). *)
  | Evolution
      (** The evolution scene ({!Evolution_screen}), its text box or not. *)
  | Dialog_prompt of {
      advance_arrow : bool;  (** Whether the red advance arrow shows. *)
      yes_no : bool option;
          (** The YES/NO cursor when a choice box is up ([Some true] on YES). *)
    }  (** A white text box outside the trade screen. *)
  | Black_fade  (** A black fade (room changes, link standby). *)
  | Other  (** Anything else: the Trade Center room, the link animation. *)

val tag_left_id : string
(** The left name tag's probe id. *)

val tag_right_id : string
(** The right name tag's probe id. *)

val action_box_id : string
(** The SUMMARY/TRADE menu's probe id, at the window's right edge. *)

val yes_no_box_id : string
(** The YES/NO box's probe id, at its right edge. *)

val cancel_probe_id : string
(** The CANCEL button's probe id, in its middle. *)

val scene_box_id : string
(** The scene text box's probe id (where the grid's slot 5 bar is). *)

val slot_probe_id : int -> string
(** Slot [1..6]'s name bar probe id, at the bar's left end. *)

val probes : Wire.probe_spec list
(** Every probe {!classify} reads. *)

val trade_table_shows : Effects.measurements -> bool
(** Whether both orange name tags show: the trade screen, with or without a
    window over it. *)

val highlighted_cursor : Effects.measurements -> cursor option
(** The one chosen slot, or [Cancel] when no slot is and CANCEL is lit. *)

val action_menu_shows : Effects.measurements -> bool
(** Whether the SUMMARY/TRADE menu is up. *)

val confirm_shows : Effects.measurements -> bool
(** Whether a YES/NO box is up over the trade screen. *)

val scene_text_shows : Effects.measurements -> bool
(** Whether the trade or evolution scene's text box shows. *)

val evolution_shows : Effects.measurements -> bool
(** {!Evolution_screen.evolution_shows}. *)

val classify : Effects.measurements -> screen
(** The frame's {!screen}: a black fade first, then the trade screen and its
    windows, the evolution scene, the scene text box, a white text box. *)
