(* Walks planned across water ({!Frlg_overworld.Frlg_steps}): a player on
   water surfs on, steps off onto land of elevation 3, and never steps from
   land onto water. The crossing to Seafoam Islands' west entrance, from the
   water off Route 19's beach to the cave on Route 20; legs from water timed at
   Surf's speed; and walks across Route 20, each leg held whole, where Swimmer
   Shirley (93, 10), who looks around, 5 tiles, sees the player or not: her
   battle, the player reckoned from when her text shows, then on. One fact a
   case. *)

open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module Route_target = Frlg_overworld.Route_target
module Route_walk = Frlg_overworld.Route_walk
module S = Scripted_screen

let w = mgba_world [ "FuchsiaCity"; "Route19"; "Route20"; "SeafoamIslands_1F" ]

let goal ?facing map (x, y) : Pokemon_engine.Pose.grid =
  { map; tiles = [ { x; y } ]; facing }

let plan_from (map, x, y, facing) goal =
  Route_target.plan w ~from:(place w map x y) ~facing:(Some facing) goal

let plan ~from goal () = legs_text w (plan_from from goal)

(* Each leg's hold: its tile time, and whether B is held. *)
let holds ~from goal () =
  match plan_from from goal with
  | Error e -> "error: " ^ e
  | Ok legs ->
      List.map
        (fun leg ->
          match
            Frlg_overworld.Route_legs.move_of w Running ~facing:None leg
          with
          | Ok (Hold { spec; running; _ }) ->
              Printf.sprintf "%s %d ms%s" (leg_text w leg) spec.tile_ms
                (if running then " B" else "")
          | Ok (Turn _) -> "a turn"
          | Error e -> "error: " ^ e)
        legs
      |> String.concat "; "

(* What a walk on a scripted screen came to. *)
type walked = {
  ended : string;  (** Where the walk ended, or why it failed. *)
  fought : int;  (** Trainer battles played. *)
  presses : string;
  log : string list;
}

(* Walks the planned legs on a screen that [react]s to the presses; a fought
   trainer's battle takes the screen back to the overworld. *)
let walk ?react ~from:((map, x, y, facing) as from) goal =
  let screen = S.create ?react () in
  let log = ref [] in
  let fought = ref 0 in
  let walker : Route_walk.t =
    {
      world = w;
      gait = Running;
      flee = (fun () -> ());
      fight_trainer =
        (fun () ->
          incr fought;
          S.show screen ~at_ms:screen.S.clock_ms S.Overworld;
          Ok ());
      watch_trainers = true;
      log = (fun line -> log := line :: !log);
    }
  in
  let ended =
    match plan_from from goal with
    | Error e -> "no plan: " ^ e
    | Ok legs -> (
        match
          S.run screen (fun () ->
              Route_walk.walk walker
                { place = place w map x y; facing = Some facing }
                legs)
        with
        | Ok at -> "at " ^ place_text w at.place
        | Error cause ->
            "failed " ^ Pokemon_engine.Failure.cause_to_string cause)
  in
  {
    ended;
    fought = !fought;
    presses = S.presses_text screen;
    log = List.rev !log;
  }

let ended walk () = walk.ended
let fought walk () = string_of_int walk.fought
let presses walk () = walk.presses

(* The log's lines that start with [prefix]. *)
let logged prefix walk () =
  List.filter (String.starts_with ~prefix) walk.log |> String.concat "\n"

(* A trainer's text [ms] into the [nth] hold. *)
let speaks_into ~nth ~ms screen (p : S.press) =
  if S.holds_dpad p && p.index = nth then
    S.show screen ~at_ms:(p.at_ms + ms) S.Dialog

let off_route19_beach = ("Route19", 16, 9, Direction.South)
let east_of_shirley = ("Route20", 98, 6, Direction.West)
let plateau = goal "Route20" (77, 6)
let case name input expectation = { Table_test.name; input; expectation }
let nobody = lazy (walk ~from:east_of_shirley plateau)

(* Shirley's north line crosses row 6 at (93, 6), 5 tiles into "west 21": her
   text is due 665 + 2101 ms into the hold. *)
let shirley =
  lazy (walk ~react:(speaks_into ~nth:0 ~ms:2800) ~from:east_of_shirley plateau)

let forced f walked () = f (Lazy.force walked) ()

(* Where a text [elapsed_ms] into a hold of [tiles] west from [(x, y)] on
   Route 20 stopped the player. *)
let stopped (x, y) ~tiles ~elapsed_ms () =
  let start = place w "Route20" x y in
  let leg : Frlg_overworld.Trainer_crossing.leg =
    {
      kind = Walk { tiles; to_wall = false };
      direction = West;
      warps = false;
      wild = true;
      facing_after = West;
      start;
      finish = { start with tile = { x = x - tiles; y } };
    }
  in
  match
    Frlg_overworld.Held_crossing.stopped_on w ~beaten:[] ~tile_ms:133
      ~elapsed_ms leg
  with
  | Some c -> Printf.sprintf "%s, %d steps" (place_text w c.place) c.steps
  | None -> "nowhere"

let () =
  Table_test.run "surf_route"
    [
      case "from Fuchsia's Fly landing down to the beach path's shore"
        (plan
           ~from:("FuchsiaCity", 25, 32, Direction.South)
           (goal ~facing:Direction.South "Route19" (16, 8)))
        "south 12 -> Route19 (13, 8) south; east 3 (to wall) -> Route19 (16, \
         8) east; face south -> Route19 (16, 8) south";
      case "from the plateau's landing into the cave's west mouth"
        (plan
           ~from:("Route20", 77, 6, Direction.West)
           (goal "SeafoamIslands_1F" (6, 21)))
        "north 1 (to wall) -> Route20 (77, 5) north; west 11 (to wall) -> \
         Route20 (66, 5) west; south 5 (to wall) -> Route20 (66, 10) south; \
         west 6 -> Route20 (60, 10) west; north 2 (warp) -> SeafoamIslands_1F \
         (6, 21) north";
      case "from the water off Route 19's beach to the cave's west mouth"
        (plan ~from:off_route19_beach (goal "SeafoamIslands_1F" (6, 21)))
        "south 12 -> Route19 (16, 21) south; west 11 (to wall) -> Route19 (5, \
         21) west; south 1 (to wall) -> Route19 (5, 22) south; west 2 (to \
         wall) -> Route19 (3, 22) west; south 17 (to wall) -> Route19 (3, 39) \
         south; west 1 (to wall) -> Route19 (2, 39) west; south 11 -> Route19 \
         (2, 50) south; west 26 -> Route20 (96, 10) west; north 4 (to wall) -> \
         Route20 (96, 6) north; west 19 -> Route20 (77, 6) west; north 1 (to \
         wall) -> Route20 (77, 5) north; west 11 (to wall) -> Route20 (66, 5) \
         west; south 5 (to wall) -> Route20 (66, 10) south; west 6 -> Route20 \
         (60, 10) west; north 2 (warp) -> SeafoamIslands_1F (6, 21) north";
      case "on the beach, no walk goes into the water"
        (plan
           ~from:("Route19", 16, 8, Direction.South)
           (goal "Route19" (16, 12)))
        "error: no walk reaches Route19 (16, 12)";
      case "legs from water are surfed at a run's tile time, without B"
        (holds ~from:east_of_shirley (goal "Route20" (66, 5)))
        "west 21 -> Route20 (77, 6) west 133 ms; north 1 (to wall) -> Route20 \
         (77, 5) north 133 ms B; west 11 (to wall) -> Route20 (66, 5) west 133 \
         ms B";
      case "nobody speaks: the walk ends on the plateau" (forced ended nobody)
        "at Route20 (77, 6)";
      case "nobody speaks: no battle" (forced fought nobody) "0";
      case "nobody speaks: the leg across Shirley's sight is one hold"
        (forced presses nobody) "left 2726";
      case "nobody speaks: the leg is held whole"
        (forced (logged "Route: west") nobody)
        "Route: west 21, held whole.";
      case "Shirley speaks: the walk still ends on the plateau"
        (forced ended shirley) "at Route20 (77, 6)";
      case "Shirley speaks: her battle is played" (forced fought shirley) "1";
      case "Shirley speaks: the player is reckoned in her north line"
        (forced (logged "Route: a trainer's text") shirley)
        "Route: a trainer's text 2800ms into the hold: stopped on (93, 6), 5 \
         of 21 tiles (text due 2766ms-2766ms).";
      case "Shirley speaks: she stands below the player"
        (forced (logged "Route: the trainer stands") shirley)
        "Route: the trainer stands on (93, 7); on from (93, 6).";
      case "a text 300ms into a hold begun in Shirley's east line: its start"
        (stopped (98, 10) ~tiles:8 ~elapsed_ms:300)
        "Route20 (98, 10), 0 steps";
      case "a text 2.6s into a hold toward Shirley: her line's first tile"
        (stopped (100, 10) ~tiles:6 ~elapsed_ms:2640)
        "Route20 (98, 10), 2 steps";
      case "a text 2.1s into a hold toward Shirley: the tile beside her"
        (stopped (100, 10) ~tiles:6 ~elapsed_ms:2100)
        "Route20 (94, 10), 6 steps";
    ]
