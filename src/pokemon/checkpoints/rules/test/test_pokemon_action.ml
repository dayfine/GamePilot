(* Pokemon_action.to_string: formats each action and its flags. No fakes:
   formatting is pure. *)

open OUnit2
open Matchers
open Pokemon_rules
module A = Pokemon_action
module D = Grid_geometry.Direction

let town : Pose.grid =
  { map = "Town"; tiles = [ { x = 4; y = 0 } ]; facing = Some D.North }

let check name action expected =
  name >:: fun _ ->
  assert_that (A.to_string action) (equal_to ~printer:Fun.id expected)

let route ?(fight_wild = false) ?(fight_trainers = false) ?(avoid_holes = true)
    () : A.t =
  Route { target = town; fight_wild; fight_trainers; avoid_holes }

let tests =
  [
    check "new_game" New_game "new_game";
    check "game_settings" Game_settings "game_settings";
    check "route plain" (route ()) "route to Town (4, 0) north";
    check "route fighting wild"
      (route ~fight_wild:true ())
      "route to Town (4, 0) north fighting";
    check "route fighting trainers"
      (route ~fight_trainers:true ())
      "route to Town (4, 0) north fighting trainers";
    check "route dropping through holes"
      (route ~avoid_holes:false ())
      "route to Town (4, 0) north dropping through holes";
    check "route all flags"
      (route ~fight_wild:true ~fight_trainers:true ~avoid_holes:false ())
      "route to Town (4, 0) north fighting fighting trainers dropping through \
       holes";
    check "ready" (Ready town) "ready at Town (4, 0) north";
    check "legs plain"
      (Legs
         {
           legs =
             [
               { direction = D.East; tiles = 3 };
               { direction = D.South; tiles = 1 };
             ];
           fight_wild = false;
         })
      "legs east 3, south 1";
    check "legs fighting"
      (Legs { legs = [ { direction = D.West; tiles = 2 } ]; fight_wild = true })
      "legs fighting west 2";
    check "step" (Step D.South) "step south";
    check "battle" (Battle { may_lose = false }) "battle";
    check "battle may lose" (Battle { may_lose = true }) "battle (may lose)";
    check "train" (Train 3) "train 3";
    check "heal" Heal "heal";
    check "shop"
      (Shop
         [
           { item = "retro-mail"; quantity = 2 };
           { item = "potion"; quantity = 1 };
         ])
      "shop 2 retro-mail, 1 potion";
  ]

let () = run_test_tt_main ("pokemon_action" >::: tests)
