(* The surf_legs action: its args, the turns and holds of a crossing on fake
   game steps, and a leg held to its wall on a scripted screen (Scripted_screen),
   once straight and once stopped by a wild battle that is fled before the hold
   is taken up again. *)

open Frlg_actions
open Frlg_overworld
module S = Frlg_overworld_fixtures.Scripted_screen
module D = Grid_geometry.Direction

let args json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let decoded json () =
  match Surf_legs.legs_of_args (args json) with
  | Ok legs -> String.concat ", " (List.map Water_legs.to_string legs)
  | Error cause -> Pokemon_engine.Failure.cause_to_string cause

let power_plant =
  {|{"legs": [{"direction": "south", "tiles": 45}, {"direction": "west", "tiles": 17},
     {"direction": "north", "tiles": 8}, {"direction": "north", "tiles": 5}]}|}

(* Each step called is noted; the holds named in [fails] fail as a leg
   interrupted too often. *)
let fake_game_steps ?(fails = []) steps : Surf_legs.game_steps =
  let note s = steps := s :: !steps in
  {
    turn = (fun d -> note ("turn " ^ D.name d));
    hold_to_wall =
      (fun leg ->
        let name = Water_legs.to_string leg in
        note ("hold " ^ name);
        if List.mem name fails then
          Error (Pokemon_engine.Failure.cause "interrupted" name)
        else Ok ());
  }

let crossed ?fails ~facing json () =
  let steps = ref [] in
  let legs = Result.get_ok (Surf_legs.legs_of_args (args json)) in
  let outcome =
    match
      Surf_legs.cross ~log:ignore (fake_game_steps ?fails steps) ~facing legs
    with
    | Ok () -> "ok"
    | Error c -> c.code
  in
  String.concat "; " (outcome :: List.rev !steps)

let fled = ref 0

(* One leg held on a screen that [react]s to the presses: the outcome, the
   battles fled, the presses. Fleeing takes the screen back to the
   overworld. *)
let held ?react leg () =
  let screen = S.create ?react () in
  fled := 0;
  let flee () =
    incr fled;
    screen.S.shows <- [ (screen.S.clock_ms, S.Overworld) ]
  in
  let outcome =
    S.run screen (fun () -> Water_legs.hold_to_wall ~flee ~log:ignore leg)
  in
  Printf.sprintf "%s; fled %d; %s"
    (match outcome with
    | Ok () -> "ok"
    | Error c -> Pokemon_engine.Failure.cause_to_string c)
    !fled (S.presses_text screen)

(* A wild battle's flash a second into the first hold, then its screen. *)
let battle_in_first_hold screen (p : S.press) =
  if S.holds_dpad p && p.index = 0 then (
    S.show screen ~at_ms:(p.at_ms + 1000) S.Flash;
    S.show screen ~at_ms:(p.at_ms + 1060) S.Overworld;
    S.show screen ~at_ms:(p.at_ms + 2000) S.Battle)

let south_45 = { Water_legs.direction = D.South; tiles = 45 }
let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "surf_legs"
    [
      case "the Power Plant's legs" (decoded power_plant)
        "south 45, west 17, north 8, north 5";
      case "no legs" (decoded {|{"legs": []}|})
        "bad_args: surf_legs: legs is empty: name one leg or more.";
      case "legs left out: none" (decoded {|{}|})
        "bad_args: surf_legs: legs is empty: name one leg or more.";
      case "a leg of no tiles"
        (decoded {|{"legs": [{"direction": "south", "tiles": 0}]}|})
        "bad_args: surf_legs: legs[0].tiles is 0, not 1 or more.";
      case "a leg with no direction"
        (decoded {|{"legs": [{"tiles": 3}]}|})
        "bad_args: surf_legs: legs[0].direction is missing.";
      case "facing east off the shore: a turn before each new way"
        (crossed ~facing:(Some D.East) power_plant)
        "ok; turn south; hold south 45; turn west; hold west 17; turn north; \
         hold north 8; hold north 5";
      case "already facing the first leg's way: no turn first"
        (crossed ~facing:(Some D.South)
           {|{"legs": [{"direction": "south", "tiles": 45}]}|})
        "ok; hold south 45";
      case "the facing not known: a turn first"
        (crossed ~facing:None
           {|{"legs": [{"direction": "south", "tiles": 45}]}|})
        "ok; turn south; hold south 45";
      case "a leg that fails stops the crossing"
        (crossed ~fails:[ "west 17" ] ~facing:(Some D.South) power_plant)
        "interrupted; hold south 45; turn west; hold west 17";
      case "a leg held to its wall: two walking tiles past its 45"
        (held south_45) "ok; fled 0; down 12549";
      case "a wild battle on the way: fled, and the leg held again"
        (held ~react:battle_in_first_hold south_45)
        "ok; fled 1; down 12549 x2";
    ]
