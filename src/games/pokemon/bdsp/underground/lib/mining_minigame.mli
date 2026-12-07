(** The BDSP 13x10 Grand Underground mining wall as a {!Minigame_loop.MINIGAME}:
    what one look of the wall gives, the move {!Mining_solver.decide} picks, and
    the presses and waits that make it. The console's eyes and presses are
    {!Bdsp_actions.Mining_play}'s; the offline ones are {!Mining_simulator}'s.
    Moved unchanged from [Mining_play]'s dig loop, with the cursor, tool,
    integrity, hit counts and bail kept in {!memory} instead of refs. *)

(** A cursor direction on the wall. *)
type direction =
  | Left  (** one column left *)
  | Right  (** one column right *)
  | Up  (** one row up *)
  | Down  (** one row down *)

(** One press of the mining controls. *)
type press =
  | Toggle_tool  (** R: switch between Pickaxe and Hammer *)
  | Move_cursor of direction  (** one tile *)
  | Strike  (** A: strike the tile under the cursor *)

type look = {
  dialog_shown : bool;  (** a dialog box: the wall finished or collapsed *)
  on_mining_screen : bool;  (** the tool panel is in view *)
  gauge_integrity : int option;
      (** integrity read from the crack gauge, if it could be read *)
  selected_tool : Mining_wall.tool option;
      (** the tool the panel shows selected, if it could be read *)
  read_wall :
    cursor:int * int ->
    prev:Mining_wall.visible_cell array array option ->
    announced_items:int ->
    integrity:int ->
    Mining_wall.observation;
      (** reads the wall's cells; [cursor] and [prev] fill the cells the cursor
          sprite hides *)
}
(** What one frame of the mining screen gives. *)

type observation = {
  wall : Mining_wall.observation;
      (** the wall's cells, with cells struck [max_hits_per_cell] times taken as
          clear *)
  selected_tool : Mining_wall.tool option;  (** as in {!look} *)
  integrity : int;  (** integrity counted locally, fused with the gauge *)
  gauge_collapsed : bool;
      (** the gauge read 0 while the local count was above it *)
}
(** One look at the wall. *)

type memory
(** The cursor, the tool, the local integrity count, the last grid, the hits per
    cell, whether the wall is being collapsed, and the slate goal. *)

type action = Mining_solver.action
(** A strike, or a hammer blow of the bail. *)

val start :
  goal:Mining_goal.goal ->
  tally:Mining_goal.tally ->
  announced_items:int ->
  memory
(** A fresh wall: cursor at the centre (6, 4), Pickaxe, full integrity. *)

val start_cursor : int * int
(** Where the cursor is when a wall opens. *)

val bailed : memory -> bool
(** [true] once the solver chose to collapse the wall. *)

val max_moves : int
(** The most strikes one wall is played for (65). *)

val observe : memory -> step:int -> look -> observation Minigame_loop.sighting
(** Ends on a dialog, or once the tool panel is gone after 3 moves; otherwise
    syncs integrity to 0 when the gauge reads 0, and reads the wall. *)

val progress : memory -> observation -> Minigame_loop.progress
(** Items fully uncovered of those announced; integrity left. *)

val decide :
  memory -> stalled:bool -> observation -> action Minigame_loop.decision
(** {!Mining_solver.decide}, or the bail again once bailing. Never [Done]: the
    game ends the wall. *)

val notes : memory -> step:int -> observation -> action -> string list
(** The gauge sync, the grid every 8 moves, and the move or the first bail. *)

val inputs : memory -> observation -> action -> press Minigame_loop.input list
(** The tool toggle if needed, the cursor moves (columns, then rows), the strike
    and its settle wait (420 ms Pickaxe, 800 ms Hammer). A bail strikes the
    Hammer where the cursor is. *)

val remember : memory -> observation -> action -> memory
(** The cursor, tool, integrity and hits after the move, and the grid with the
    strike's expected damage, for the next look's hidden cells. *)
