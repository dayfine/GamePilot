(** Round-trip syncing a contiguous range of Pokémon HOME boxes into a game's
    boxes and back to register them in the game's Pokédex.

    From the Switch's HOME menu: opens Pokémon HOME on the game
    ({!Home_launch}), switches to Green Multi-Select mode
    ({!Box_view.multi_select}), moves [box_count] consecutive HOME boxes
    starting at [home_start] into the game's boxes backwards from [game_boxes]
    down to [game_boxes - box_count + 1], saves ({!Home_bank.save}), reopens the
    same game from HOME's main menu ({!Home_launch.open_game_from_menu}), moves
    those game boxes back into their exact original HOME boxes, saves again, and
    closes Pokémon HOME.

    Each box pair is read before its deposit: HOME's box holding Pokémon and the
    game's empty is deposited; HOME's empty and the game's holding Pokémon was
    deposited by an earlier run (saved, then stopped) and is skipped; both empty
    or both holding Pokémon (a box half returned among them) is an error. When
    every pair was skipped, the first save and the reopen are skipped too and
    the return starts at once: a stopped sync resumes by running it again.

    After a drop HOME leaves the cursor on the dropped group's first Pokémon,
    and a selection started there misses the columns (and rows) before it. So
    the cursor is read there, the box it is on is paged to the next pair, and
    the cursor walks the fewest presses to the nearer top corner of the box to
    select next ({!Cursor_route}: one press from row 0 column 0, round the ring
    of columns), where that box is paged and selected whole. The held box is
    carried with Right 6 times on deposit and Left 6 times on return.

    After each drop the sync waits for the drop's end state or HOME's message
    box (the warning that Pokémon marked "?" reach fewer games once saved),
    which it accepts with A ({!Home_message.accept}) and carries on; a box that
    stays is an error.

    Refuses to overwrite a non-empty game box on deposit or a non-empty HOME box
    on return; any failed check stops immediately with HOME left open, unsaved.
*)

type config = {
  home_start : int;  (** First HOME box (1..300), e.g. 241. *)
  box_count : int;  (** Number of consecutive boxes to sync (1..game_boxes). *)
  game_boxes : int;  (** Total boxes in the connected game (e.g. 32 for SV). *)
}
(** Which HOME boxes to sync and how many boxes the game has. *)

(** Direction to page a box pane with L / R. *)
type box_step =
  | Prev_box  (** Press L to move to the previous box. *)
  | Next_box  (** Press R to move to the next box. *)

(** What a box reads as. *)
type fill =
  | Empty  (** every slot reads empty *)
  | Holds_pokemon  (** at least one slot holds a Pokémon *)

type game_steps = {
  ensure_multi_select : unit -> (unit, string) result;
      (** Switch to Green Multi-Select mode if not already active. *)
  goto_home_box : int -> (unit, string) result;
      (** Page HOME's left pane to the target box (1..300). *)
  expect_home_box : int -> (unit, string) result;
      (** Confirm HOME's box counter reads the given box number. *)
  expect_pane_empty : Box_view.pane -> string -> (unit, string) result;
      (** Confirm every slot of [pane] reads empty. *)
  expect_pane_occupied : Box_view.pane -> string -> (unit, string) result;
      (** Confirm at least one slot of [pane] reads occupied. *)
  read_pane : Box_view.pane -> (fill, string) result;
      (** Read whether [pane]'s box is empty, once its page turn settled. *)
  find_cursor : Box_view.pane -> (Box_view.slot, string) result;
      (** Read the cursor's slot on [pane]. *)
  walk : Wire.button list -> unit;
      (** Press a route's D-pad presses ({!Cursor_route.plan}). *)
  expect_cursor : Box_view.slot -> (unit, string) result;
      (** Confirm the cursor reads on the slot. *)
  move_cursor_right_pane : unit -> unit;
      (** Move the cursor (or held 6x5 block) from left (0, 0) to right (0, 0).
      *)
  move_cursor_left_pane : unit -> unit;
      (** Move the cursor (or held 6x5 block) from right (0, 0) to left (0, 0).
      *)
  shift_box : box_step -> int -> unit;
      (** Press L ([Prev_box]) or R ([Next_box]) [n] times on the active pane.
      *)
  select_full_box : Cursor_route.corner -> unit;
      (** From the corner in Green Multi-Select mode, select the whole 6x5 box;
          the held group sits at the box's row 0 column 0. *)
  drop_box : unit -> unit;  (** Press A to drop the held 6x5 box at (0, 0). *)
  await_drop : Box_view.pane -> bool;
      (** After a drop from [pane], wait for either that pane empty and the
          other holding Pokémon, or HOME's message box ({!Home_message});
          whether the message box showed. *)
  dismiss_message : unit -> bool;
      (** Press A on the message box; whether it is gone after it. *)
  save : unit -> (unit, string) result;
      (** Save and exit HOME's boxes to the main menu. *)
  reopen_game : unit -> (unit, string) result;
      (** From HOME's main menu, reopen the same game's boxes. *)
  close : unit -> (unit, string) result;
      (** Close Pokémon HOME back to the Switch HOME menu. *)
  log : string -> unit;  (** Log a status line. *)
}
(** The game-facing steps {!run_sync} drives. *)

val validate_config : config -> (unit, string) result
(** Validate that [home_start], [box_count], and [game_boxes] are in range. *)

val shortest_delta : current:int -> target:int -> int
(** Shortest signed step count from [current] to [target] on HOME's 300-box ring
    (in [-149 .. 150]). *)

val run_sync : game_steps -> config -> (unit, string) result
(** Run the full deposit -> save -> reopen -> return -> save -> close routine
    through [game_steps]. *)

val run :
  log:(string -> unit) ->
  picture:Wire.box ->
  Home_bank.templates ->
  config ->
  (unit, string) result
(** From the Switch's HOME menu: open Pokémon HOME on the game, sync [config],
    and close Pokémon HOME. *)
