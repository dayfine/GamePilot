(* Walks planned across water ({!Frlg_overworld.Frlg_steps}): a player on
   water surfs on, steps off onto land of elevation 3, and never steps from
   land onto water. The crossing to Seafoam Islands' west entrance, from the
   water off Route 19's beach to the cave on Route 20; legs from water timed at
   Surf's speed; and walks across Route 20, each leg held whole, where Swimmer
   Shirley (93, 10), who looks around, 5 tiles, sees the player or not: her
   battle, the player reckoned from when her text shows, then on. One fact a
   case. *)

open OUnit2
open Matchers
open Grid_geometry
open Grid_maps
open Grid_planning
open Frlg_overworld_fixtures
open Frlg_world
module Route_target = Frlg_overworld.Route_target
module Route_walk = Frlg_overworld.Route_walk
module S = Scripted_screen

let w = mgba_world [ "FuchsiaCity"; "Route19"; "Route20"; "SeafoamIslands_1F" ]

(* Re-declared so [ppx_test_matcher] derives [match_candidate]. *)
type candidate = Frlg_overworld.Held_crossing.candidate = {
  steps : int;
  place : Connected_maps.place;
  trainers : Frlg_overworld.Trainer_sight.trainer list;
  earliest_ms : int;
  latest_ms : int option;
}
[@@deriving test_matcher]

let goal ?facing map (x, y) : Pokemon_engine.Pose.grid =
  { map; tiles = [ { x; y } ]; facing }

let plan_from (map, x, y, facing) goal =
  Route_target.plan w ~from:(place w map x y) ~facing:(Some facing) goal

let at map (x, y) = equal_to ~printer:(place_text w) (place w map x y)
let direction d = equal_to ~printer:Direction.name d

let kind_text : Leg.kind -> string = function
  | Walk { tiles; to_wall } ->
      Printf.sprintf "walk %d%s" tiles (if to_wall then " (to wall)" else "")
  | Face -> "face"
  | Special_step _ -> "special step"

(* A leg's matcher, every field named, as [ppx_test_matcher] would derive it
   ([Leg.t] has a type parameter, which the deriver does not take). *)
let match_leg ~kind ~direction ~warps ~wild ~facing_after ~start ~finish :
    Connected_maps.place Leg.t matcher =
  all_of
    [
      field (fun (l : _ Leg.t) -> l.kind) kind;
      field (fun (l : _ Leg.t) -> l.direction) direction;
      field (fun (l : _ Leg.t) -> l.warps) warps;
      field (fun (l : _ Leg.t) -> l.wild) wild;
      field (fun (l : _ Leg.t) -> l.facing_after) facing_after;
      field (fun (l : _ Leg.t) -> l.start) start;
      field (fun (l : _ Leg.t) -> l.finish) finish;
    ]

(* A leg held [tiles] [d] (to the wall, through a warp) to [map]'s [(x, y)],
   the player then facing [d]. *)
let walks ?(to_wall = false) ?(warps = false) d tiles map xy =
  match_leg
    ~kind:(equal_to ~printer:kind_text (Leg.Walk { tiles; to_wall }))
    ~direction:(direction d)
    ~warps:(equal_to ~printer:string_of_bool warps)
    ~wild:__ ~facing_after:(direction d) ~start:__ ~finish:(at map xy)

