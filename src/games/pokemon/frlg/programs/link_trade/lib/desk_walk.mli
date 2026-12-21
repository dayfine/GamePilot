(** One console's walk from outside a Pokemon Center's door to the second
    floor's Direct Corner attendant, where [frlg.link_trade] trades
    ({!Live_link_trade} talks to the attendant). GamePilot's own. In, up the
    stairs, the first visit's tutorial when it shows, east to the wall, back
    west and north into the counter, as proven on consoles A and B. Taps on the
    Switch end a tile off now and then, so the walk ends on a closed loop over
    the column read from the room's edge ({!Frlg_readers.Upstairs_column}). *)

type start = {
  town_map : string;  (** The town's map, ["FourIsland"]. *)
  stand : Grid_geometry.Tile_pos.t;  (** The door's south tile. *)
  facing : Grid_geometry.Direction.t;  (** As the place gives it. *)
}
(** Where the walk starts: a Center's outside place ([<town>_center_outside] in
    the places table), standing on its door's south tile. *)

val start_of_place : Frlg_places.Place_table.place -> start
(** The start at a [<town>_center_outside] place. *)

val place_name : string -> string
(** The outside place of a town option: ["four_island"] gives
    ["four_island_center_outside"]. *)

val desk_x : int
(** 10: the Direct Corner attendant's column on 2F. *)

val max_column_taps : int
(** How many taps the closed loop may spend moving the player to {!desk_x}. *)

val entry_plan : start -> Yojson.Safe.t
(** From the door's south tile to the top of the 2F stairs (1, 6). *)

val tutorial_plan : start -> Yojson.Safe.t
(** The first visit's tutorial, a scene that ends on (1, 4) facing north. *)

val approach_plan : start -> row:int -> Yojson.Safe.t
(** From (1, [row]) to the counter below the Direct Corner attendant (10, 4),
    facing north, as dead reckoning has it. *)

type game_steps = {
  run_plan : Yojson.Safe.t -> (unit, string) result;
      (** Runs a plan through the FireRed checkpoint engine. *)
  dialog_up : unit -> bool;  (** Whether a text box shows. *)
  read_column : unit -> int option;
      (** The player's x on 2F ({!Frlg_readers.Upstairs_column}). *)
  tap : Grid_geometry.Direction.t -> unit;
      (** One short press of that way: a turn, a step, or both. *)
  log : string -> unit;
}
(** What the walk reads and does in the game. *)

val settle : game_steps -> (unit, string) result
(** The closed loop alone, for a console already at the counter. A first tap
    north (blocked by the counter) wakes a screen the Switch dimmed while idle;
    then it reads the column, taps onto {!desk_x} and turns north. *)

val walk : game_steps -> start -> (unit, string) result
(** The whole walk: the entry, the tutorial when its text shows on arrival, the
    approach, then the closed loop onto {!desk_x} and a turn north. [Error] when
    a plan fails, the column does not read, or it is not {!desk_x} after
    {!max_column_taps} taps. *)
