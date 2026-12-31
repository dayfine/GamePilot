(** From the overworld facing a Pokémon Center's PC to one of its menus, and
    back out: BILL'S PC (or SOMEONE'S PC), MOVE POKéMON, to the box screen; or
    the player's PC, ITEM STORAGE, WITHDRAW ITEM, to the stored items' list.
    Each step decides the next press from what the screen shows ({!open_next},
    {!leave_next}), so a message, a fade or a cursor on another row is handled
    wherever it comes. Menus are read in English. GamePilot's own (the fork has
    no MOVE POKéMON walk and never opens item storage). *)

(** Where {!open_menu} goes. *)
type target =
  | Move_pokemon  (** BILL'S PC, MOVE POKéMON: the box screen. *)
  | Withdraw_item
      (** The player's PC (the PC list's second row, pokefirered pc.inc), ITEM
          STORAGE, WITHDRAW ITEM: the stored items' list
          ({!Frlg_readers.Item_pc_screen.shown}). *)

type look = {
  pc : Pc_deposit_steps.look;  (** The PC screen, the cursor's row and label. *)
  menu_top : string option;
      (** For [Withdraw_item] on a [Text] screen: the top row's label of the
          player's PC's menu or ITEM STORAGE's, when it reads as one; those
          menus have no cursor reader and open on their top row. *)
  item_list : bool;  (** For [Withdraw_item]: WITHDRAW ITEM's list shows. *)
}
(** One look at the PC, as {!open_next} needs it for a target. *)

type game_steps = {
  look : target -> look;
      (** The screen, the cursor's row and its label, and what the target needs
          besides. *)
  press : Pc_deposit_steps.press -> unit;
      (** One press (or a wait) in the game, as {!open_next} or {!leave_next}
          chose it. *)
}
(** What the walk reads and presses in the game. *)

val settled : wait:(unit -> unit) -> (unit -> look) -> look
(** Looks, [wait] before each, until two in a row agree on the screen, the
    cursor and the menu: that look, or the last of ten. A frame shown late still
    has the hand where it was before the last press. *)

val screen_game_steps : game_steps
(** {!Pc_deposit}'s look and press. For [Withdraw_item] the look is {!settled}
    and has the menu's top row and the item list. The caller subscribes
    {!Frlg_readers.Pc_screen}'s probes, and for [Withdraw_item]
    {!Frlg_readers.Item_pc_screen}'s. *)

type opening = {
  booted : bool;
      (** A went in at the PC, so the overworld is a frame between two menus, or
          a PC that was turned off ([overworld_seen]). *)
  chosen : bool;
      (** A went in on the last menu row (MOVE POKéMON, WITHDRAW ITEM). *)
  message_seen : bool;
      (** The last look read a message, and a wait went in: B goes on a message
          only at the second look. *)
  overworld_seen : bool;
      (** The last look read the overworld after A went in at the PC, and a wait
          went in: a second one means the PC was turned off, and A goes in
          again. *)
}
(** Where {!open_menu} is, from what it pressed so far. *)

val opening : opening
(** At the PC, nothing pressed. *)

(** What {!open_next} answers for one look: the walk is done, or the next press
    and where the walk will be once it went in. *)
type next =
  | Opened  (** The target shows: the walk is done. *)
  | Press of Pc_deposit_steps.press * opening
      (** The press, and where the walk is once it went in. *)

val open_next : target -> opening -> look -> next
(** The next press toward the target, or [Opened] once it shows. B goes on a
    message only at its second look: earlier, it could cancel the menu behind. A
    PC that B turned off is turned on again. Out of BILL'S PC's menu, where
    [Withdraw_item] has no business, B and the walk starts over. *)

val leave_next : Pc_deposit_steps.look -> Pc_deposit_steps.press option
(** [None] on the overworld; a wait on a fade; B on any other screen. *)

val max_looks : int
(** The most looks {!open_menu} or {!leave} takes before it fails: 40. *)

val open_menu : log:(string -> unit) -> game_steps -> target -> unit
(** Walks {!open_next} from {!opening}. Fails as [pc_box] when the target did
    not open in {!max_looks} looks. *)

val to_box_screen : log:(string -> unit) -> game_steps -> unit
(** {!open_menu} to [Move_pokemon]. *)

val leave : log:(string -> unit) -> game_steps -> unit
(** From the box screen, B (the box screen can read as the overworld), then
    {!leave_next} until the overworld. Fails as [pc_box] when it did not come
    back in {!max_looks} looks. *)
