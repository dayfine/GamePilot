(* BDSP's part of the shared overworld sim (Grid_sim_fixtures.Overworld_sim):
   its step model (Bdsp_steps.press, as its planner has it), its tile times and
   a screen type with nothing on it to read. The tile times are the fork's BDSP
   AutoStory sim's (AutoStory/PokemonBDSP_AutoStory_Sim.h): a tile across in
   160 ms, up or down in 240 ms.

   Where we differ: the fork's sim models one Jubilife corner by hand; this
   one walks every map Bdsp_world joins. A ledge hop takes two tiles' time. No
   step meets a battle, no sign speaks and no door warps (Bdsp_steps never
   walks through one), so the battle, message and fade times below are never
   shown; they are FireRed's (Sim_timing). *)

open Grid_maps
open Grid_geometry
open Bdsp_overworld
module G = Grid_sim_fixtures.Overworld_sim
module T = Grid_sim_fixtures.Screen_timeline

type screen = Overworld | Black | Dialog | Flash | Battle

let tile_across_ms = 160
let tile_up_down_ms = 240

(* A frame about every 16 ms, as the console's 60 fps. *)
let frame_ms = 16

let tile_ms d =
  if Direction.is_across d then tile_across_ms else tile_up_down_ms

let hops w (from : Connected_maps.place) d =
  match Connected_maps.neighbour w.Bdsp_steps.maps from d with
  | None -> false
  | Some next -> (
      match Bdsp_steps.press w from d with
      | Some s -> Connected_maps.compare_place s.next next <> 0
      | None -> false)

let steps : Bdsp_steps.world G.steps =
  {
    press = Bdsp_steps.press;
    step_ms =
      (fun w ~running:_ from d _ ->
        if hops w from d then 2 * tile_ms d else tile_ms d);
    tile_ms = (fun _ ~running:_ _ d -> tile_ms d);
    walk_tile_ms = tile_ms;
    hops;
    sign_ahead = (fun _ _ _ -> false);
    edge_stalls = (fun _ -> false);
    place_text =
      (fun w p ->
        Pokemon_engine.Pose.observed_to_string (Bdsp_route.observed_of w p None));
  }

let timing : G.timing =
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
    bump_ms = 0;
  }

let screen_game : screen T.game =
  {
    initial = Overworld;
    probes = (fun ~subscribed:_ _ -> []);
    on_press = (fun _ _ -> ());
  }

let game : (Bdsp_steps.world, screen) G.game =
  {
    steps;
    timing;
    screens =
      {
        overworld = Overworld;
        black = Black;
        dialog = Dialog;
        flash = Flash;
        faint_flash = Overworld;
        battle = Battle;
      };
    new_screen = (fun () -> T.create ~game:screen_game ~frame_ms ());
  }
