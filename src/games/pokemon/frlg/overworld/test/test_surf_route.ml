(* Walks planned across water ({!Frlg_overworld.Frlg_steps}): a player on
   water surfs on, steps off onto land of elevation 3, and never steps from
   land onto water. The crossing to Seafoam Islands' west entrance, from the
   water off Route 19's beach to the cave on Route 20; legs from water timed at
   Surf's speed; a run over ledges, each hop timed as one jump; and a walk
   across Route 20 where Swimmer Shirley (93, 10), who looks every way 5
   tiles, sees the player: her battle, then on. *)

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

(* The first leg's hold, at a run: its tiles' time and how long it is held. *)
let first_hold ~from goal () =
  match plan_from from goal with
  | Error e -> "error: " ^ e
  | Ok [] -> "no legs"
  | Ok (leg :: _) -> (
      match Frlg_overworld.Route_legs.move_of w Running ~facing:None leg with
      | Ok (Hold { spec; _ }) ->
          Printf.sprintf "%s: held %d ms"
            (Grid_walker.Leg_spec.to_string spec)
            (Grid_walker.Leg_timing.hold_ms spec spec.tiles)
      | Ok (Turn _) -> "a turn"
      | Error e -> "error: " ^ e)

(* Walks the planned legs on a screen that [react]s to the presses; a fought
   trainer's battle takes the screen back to the overworld. The outcome, the
   presses and the log. *)
let walk ?react ~from:((map, x, y, facing) as from) goal () =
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
  let outcome =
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
  String.concat "\n"
    (Printf.sprintf "%s; fought %d; %s" outcome !fought (S.presses_text screen)
    :: List.rev !log)

(* A trainer's text 2 s after the [nth] hold's end. *)
let speaks_after ~nth screen (p : S.press) =
  if S.holds_dpad p && p.index = nth then
    S.show screen ~at_ms:(p.at_ms + p.hold_ms + 2000) S.Dialog

let off_route19_beach = ("Route19", 16, 9, Direction.South)
let east_of_shirley = ("Route20", 98, 6, Direction.West)
let plateau = goal "Route20" (77, 6)
let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "surf_route"
    [
      case "from Fuchsia's Fly landing down to the beach path's shore"
        (plan
           ~from:("FuchsiaCity", 25, 32, Direction.South)
           (goal ~facing:Direction.South "Route19" (16, 8)))
        "south 12 -> Route19 (13, 8) south; east 3 (to wall) -> Route19 (16, \
         8) east; face south -> Route19 (16, 8) south";
      case "the run south from Fuchsia over four ledges: each hop four tiles"
        (first_hold
           ~from:("FuchsiaCity", 25, 32, Direction.South)
           (goal ~facing:Direction.South "Route19" (16, 8)))
        "south 24: held 3125 ms";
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
      case "nobody speaks: the water walked to the plateau"
        (walk ~from:east_of_shirley plateau)
        "at Route20 (77, 6); fought 0; left 598, left 2061\n\
         Route: west 5\n\
         Route: no trainer spoke on (93, 6) in 3835ms.\n\
         Route: west 16";
      case "Shirley sees the player: her battle, then on from there"
        (walk ~react:(speaks_after ~nth:0) ~from:east_of_shirley plateau)
        "at Route20 (77, 6); fought 1; left 598, left 2061\n\
         Route: west 5\n\
         Route: a trainer saw the player on (93, 6): their battle.\n\
         Route: the trainer stands on (93, 7); on from (93, 6).\n\
         Route: west 16";
    ]
