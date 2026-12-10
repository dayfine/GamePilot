(* A whole-tile overworld sim for any grid game, for walking routes without a
   console: the player's map, tile and facing moved by the D-pad presses
   through the game's step model, the screens those moves show on a
   Screen_timeline. *)

open Grid_maps
open Grid_geometry
include Overworld_game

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
}

let no_faults =
  {
    step = (fun _ _ -> Walks);
    warp = (fun _ -> Warps);
    drops_turn_tap = (fun _ -> false);
    late_fade_ms = 0;
    fade_in_ms = 0;
    battle_seen_late_ms = 0;
  }

type ('world, 'screen) t = {
  game : ('world, 'screen) game;
  world : 'world;
  screen : 'screen Screen_timeline.t;
  faults : faults;
  mutable place : Connected_maps.place;
  mutable facing : Direction.t;
  mutable scene : int;
      (** Which screen the map scrolls on: a new one after each warp. *)
  mutable camera : Tile_pos.t;
      (** How far the map has scrolled on [scene], in tiles: a step each step
          taken, as the screen follows the player across a map's edge too. *)
  mutable free_at : int;  (** From this ms the game takes the D-pad. *)
  mutable bump_ends : int;  (** The last wall bump plays until this ms. *)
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

let show t ~at_ms screen = Screen_timeline.show t.screen ~at_ms screen
let timing t = t.game.timing
let screens t = t.game.screens
let place_text t = t.game.steps.place_text t.world t.place

(* Blocked holding [d] from [at] until [until]: the bump plays again while
   held, the last one whole; a sign walked into going north or south speaks
   until B closes it. *)
let bump t d ~at ~until =
  let bump_ms = (timing t).bump_ms in
  if bump_ms > 0 then
    t.bump_ends <- at + ((until - at + bump_ms - 1) / bump_ms * bump_ms);
  if t.game.steps.sign_ahead t.world t.place d then (
    t.free_at <- max_int;
    show t ~at_ms:(at + (timing t).message_ms) (screens t).dialog;
    note t "reads the sign ahead of %s." (place_text t))

(* The warp just taken by the step ending at [ends]: the fade's black, then
   the new map, which takes input once it shows. *)
let fade t ~ends =
  t.warps <- t.warps + 1;
  let shows = ends + (timing t).fade_ms + t.faults.late_fade_ms in
  t.free_at <- shows + t.faults.fade_in_ms;
  show t ~at_ms:ends (screens t).black;
  show t ~at_ms:shows (screens t).overworld;
  note t "warped to %s." (place_text t)

let wild_battle t ~flash ~at =
  let at = at + t.faults.battle_seen_late_ms in
  t.battle <- true;
  t.free_at <- max_int;
  let timing = timing t and screens = screens t in
  show t ~at_ms:(at + timing.flash_ms)
    (if flash then screens.flash else screens.faint_flash);
  show t ~at_ms:(at + timing.flash_ms + timing.flash_shown_ms) screens.overworld;
  show t ~at_ms:(at + timing.battle_screen_ms) screens.battle;
  note t "a wild battle on %s%s." (place_text t)
    (if flash then "" else " (flash missed)")

(* The tiles a step scrolls the map: to its tile on the same map, one tile
   its way across an edge. *)
let scrolled t (step : Connected_maps.place Grid_planning.Leg.step) =
  if step.next.map = t.place.map then
    Tile_pos.
      {
        x = step.next.tile.x - t.place.tile.x;
        y = step.next.tile.y - t.place.tile.y;
      }
  else Tile_pos.next { x = 0; y = 0 } step.facing

let move t (step : Connected_maps.place Grid_planning.Leg.step) =
  (if step.warped then (
     t.scene <- t.scene + 1;
     t.camera <- { x = 0; y = 0 })
   else
     let d = scrolled t step in
     t.camera <- { x = t.camera.x + d.x; y = t.camera.y + d.y });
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
    match t.game.steps.press t.world t.place d with
    | None -> bump t d ~at ~until
    | Some { special_step = Some _; _ } -> ()
    | Some step when dead_warp t step -> note t "the warp ahead does nothing."
    | Some step ->
        (* A step onto a connected map waits a tile while the game loads it. *)
        let stall = t.game.steps.tile_ms t.world ~running t.place d in
        let at =
          if step.connection && t.game.steps.edge_stalls t.world then at + stall
          else at
        in
        if at < until then walk_step t d step ~running ~at ~until

(* A battle's times count from the step's start, as the fork's; a ledge
   hop's from its landing tile, where the game sets the battle off. *)
and walk_step t d step ~running ~at ~until =
  let ends = at + t.game.steps.step_ms t.world ~running t.place d step.next in
  let hop = t.game.steps.hops t.world t.place d in
  let battle_at = if hop then ends - t.game.steps.walk_tile_ms d else at in
  move t step;
  if step.warped then fade t ~ends
  else
    match t.faults.step t.steps step with
    | Wild_battle -> wild_battle t ~flash:true ~at:battle_at
    | Wild_battle_flash_missed -> wild_battle t ~flash:false ~at:battle_at
    | Wild_battle_after_hold ms ->
        let flash_at = max (battle_at + (timing t).flash_ms) (until + ms) in
        wild_battle t ~flash:true ~at:(flash_at - (timing t).flash_ms)
    | Walks -> take_steps t d ~running ~at:ends ~until

(* A hold that starts facing another way loses a walking tile to the turn,
   unless it comes during a bump, which it ends with a step. *)
let walk_hold t d ~running ~at ~until =
  let turns = t.facing <> d && at >= t.bump_ends in
  let at = if turns then at + t.game.steps.walk_tile_ms d else at in
  t.facing <- d;
  take_steps t d ~running ~at ~until

let turn t d =
  t.turn_taps <- t.turn_taps + 1;
  if t.faults.drops_turn_tap t.turn_taps then
    note t "the turn tap %s is dropped." (Direction.name d)
  else t.facing <- d

let step_tap t d ~running ~at ~until =
  match t.last_step_tap with
  | Some last when at < last + (timing t).step_tap_lockout_ms ->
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
  let tap = hold_ms <= (timing t).longest_tap_ms in
  let on_screen = Screen_timeline.screen_at t.screen at in
  if on_screen <> (screens t).overworld || at < t.free_at then stuck t d
  else if tap && at < t.taps_from then stuck t d
  else if tap && t.facing <> d && at >= t.bump_ends then turn t d
  else if tap then step_tap t d ~running ~at ~until
  else walk_hold t d ~running ~at ~until

(* B closes a message on screen; the player moves again once it is gone. *)
let press_b t ~at =
  if Screen_timeline.screen_at t.screen at = (screens t).dialog then (
    t.free_at <- at + (timing t).message_close_ms;
    show t ~at_ms:t.free_at (screens t).overworld)

let react t (p : Screen_timeline.press) =
  let running = List.mem Wire.B p.buttons in
  match List.find_map direction_of p.buttons with
  | Some d -> dpad t d ~running ~at:p.at_ms ~hold_ms:p.hold_ms
  | None -> if running then press_b t ~at:p.at_ms

let create ?(faults = no_faults) ~game world place facing =
  let t =
    {
      game;
      world;
      screen = game.new_screen ();
      faults;
      place;
      facing;
      scene = 0;
      camera = { x = 0; y = 0 };
      free_at = 0;
      bump_ends = 0;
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

let run t f = Screen_timeline.run t.screen f

(* Runs from the wild battle: waits for its screen and the battle, then the
   overworld, which ignores taps a moment. Only under {!run}. *)
let flee t () =
  if not t.battle then (
    violation t "fled a battle that is not there.";
    Error (Pokemon_engine.Failure.cause "not_fled" "no battle to flee"))
  else
    let timing = timing t and screens = screens t in
    let battle_shows _ =
      Screen_timeline.screen_at t.screen t.screen.clock_ms = screens.battle
    in
    ignore (Effects.await ~timeout_ms:timing.battle_screen_ms battle_shows);
    ignore (Effects.await ~timeout_ms:timing.battle_ms (fun _ -> false));
    let now = t.screen.clock_ms in
    t.battle <- false;
    t.free_at <- now;
    t.taps_from <- now + timing.battle_exit_lockout_ms;
    show t ~at_ms:now screens.overworld;
    note t "ran from the battle.";
    Ok ()
