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

(* What a step does beyond moving the player: [Wild_battle_flash_missed] is a
   battle whose flash the walker does not see, only its screen seconds later,
   as the fork's SimEncounter's seen_late: the flash shows too faint for the
   flash reader ([faint_flash]); [Wild_battle_after_hold ms] one whose flash
   shows only [ms] after the hold that walked onto it ended. *)
type step_fault =
  | Walks
  | Wild_battle
  | Wild_battle_flash_missed
  | Wild_battle_after_hold of int

(* What a step onto a warp does: [Dead_warp] leaves the player where they
   were, with no fade, as a wall would. *)
type warp_fault = Warps | Dead_warp

type faults = {
  step : int -> Connected_maps.place Grid_planning.Leg.step -> step_fault;
      (** Each step taken, numbered from 1: where it landed, whether it may meet
          a wild battle. *)
  warp : int -> warp_fault;  (** Each step onto a warp, numbered from 1. *)
  drops_turn_tap : int -> bool;
      (** Each tap that turns the player, numbered from 1: [true] if the game
          misses it, the player still facing the old way. *)
  late_fade_ms : int;  (** Every warp's fade ends this much later. *)
  fade_in_ms : int;
      (** After every warp's fade the new map shows but takes no input for this
          long, as the fork's SimTiming fade_in. *)
  battle_seen_late_ms : int;
      (** Every wild battle's flash and screen show this much later: the
          Switch's video lag (about 200 ms), against which the walker's flash
          delay, measured on mGBA, places the battle a tile too far on a running
          leg. *)
  connection_stall_tiles :
    int -> Connected_maps.place Grid_planning.Leg.step -> int;
      (** Extra tiles stalled on the k-th connection step (1-based). *)
  overshoots_turn_tap : int -> bool;
      (** On the k-th turn tap (1-based), turn and take one step forward. *)
  extra_step_on_hold : int -> bool;
      (** On the k-th hold (1-based), take one extra step after [until]. *)
}

let no_faults =
  {
    step = (fun _ _ -> Walks);
    warp = (fun _ -> Warps);
    drops_turn_tap = (fun _ -> false);
    late_fade_ms = 0;
    fade_in_ms = 0;
    battle_seen_late_ms = 0;
    connection_stall_tiles = (fun _ _ -> 0);
    overshoots_turn_tap = (fun _ -> false);
    extra_step_on_hold = (fun _ -> false);
  }
