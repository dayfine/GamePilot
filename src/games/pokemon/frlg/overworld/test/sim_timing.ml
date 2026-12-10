(* The overworld sim's times (Overworld_sim), as the fork's SimTiming in
   Overworld/PokemonFRLG_OverworldSimState.h. Ours: a wall bump is
   pokefirered's 32-frame walk in place (PlayerNotOnBikeCollide,
   src/field_player_avatar.c; MovementAction_WalkInPlaceSlowDown_Step0 in
   src/event_object_movement.c). *)

(* How long after a step's press each thing shows, in ms, and the battle's
   own times. *)
type timing = Grid_sim_fixtures.Overworld_sim.timing = {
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
}

let timing =
  {
    flash_ms = 300;
    flash_shown_ms = 60;
    battle_screen_ms = 3700;
    message_ms = 400;
    message_close_ms = 1000;
    fade_ms = 1000;
    battle_ms = 10000;
    battle_exit_lockout_ms = 500;
    longest_tap_ms = 133;
    step_tap_lockout_ms = 620;
    bump_ms = 533;
  }
