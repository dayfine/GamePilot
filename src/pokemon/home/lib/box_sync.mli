(** Round-trip syncing contiguous ranges of Pokémon HOME boxes into a game's
    boxes and back, to register them in the game's Pokédex: the HOME boxes go
    into the game's last boxes, backwards, HOME saves, the game is reopened
    ({!Home_launch.open_game_from_menu}), and each box returns to its own HOME
    box. Pokémon HOME marks as unable to enter the game, or refuses, stay in
    HOME ({!Partial_box}, {!Group_move}). A pair a stopped run already deposited
    is skipped, so a rerun resumes. No box is overwritten; a failed check stops
    at once with HOME left open, unsaved. *)

type config = {
  home_start : int;  (** First HOME box (1..300), e.g. 241. *)
  box_count : int;  (** Number of consecutive boxes to sync (1..game_boxes). *)
  game_boxes : int;  (** Total boxes in the connected game (e.g. 32 for SV). *)
}
(** Which HOME boxes to sync and how many boxes the game has. *)

(** What a run does with the boxes it deposited, once HOME saved. *)
type after_deposit =
  | Return_to_home
      (** Reopen the game and return each box to its own HOME box. *)
  | Keep_in_game  (** Close HOME: the Pokémon stay in the game's boxes. *)

(** Direction to page a box pane with L / R. *)
type box_step =
  | Prev_box  (** Press L to move to the previous box. *)
  | Next_box  (** Press R to move to the next box. *)

(** What a box reads as. *)
type fill = Box_pane.fill =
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
  await_drop : Box_view.pane -> Home_message.drop;
      (** After a drop from [pane], wait for either that pane empty and the
          other holding Pokémon, or HOME's message box ({!Home_message}). *)
  dismiss_message : unit -> bool;
      (** Press A on the message box; whether it is gone after it. *)
  save : unit -> (unit, string) result;
      (** Save and exit HOME's boxes to the main menu. *)
  reopen_game : unit -> (unit, string) result;
      (** From HOME's main menu, reopen the same game's boxes. *)
  close : unit -> (unit, string) result;
      (** Close Pokémon HOME back to the Switch HOME menu. *)
  partial : Partial_box.game_steps;
      (** The reads and presses of a box moved in part, around its Pokémon
          marked as unable to enter the game. *)
  log : string -> unit;  (** Log a status line. *)
}
(** The game-facing steps {!run_sync} drives. *)

val validate_config : config -> (unit, string) result
(** Validate that [home_start], [box_count], and [game_boxes] are in range. *)

val shortest_delta : current:int -> target:int -> int
(** Shortest signed step count from [current] to [target] on HOME's 300-box ring
    (in [-149 .. 150]). *)

val validate_ranges : config list -> (unit, string) result
(** Validate every range of a run; an empty list is an error. *)

val validate_run : after_deposit -> config list -> (unit, string) result
(** {!validate_ranges}, and with {!Keep_in_game} one range only: a second would
    map onto the game boxes the first one filled. *)

val run_ranges :
  ?after_deposit:after_deposit ->
  game_steps ->
  config list ->
  (Box_observation.t list, string) result
(** Sync each range in turn in one Pokémon HOME session, closed once after the
    last; with {!Keep_in_game} each ends at its deposit's save. What the run saw
    of each box it deposited, in order: none for a pair a run before deposited,
    or a whole box whose slots did not read. *)

val run_sync : game_steps -> config -> (Box_observation.t list, string) result
(** {!run_ranges} with the one range: deposit -> save -> reopen -> return ->
    save -> close. *)
