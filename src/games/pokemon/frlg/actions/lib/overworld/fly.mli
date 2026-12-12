(** Fly to a town from the overworld: START, POKéMON, the Fly user's slot, its
    menu read for FLY's row ({!Member_menu_moves}), FLY, the town on the fly
    map, then the warp settle until the player stands in the town. Ported from
    the fork's AutoStory fly step
    (Programs/AutoStory/PokemonFRLG_AutoStoryFieldMoves.cpp) and its landing
    judge (PokemonFRLG_AutoStoryFlyLanding.cpp), without its facing read. The
    fly map has no reader here: it is waited out ({!fly_map_wait_ms}) and its
    cursor moved by counted presses. Sevii towns are ours ({!Fly_towns}). *)

type plan = {
  town : Fly_towns.town;
  slot : int;  (** The Fly user's party slot, from 1 ({!Fly_args.slot}). *)
  from_cell : Grid_geometry.Tile_pos.t option;
      (** The fly map's cell the cursor starts on, when the caller knows where
          the player stands: then the cursor taps from it
          ({!Fly_towns.cursor_presses}) instead of homing to the corner. *)
}

val menu_drawn_ms : int
(** 500: after the member's menu shows, the wait for it to finish drawing before
    its rows are read, as the fork waits for a drawn screen. *)

val fly_row :
  slot:int ->
  Member_menu_moves.t option ->
  (int, Pokemon_engine.Failure.cause) result
(** FLY's row (SUMMARY's is 0) on the menu read of the member in [slot]. Fails
    fast as [fly_slot_no_fly] (it repeats) when every row was read and none is
    FLY, naming the slot and the field moves it lists; as [fly_menu_unread] when
    no menu was read or a row's name was not. *)

val fly_map_wait_ms : int

val fly :
  log:(string -> unit) ->
  ?read_menu:(unit -> Member_menu_moves.t option) ->
  plan ->
  (unit, Pokemon_engine.Failure.cause) result
(** [read_menu] (default {!Member_menu_moves.read}) reads the member's menu.
    Fails as [fly_no_takeoff] (no fade after the town's A), [fly_no_landing]
    ({!landing_verdict}), [fly_unavailable] (repeats; indoors), {!fly_row}'s
    causes, or a menu or settle failure. *)

(** How a landing look came out. *)
type landing =
  | Landed  (** The Fly has landed. *)
  | Look_again  (** Not yet: settle and look again. *)
  | No_landing  (** The landing's time is up: [fly_no_landing]. *)

val landing_verdict :
  warp_faded:bool -> left:bool -> past_deadline:bool -> landing
(** Once the overworld is quiet after the take-off: landed when the screen has
    left the departure town ([left], the fork's judge) or the warp's fade was
    seen ([warp_faded], ours: a Fly to the town the player stands in lands on a
    screen much like the one it left); else looked at again until time is up. *)

val warp_window_ms : int
(** 10000: how long after the take-off's fade the warp's fade is looked for,
    past the departure town's quiet with the bird over it (2.6 s in the fork's
    measure). *)

val takeoff_timeout_ms : int
(** 10000: the fade after the town's A, watched from the press on. *)

val landing_timeout_ms : int
(** 30000: the flight and the landing. *)
