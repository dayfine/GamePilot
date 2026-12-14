(* A whole-tile model of FireRed's overworld, for walking routes without a
   console: the player's map, tile and facing on the maps, moved by the D-pad
   presses the walker sends, and the screen those moves show, as recorded
   frames on a Scripted_screen timeline (its effect handler runs the walk);
   FireRed's step model, times and screens on the shared Overworld_sim.
   Ported from the fork's Overworld/PokemonFRLG_OverworldSim.{h,cpp},
   PokemonFRLG_OverworldSimState.h and PokemonFRLG_OverworldSimScreens.h:
   a tile per tile time while the D-pad is held, by the maps' step rules
   (the planner's own Frlg_steps.press, as in the fork);
   ledges hopped the way they face; a warp's fade (black, then the new map);
   a sign walked into going north or south speaks until B closes it; a turn
   tap only turns, a step tap steps once unless it comes inside the lockout
   after the last one; a hold through a turn loses a walking tile.

   Faults are injected through [faults], a hook per step, warp and turn tap
   and two warp delays, as the fork's sim script injects them.

   Where we differ: B held runs where the map allows it, at the fork's surf
   tile time (the fork does not model running); water is surfed on any step
   onto it, with no Surf field action as the fork's; a ledge hop takes
   two walking tiles at any gait (pokefirered's 32-frame jump), and a step on
   rock stairs its slow time; a battle on a ledge hop is timed from its
   landing tile, not the hop's start. A step onto a connected map stalls a
   tile at the gait's tile time, and only where the world's edges stall. A
   tap held on from the last with no release is a new press, not one hold.

   Not modelled yet: trainers' sight (every trainer stands as if beaten),
   wandering people (they stand on their tile), the Bicycle, spinners, lifts,
   cut trees, Strength, dark caves, a scripted scene, a map preview's fades. *)

open Grid_maps
open Frlg_overworld
module S = Scripted_screen
module G = Grid_sim_fixtures.Overworld_sim

(* What a step does beyond moving the player (Grid_sim_fixtures'). *)
type step_fault = G.step_fault =
  | Walks
  | Wild_battle
  | Wild_battle_flash_missed
  | Wild_battle_after_hold of int

(* What a step onto a warp does: [Dead_warp] leaves the player where they
   were, with no fade, as a wall would. *)
type warp_fault = G.warp_fault = Warps | Dead_warp

type faults = G.faults = {
  step : int -> Connected_maps.place Grid_planning.Leg.step -> step_fault;
  warp : int -> warp_fault;
  drops_turn_tap : int -> bool;
  late_fade_ms : int;
  fade_in_ms : int;
  battle_seen_late_ms : int;
  connection_stall_tiles :
    int -> Connected_maps.place Grid_planning.Leg.step -> int;
  overshoots_turn_tap : int -> bool;
  extra_step_on_hold : int -> bool;
}

let no_faults = G.no_faults
let timing = Sim_timing.timing
let mechanics = Move_mechanics.frlg

(* A frame about every 16 ms, as the console's 60 fps. *)
let frame_ms = 16

let map_of (w : Frlg_steps.world) (p : Connected_maps.place) =
  Connected_maps.map w.maps p.map

let walk_tile_ms d = Move_mechanics.along mechanics.walk.tile d

(* Surfing and running (B held where the map allows it) go at the running
   tile time. *)
let gait_of w ~running (from : Connected_maps.place) =
  if Frlg_steps.on_water w from || (running && (map_of w from).allow_running)
  then mechanics.run
  else mechanics.walk

(* The time of the step from [from] to [next]: a ledge hop is two walking
   tiles; a slide over ice its first tile at the gait, the rest at a run's; a
   step on rock stairs its gait's slow time. *)
let step_ms w ~running (from : Connected_maps.place) d next =
  let gait = gait_of w ~running from in
  match Frlg_steps.slide_tiles w from d with
  | Some tiles ->
      Move_mechanics.along gait.tile d
      + ((tiles - 1) * Move_mechanics.along mechanics.run.tile d)
  | None ->
      if Frlg_steps.hop_tiles w from d > 1 then 2 * walk_tile_ms d
      else if Frlg_steps.slow_step w from d next then gait.slow_step_ms
      else Move_mechanics.along gait.tile d

let steps : Frlg_steps.world G.steps =
  {
    press = Frlg_steps.press;
    step_ms;
    tile_ms =
      (fun w ~running from d ->
        Move_mechanics.along (gait_of w ~running from).tile d);
    walk_tile_ms;
    hops = (fun w from d -> Frlg_steps.hop_tiles w from d > 1);
    sign_ahead = Frlg_steps.sign_ahead;
    edge_stalls = (fun w -> w.edge_stalls);
    place_text = Frlg_world.place_text;
  }

let game : (Frlg_steps.world, S.screen) G.game =
  {
    steps;
    timing;
    screens =
      {
        overworld = S.Overworld;
        black = S.Black;
        dialog = S.Dialog;
        flash = S.Flash;
        faint_flash = S.Faint_flash;
        battle = S.Battle;
      };
    new_screen = (fun () -> S.create ~frame_ms ());
  }

(* The sim's fields, in scope here for the tests that read them. *)
type ('world, 'screen) sim = ('world, 'screen) G.t = {
  game : ('world, 'screen) G.game;
  world : 'world;  (** The game's: holes drop the player. *)
  screen : 'screen Grid_sim_fixtures.Screen_timeline.t;
  faults : faults;
  mutable place : Connected_maps.place;
  mutable facing : Grid_geometry.Direction.t;
  mutable scene : int;
  mutable camera : Grid_geometry.Tile_pos.t;
  mutable free_at : int;
  mutable battle : bool;
  mutable taps_from : int;
  mutable last_step_tap : int option;
  mutable steps : int;
  mutable warp_steps : int;
  mutable warps : int;
  mutable turn_taps : int;
  mutable connection_steps : int;
  mutable holds : int;
  mutable notes : string list;
  mutable violations : string list;
}

type t = (Frlg_steps.world, S.screen) sim

(* The whole game screen as gray pixels (Boulder_press's probe, which
   Walked_tiles counts a hold's tiles by): a texture the map scrolls over, 16
   pixels a step (the sim's camera), a new one after each warp. Its gray at
   each pixel is a hash of the pixel, so no shift but the true one lines two
   shots up. *)
let screen_probe = List.hd Boulder_press.probes
let screen_width = 240
let screen_height = 160
let tile_px = 16
let texture ~scene x y = Hashtbl.hash (scene, x, y) land 255

let camera_shot ~scene (camera : Grid_geometry.Tile_pos.t) =
  let left = camera.x * tile_px and top = camera.y * tile_px in
  Wire.Gray_pixels
    {
      width = screen_width;
      height = screen_height;
      pixels =
        String.init (screen_width * screen_height) (fun i ->
            Char.chr
              (texture ~scene
                 (left + (i mod screen_width))
                 (top + (i / screen_width))));
    }

(* The screen probe while the overworld shows and Walked_tiles subscribes it,
   each camera's shot made once. *)
let camera_probes (t : t) =
  let shots = Hashtbl.create 16 in
  fun ~subscribed screen ->
    if screen <> S.Overworld || not (List.mem screen_probe.id subscribed) then
      []
    else
      let key = (t.scene, t.camera) in
      let shot =
        match Hashtbl.find_opt shots key with
        | Some shot -> shot
        | None ->
            let shot = camera_shot ~scene:t.scene t.camera in
            Hashtbl.add shots key shot;
            shot
      in
      [ (screen_probe.id, shot) ]

(* With [shows_map] the screen probe shows the map ({!camera_probes}), so
   the walker counts its holds' tiles; else it reads nothing there. *)
let create ?faults ?(shows_map = false) world place facing : t =
  let t =
    G.create ?faults ~game
      (Frlg_steps.with_avoid_holes world ~avoid_holes:false)
      place facing
  in
  if shows_map then t.screen.more_probes <- camera_probes t;
  t

let run = G.run
let flee = G.flee
