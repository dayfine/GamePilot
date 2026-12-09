(* A whole-tile model of FireRed's overworld, for walking routes without a
   console: the player's map, tile and facing on the maps, moved by the D-pad
   presses the walker sends, and the screen those moves show, as recorded
   frames on a Scripted_screen timeline (its effect handler runs the walk).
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
open Grid_geometry
open Frlg_overworld
module S = Scripted_screen

(* What a step does beyond moving the player: [Wild_battle_flash_missed] is a
   battle whose flash the walker does not see, only its screen seconds later,
   as the fork's SimEncounter's seen_late. *)
type step_fault = Walks | Wild_battle | Wild_battle_flash_missed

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
}

let no_faults =
  {
    step = (fun _ _ -> Walks);
    warp = (fun _ -> Warps);
    drops_turn_tap = (fun _ -> false);
    late_fade_ms = 0;
    fade_in_ms = 0;
  }

let timing = Sim_timing.timing
let mechanics = Move_mechanics.frlg

(* A frame about every 16 ms, as the console's 60 fps. *)
let frame_ms = 16

type t = {
  world : Frlg_steps.world;  (** The game's: holes drop the player. *)
  screen : S.t;
  faults : faults;
  mutable place : Connected_maps.place;
  mutable facing : Direction.t;
  mutable free_at : int;  (** From this ms the game takes the D-pad. *)
  mutable battle : bool;  (** A wild battle shows or is about to. *)
  mutable taps_from : int;  (** Taps count from this ms: a battle's lockout. *)
  mutable last_step_tap : int option;  (** When the last step tap started. *)
  mutable steps : int;
  mutable warp_steps : int;
  mutable warps : int;
  mutable turn_taps : int;
  mutable notes : string list;  (** Newest first. *)
  mutable violations : string list;
      (** What the walker did that the game would not let pass, newest first:
          the D-pad held into a battle, a battle fled that is not there. *)
}

let note t fmt =
  Printf.ksprintf
    (fun s ->
      t.notes <- Printf.sprintf "[Sim %d ms] %s" t.screen.clock_ms s :: t.notes)
    fmt

let violation t fmt =
  Printf.ksprintf (fun s -> t.violations <- s :: t.violations) fmt

let map_of t (p : Connected_maps.place) = Connected_maps.map t.world.maps p.map
let walk_tile_ms d = Move_mechanics.along mechanics.walk.tile d

(* Surfing and running (B held where the map allows it) go at the running
   tile time. *)
let gait_of t ~running (from : Connected_maps.place) =
  if
    Frlg_steps.on_water t.world from
    || (running && (map_of t from).allow_running)
  then mechanics.run
  else mechanics.walk

(* The time of the step from [from] to [next]: a ledge hop is two walking
   tiles; a step on rock stairs its gait's slow time. *)
let step_ms t ~running (from : Connected_maps.place) d next =
  let gait = gait_of t ~running from in
  if Frlg_steps.hop_tiles t.world from d > 1 then 2 * walk_tile_ms d
  else if Frlg_steps.slow_step t.world from d next then gait.slow_step_ms
  else Move_mechanics.along gait.tile d

let show t ~at_ms screen = S.show t.screen ~at_ms screen

(* Blocked holding [d] at [at]: a sign walked into going north or south
   speaks until B closes it. *)
let bump t d ~at =
  if Frlg_steps.sign_ahead t.world t.place d then (
    t.free_at <- max_int;
    show t ~at_ms:(at + timing.message_ms) S.Dialog;
    note t "reads the sign ahead of %s." (Frlg_world.place_text t.world t.place))

(* The warp just taken by the step ending at [ends]: the fade's black, then
   the new map, which takes input once it shows. *)
let fade t ~ends =
  t.warps <- t.warps + 1;
  let shows = ends + timing.fade_ms + t.faults.late_fade_ms in
  t.free_at <- shows + t.faults.fade_in_ms;
  show t ~at_ms:ends S.Black;
  show t ~at_ms:shows S.Overworld;
  note t "warped to %s." (Frlg_world.place_text t.world t.place)

let wild_battle t ~flash ~at =
  t.battle <- true;
  t.free_at <- max_int;
  if flash then (
    show t ~at_ms:(at + timing.flash_ms) S.Flash;
    show t ~at_ms:(at + timing.flash_ms + timing.flash_shown_ms) S.Overworld);
  show t ~at_ms:(at + timing.battle_screen_ms) S.Battle;
  note t "a wild battle on %s%s."
    (Frlg_world.place_text t.world t.place)
    (if flash then "" else " (flash missed)")

let move t (step : Connected_maps.place Grid_planning.Leg.step) =
  t.place <- step.next;
  t.facing <- step.facing;
  t.steps <- t.steps + 1

(* A step onto a warp the fault leaves dead. *)
let dead_warp t (step : _ Grid_planning.Leg.step) =
  step.warped
  &&
  (t.warp_steps <- t.warp_steps + 1;
   t.faults.warp t.warp_steps = Dead_warp)

(* The steps of [d] held until [until], the first starting at [at]; each stops
   the hold if the game stops the player there. *)
let rec take_steps t d ~running ~at ~until =
  if at < until then
    match Frlg_steps.press t.world t.place d with
    | None -> bump t d ~at
    | Some { special_step = Some _; _ } -> ()
    | Some step when dead_warp t step -> note t "the warp ahead does nothing."
    | Some step ->
        (* A step onto a connected map waits a tile while the game loads it. *)
        let stall = Move_mechanics.along (gait_of t ~running t.place).tile d in
        let at =
          if step.connection && t.world.edge_stalls then at + stall else at
        in
        if at < until then walk_step t d step ~running ~at ~until

(* A battle's times count from the step's start, as the fork's; a ledge
   hop's from its landing tile, where the game sets the battle off. *)
and walk_step t d step ~running ~at ~until =
  let ends = at + step_ms t ~running t.place d step.next in
  let hop = Frlg_steps.hop_tiles t.world t.place d > 1 in
  let battle_at = if hop then ends - walk_tile_ms d else at in
  move t step;
  if step.warped then fade t ~ends
  else
    match t.faults.step t.steps step with
    | Wild_battle -> wild_battle t ~flash:true ~at:battle_at
    | Wild_battle_flash_missed -> wild_battle t ~flash:false ~at:battle_at
    | Walks -> take_steps t d ~running ~at:ends ~until

(* A hold that starts facing another way loses a walking tile to the turn. *)
let walk_hold t d ~running ~at ~until =
  let at = if t.facing <> d then at + walk_tile_ms d else at in
  t.facing <- d;
  take_steps t d ~running ~at ~until

let turn t d =
  t.turn_taps <- t.turn_taps + 1;
  if t.faults.drops_turn_tap t.turn_taps then
    note t "the turn tap %s is dropped." (Direction.name d)
  else t.facing <- d

let step_tap t d ~running ~at ~until =
  match t.last_step_tap with
  | Some last when at < last + timing.step_tap_lockout_ms ->
      note t "the step tap %s is ignored, %d ms after the last."
        (Direction.name d) (at - last)
  | _ ->
      let before = t.steps in
      walk_hold t d ~running ~at ~until;
      if t.steps > before then t.last_step_tap <- Some at

let stuck t d =
  if t.battle then
    violation t "the D-pad held %s into a battle." (Direction.name d)
  else
    note t "the D-pad held %s while the player cannot move." (Direction.name d)

let direction_of = function
  | Wire.Up -> Some Direction.North
  | Down -> Some South
  | Left -> Some West
  | Right -> Some East
  | _ -> None

let dpad t d ~running ~at ~hold_ms =
  let until = at + hold_ms in
  let tap = hold_ms <= timing.longest_tap_ms in
  if S.screen_at t.screen at <> S.Overworld || at < t.free_at then stuck t d
  else if tap && at < t.taps_from then stuck t d
  else if tap && t.facing <> d then turn t d
  else if tap then step_tap t d ~running ~at ~until
  else walk_hold t d ~running ~at ~until

(* B closes a message on screen; the player moves again once it is gone. *)
let press_b t ~at =
  if S.screen_at t.screen at = S.Dialog then (
    t.free_at <- at + timing.message_close_ms;
    show t ~at_ms:t.free_at S.Overworld)

let react t (p : S.press) =
  let running = List.mem Wire.B p.buttons in
  match List.find_map direction_of p.buttons with
  | Some d -> dpad t d ~running ~at:p.at_ms ~hold_ms:p.hold_ms
  | None -> if running then press_b t ~at:p.at_ms

let create ?(faults = no_faults) world place facing =
  let t =
    {
      world = Frlg_steps.with_avoid_holes world ~avoid_holes:false;
      screen = S.create ~frame_ms ();
      faults;
      place;
      facing;
      free_at = 0;
      battle = false;
      taps_from = 0;
      last_step_tap = None;
      steps = 0;
      warp_steps = 0;
      warps = 0;
      turn_taps = 0;
      notes = [];
      violations = [];
    }
  in
  t.screen.react <- (fun _ p -> react t p);
  t

let run t f = S.run t.screen f

(* Runs from the wild battle: waits for its screen and the battle, then the
   overworld, which ignores taps a moment. Only under {!run}. *)
let flee t () =
  if not t.battle then (
    violation t "fled a battle that is not there.";
    Error (Pokemon_engine.Failure.cause "not_fled" "no battle to flee"))
  else
    let battle_shows _ = S.screen_at t.screen t.screen.clock_ms = S.Battle in
    ignore (Effects.await ~timeout_ms:timing.battle_screen_ms battle_shows);
    ignore (Effects.await ~timeout_ms:timing.battle_ms (fun _ -> false));
    let now = t.screen.clock_ms in
    t.battle <- false;
    t.free_at <- now;
    t.taps_from <- now + timing.battle_exit_lockout_ms;
    show t ~at_ms:now S.Overworld;
    note t "ran from the battle.";
    Ok ()