(* A turn on the spot at [map]'s [(x, y)] to face [d]. *)
let faces d map xy =
  match_leg
    ~kind:(equal_to ~printer:kind_text Leg.Face)
    ~direction:(direction d) ~warps:__ ~wild:__ ~facing_after:(direction d)
    ~start:__ ~finish:(at map xy)

let plan_case name ~from goal legs =
  name >:: fun _ ->
  assert_that (plan_from from goal) (is_ok_and_holds (elements_are legs))

(* A leg's hold from water or land: its tile time, and whether B is held. *)
let held ~tile_ms ~b =
  is_ok_and_holds
    (matching
       (function
         | Frlg_overworld.Route_legs.Hold { spec; running; _ } ->
             Some (spec.tile_ms, running)
         | Turn _ | Tap_steps _ -> None)
       (pair
          (equal_to ~printer:string_of_int tile_ms)
          (equal_to ~printer:string_of_bool b)))

let with_moves legs =
  List.map
    (fun leg ->
      (leg, Frlg_overworld.Route_legs.move_of w Running ~facing:None leg))
    legs

(* What a walk on a scripted screen came to. *)
type walked = {
  ended : (Connected_maps.place, string) result;
      (** Where the walk ended, or why it failed. *)
  fought : int;  (** Trainer battles played. *)
  presses : string;
  log : string list;
}
[@@deriving test_matcher]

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
      flee = (fun () -> Ok ());
      fight_trainer =
        (fun () ->
          incr fought;
          S.show screen ~at_ms:screen.S.clock_ms S.Overworld;
          Ok ());
      watch_trainers = true;
      walked = Frlg_overworld.Walked_trail.create ();
      delays = Frlg_overworld.Walk_interrupts.delays ~console:false;
      log = (fun line -> log := line :: !log);
    }
  in
  let ended =
    match plan_from from goal with
    | Error e -> Error ("no plan: " ^ e)
    | Ok legs -> (
        match
          S.run screen (fun () ->
              Route_walk.walk walker
                { place = place w map x y; facing = Some facing }
                legs)
        with
        | Ok at -> Ok at.place
        | Error cause ->
            Error ("failed " ^ Pokemon_engine.Failure.cause_to_string cause))
  in
  {
    ended;
    fought = !fought;
    presses = S.presses_text screen;
    log = List.rev !log;
  }

let ended_at map xy =
  match_walked
    ~ended:(is_ok_and_holds (at map xy))
    ~fought:__ ~presses:__ ~log:__

let fought n =
  match_walked ~ended:__
    ~fought:(equal_to ~printer:string_of_int n)
    ~presses:__ ~log:__

let pressed text =
  match_walked ~ended:__ ~fought:__
    ~presses:(equal_to ~printer:Fun.id text)
    ~log:__

(* The log's lines that start with [prefix] are [lines]. *)
let logged prefix lines =
  match_walked ~ended:__ ~fought:__ ~presses:__
    ~log:
      (matching
         (fun log -> Some (List.filter (String.starts_with ~prefix) log))
         (elements_are (List.map (equal_to ~printer:Fun.id) lines)))

(* A trainer's text [ms] into the [nth] hold; B closes it onto their battle. *)
let speaks_into ~nth ~ms screen (p : S.press) =
  if S.holds_dpad p && p.index = nth then
    S.show screen ~at_ms:(p.at_ms + ms) S.Dialog
  else if p.buttons = [ Wire.B ] && S.screen_at screen p.at_ms = S.Dialog then
    S.show screen ~at_ms:(p.at_ms + 1) S.Battle

let off_route19_beach = ("Route19", 16, 9, Direction.South)
let east_of_shirley = ("Route20", 98, 6, Direction.West)
let plateau = goal "Route20" (77, 6)
let nobody = lazy (walk ~from:east_of_shirley plateau)

(* Shirley's north line crosses row 6 at (93, 6), 5 tiles into "west 21": her
   text is due 665 + 2101 ms into the hold. *)
let shirley =
  lazy (walk ~react:(speaks_into ~nth:0 ~ms:2800) ~from:east_of_shirley plateau)

let walk_case name walked matcher =
  name >:: fun _ -> assert_that (Lazy.force walked) matcher

(* Where a text [elapsed_ms] into a hold of [tiles] west from [(x, y)] on
   Route 20 stopped the player. *)
let stopped (x, y) ~tiles ~elapsed_ms =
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
  Frlg_overworld.Held_crossing.stopped_on w ~beaten:[] ~tile_ms:133 ~elapsed_ms
    leg

let stopped_case name from ~tiles ~elapsed_ms ~on ~steps =
  name >:: fun _ ->
  assert_that
    (stopped from ~tiles ~elapsed_ms)
    (is_some_and
       (match_candidate
          ~steps:(equal_to ~printer:string_of_int steps)
          ~place:(at "Route20" on) ~trainers:__ ~earliest_ms:__ ~latest_ms:__))

let plans =
  [
    plan_case "from Fuchsia's Fly landing down to the beach path's shore"
      ~from:("FuchsiaCity", 25, 32, Direction.South)
      (goal ~facing:Direction.South "Route19" (16, 8))
      [
        walks South 12 "Route19" (13, 8);
        walks ~to_wall:true East 3 "Route19" (16, 8);
        faces South "Route19" (16, 8);
      ];
    plan_case "from the plateau's landing into the cave's west mouth"
      ~from:("Route20", 77, 6, Direction.West)
      (goal "SeafoamIslands_1F" (6, 21))
      [
        walks ~to_wall:true North 1 "Route20" (77, 5);
        walks ~to_wall:true West 11 "Route20" (66, 5);
        walks ~to_wall:true South 5 "Route20" (66, 10);
        walks West 6 "Route20" (60, 10);
        walks ~warps:true North 2 "SeafoamIslands_1F" (6, 21);
      ];
    plan_case "from the water off Route 19's beach to the cave's west mouth"
      ~from:off_route19_beach
      (goal "SeafoamIslands_1F" (6, 21))
      [
        walks South 12 "Route19" (16, 21);
        walks ~to_wall:true West 11 "Route19" (5, 21);
        walks ~to_wall:true South 1 "Route19" (5, 22);
        walks ~to_wall:true West 2 "Route19" (3, 22);
        walks ~to_wall:true South 17 "Route19" (3, 39);
        walks ~to_wall:true West 1 "Route19" (2, 39);
        walks South 11 "Route19" (2, 50);
        walks West 26 "Route20" (96, 10);
        walks ~to_wall:true North 4 "Route20" (96, 6);
        walks West 19 "Route20" (77, 6);
        walks ~to_wall:true North 1 "Route20" (77, 5);
        walks ~to_wall:true West 11 "Route20" (66, 5);
        walks ~to_wall:true South 5 "Route20" (66, 10);
        walks West 6 "Route20" (60, 10);
        walks ~warps:true North 2 "SeafoamIslands_1F" (6, 21);
      ];
    ( "on the beach, no walk goes into the water" >:: fun _ ->
      assert_that
        (plan_from
           ("Route19", 16, 8, Direction.South)
           (goal "Route19" (16, 12)))
        (is_error_and_holds
           (equal_to ~printer:Fun.id "no walk reaches Route19 (16, 12)")) );
    ( "legs from water are surfed at a run's tile time, without B" >:: fun _ ->
      assert_that
        (plan_from east_of_shirley (goal "Route20" (66, 5)))
        (is_ok_and_holds
           (matching
              (fun legs -> Some (with_moves legs))
              (elements_are
                 [
                   pair
                     (walks West 21 "Route20" (77, 6))
                     (held ~tile_ms:133 ~b:false);
                   pair
                     (walks ~to_wall:true North 1 "Route20" (77, 5))
                     (held ~tile_ms:133 ~b:true);
                   pair
                     (walks ~to_wall:true West 11 "Route20" (66, 5))
                     (held ~tile_ms:133 ~b:true);
                 ]))) );
  ]

let walks_by_shirley =
  [
    walk_case "nobody speaks: the walk ends on the plateau" nobody
      (ended_at "Route20" (77, 6));
    walk_case "nobody speaks: no battle" nobody (fought 0);
    walk_case "nobody speaks: the leg across Shirley's sight is one hold" nobody
      (pressed "left 2726");
    walk_case "nobody speaks: the leg is held whole" nobody
      (logged "Route: west" [ "Route: west 21, held whole." ]);
    walk_case "Shirley speaks: the walk still ends on the plateau" shirley
      (ended_at "Route20" (77, 6));
    walk_case "Shirley speaks: her battle is played" shirley (fought 1);
    walk_case "Shirley speaks: the player is reckoned in her north line" shirley
      (logged "Route: a trainer's text"
         [
           "Route: a trainer's text 2800ms into the hold: stopped on (93, 6), \
            5 of 21 tiles (text due 2766ms-2766ms).";
         ]);
    walk_case "Shirley speaks: she stands below the player" shirley
      (logged "Route: the trainer stands"
         [ "Route: the trainer stands on (93, 7); on from (93, 6)." ]);
  ]

let stops =
  [
    stopped_case
      "a text 300ms into a hold begun in Shirley's east line: its start"
      (98, 10) ~tiles:8 ~elapsed_ms:300 ~on:(98, 10) ~steps:0;
    stopped_case "a text 2.6s into a hold toward Shirley: her line's first tile"
      (100, 10) ~tiles:6 ~elapsed_ms:2640 ~on:(98, 10) ~steps:2;
    stopped_case "a text 2.1s into a hold toward Shirley: the tile beside her"
      (100, 10) ~tiles:6 ~elapsed_ms:2100 ~on:(94, 10) ~steps:6;
  ]

let () = run_test_tt_main ("surf_route" >::: plans @ walks_by_shirley @ stops)
