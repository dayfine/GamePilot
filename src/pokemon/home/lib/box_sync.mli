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
  move_cursor_right_pane : unit -> unit;
      (** Move the cursor (or held 6x5 block) from left (0, 0) to right (0, 0).
      *)
  move_cursor_left_pane : unit -> unit;
      (** Move the cursor (or held 6x5 block) from right (0, 0) to left (0, 0).
      *)
  shift_box : box_step -> int -> unit;
      (** Press L ([Prev_box]) or R ([Next_box]) [n] times on the active pane.
      *)
  pickup_full_box : unit -> unit;
      (** From (0, 0) in Green Multi-Select mode, pick up the full 6x5 box. *)
  drop_box : unit -> unit;  (** Press A to drop the held 6x5 box at (0, 0). *)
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
