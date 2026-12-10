(* What a game gives the shared Overworld_sim: its step model, its times and
   its screens. Each game's own test folder has its record. *)

open Grid_maps
open Grid_geometry

(* How long after a step's press each thing shows, in ms, and the battle's
   own times. *)
type timing = {
  flash_ms : int;
  flash_shown_ms : int;  (** A flash's darkest frames last this long. *)
  battle_screen_ms : int;
  message_ms : int;
  message_close_ms : int;
  fade_ms : int;  (** From the step's end to the new map. *)
  battle_ms : int;  (** A battle, from its screen to fled. *)
  battle_exit_lockout_ms : int;
  longest_tap_ms : int;  (** The longest press that is a tap. *)
  step_tap_lockout_ms : int;
  bump_ms : int;
      (** A bump into a wall, played whole once begun; 0 for none. A direction
          pressed during it walks, where it would only turn. *)
}

(* What a game's overworld does with a press: its step model and timings. *)
type 'world steps = {
  press :
    'world ->
    Connected_maps.place ->
    Direction.t ->
    Connected_maps.place Grid_planning.Leg.step option;
      (** What pressing the direction once does, as the game's planner has it.
      *)
  step_ms :
    'world ->
    running:bool ->
    Connected_maps.place ->
    Direction.t ->
    Connected_maps.place ->
    int;
      (** The time of the step from a place to the next. *)
  tile_ms :
    'world -> running:bool -> Connected_maps.place -> Direction.t -> int;
      (** A tile's time at the gait there: a connected map's load stall. *)
  walk_tile_ms : Direction.t -> int;  (** A walking tile: a turn's loss. *)
  hops : 'world -> Connected_maps.place -> Direction.t -> bool;
      (** A ledge hop: its battle counts from the landing tile. *)
  sign_ahead : 'world -> Connected_maps.place -> Direction.t -> bool;
  edge_stalls : 'world -> bool;
  place_text : 'world -> Connected_maps.place -> string;
}

(* The screens the sim shows, the game's own. *)
type 'screen screens = {
  overworld : 'screen;
  black : 'screen;
  dialog : 'screen;
  flash : 'screen;
  faint_flash : 'screen;
      (** A flash the game's flash reader misses: a battle's transition still
          moves the screen. *)
  battle : 'screen;
}

type ('world, 'screen) game = {
  steps : 'world steps;
  timing : timing;
  screens : 'screen screens;
  new_screen : unit -> 'screen Screen_timeline.t;
      (** A fresh timeline at the game's frame rate. *)
}
