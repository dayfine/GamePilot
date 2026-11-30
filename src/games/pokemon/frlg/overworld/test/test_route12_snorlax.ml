(* Route 12's walk south from Lavender past where the Snorlax slept
   (Scene_removed_people): the Poke Flute's battle removes it for good, so the
   only land way south goes over its tile. *)

open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module Route_target = Frlg_overworld.Route_target

let w = mgba_world [ "Route12"; "Route12_NorthEntrance_1F" ]

let goal map (x, y) facing : Pokemon_engine.Pose.grid =
  { map; tiles = [ { x; y } ]; facing }

let walk ~from:(map, x, y, facing) goal () =
  legs_text w
    (Route_target.plan w ~from:(place w map x y) ~facing:(Some facing) goal)

let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "route12_snorlax"
    [
      case "from the gate's south door over the Snorlax's tile"
        (walk
           ~from:("Route12", 14, 22, Direction.South)
           (goal "Route12" (14, 72) None))
        "south 5 (to wall) -> Route12 (14, 27) south; east 5 (to wall) -> \
         Route12 (19, 27) east; south 4 -> Route12 (19, 31) south; west 6 (to \
         wall) -> Route12 (13, 31) west; south 6 (to wall) -> Route12 (13, 37) \
         south; west 5 (to wall) -> Route12 (8, 37) west; south 6 -> Route12 \
         (8, 43) south; east 5 -> Route12 (13, 43) east; south 5 (to wall) -> \
         Route12 (13, 48) south; east 4 (to wall) -> Route12 (17, 48) east; \
         south 10 -> Route12 (17, 58) south; west 5 (to wall) -> Route12 (12, \
         58) west; north 5 (to wall) -> Route12 (12, 53) north; west 4 (to \
         wall) -> Route12 (8, 53) west; south 11 (to wall) -> Route12 (8, 64) \
         south; east 6 -> Route12 (14, 64) east; south 8 -> Route12 (14, 72) \
         south";
    ]
