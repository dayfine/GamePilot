(** One console's walk from outside a Pokemon Center's door to the second
    floor's Direct Corner attendant, where [frlg.link_trade] trades
    ({!Live_link_trade} talks to the attendant). GamePilot's own. In, up the
    stairs, the first visit's tutorial when it shows, east to the wall, back
    west and north into the counter. Taps on the Switch end a tile off now and
    then, so the walk ends on a closed loop over the column read from the room's
    edge ({!Frlg_readers.Upstairs_column}). *)

val desk_x : int
(** 10: the Direct Corner attendant's column on 2F. *)

val max_column_taps : int
(** How many taps the closed loop may spend moving the player to {!desk_x}. *)

val entry_legs : Frlg_actions.Room_legs.leg list
(** From outside the Center's door through 1F and up the stairs to 2F (1, 6),
    facing west. *)

val approach_legs : Frlg_actions.Room_legs.leg list
(** From the 2F stairs' column to the counter below the Direct Corner attendant
    (10, 4), facing north. *)

type game_steps = {
  walk_legs :
    facing:Grid_geometry.Direction.t ->
    Frlg_actions.Room_legs.leg list ->
    (unit, string) result;
      (** Walks straight room legs from [facing], waiting out any warp fade. *)
  dialog_up : unit -> bool;  (** Whether a text box shows. *)
  clear_scene : unit -> (unit, string) result;
      (** Clears a cut-scene's text back to the overworld. *)
  read_column : unit -> int option;
      (** The player's x on 2F ({!Frlg_readers.Upstairs_column}). *)
  tap : Grid_geometry.Direction.t -> unit;
      (** One short press of that way: a turn, a step, or both. *)
  log : string -> unit;  (** Records progress lines during the walk. *)
}
(** What the walk reads and does in the game. *)

val settle : game_steps -> (unit, string) result
(** The closed loop alone, for a console already at the counter. A first tap
    north (blocked by the counter) wakes a screen the Switch dimmed while idle;
    then it reads the column, taps onto {!desk_x} and turns north. *)

val walk :
  game_steps -> facing:Grid_geometry.Direction.t -> (unit, string) result
(** The whole walk from outside the Center's door facing [facing]: the entry,
    the tutorial when its text shows on arrival, the approach, then the closed
    loop onto {!desk_x} and a turn north. [Error] when a leg or scene fails, the
    column does not read, or it is not {!desk_x} after {!max_column_taps} taps.
*)
