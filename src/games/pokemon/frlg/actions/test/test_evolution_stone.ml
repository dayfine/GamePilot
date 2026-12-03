(* The evolution stone action: its args (pure), and one stone on Level_up's
   fake game steps (Level_up_fake: a scripted console that answers each look
   in order and records each step taken; test_level_up has the level-up
   decisions). [stone_game_steps] fakes the bag around it: whether the stone is
   in the bag, and the USE and close presses, recorded beside Level_up's. *)

open OUnit2
open Matchers
open Frlg_actions
open Pokemon_level_up_fake
open Level_up_fake

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let use_equal = equal_to ~printer:Evolution_stone.describe
let code = field (fun (c : Pokemon_engine.Failure.cause) -> c.code)
let text = equal_to ~printer:Fun.id
let decode json = Evolution_stone.decode (obj json)

let decoding =
  [
    ( "a slot, expecting a species" >:: fun _ ->
      assert_that
        (decode
           {|{"item": "leaf-stone", "target_slot": 6, "expect_species": "vileplume"}|})
        (is_ok_and_holds
           (use_equal
              {
                stone = "leaf-stone";
                member = Slot 6;
                expect_species = Some "vileplume";
              })) );
    ( "a species" >:: fun _ ->
      assert_that
        (decode {|{"item": "fire-stone", "species": "growlithe"}|})
        (is_ok_and_holds
           (use_equal
              {
                stone = "fire-stone";
                member = Species "growlithe";
                expect_species = None;
              })) );
    ( "not a stone: bad_args" >:: fun _ ->
      assert_that
        (decode {|{"item": "rare-candy", "target_slot": 1}|})
        (is_error_and_holds (code (text "bad_args"))) );
    ( "no member: bad_args" >:: fun _ ->
      assert_that
        (decode {|{"item": "water-stone"}|})
        (is_error_and_holds (code (text "bad_args"))) );
  ]

let gloom : Pokemon_battle.Level_up.member =
  { slot = 6; species = "gloom"; nickname = None }

let stone_game_steps ?(in_bag = true) g : Evolution_stone.game_steps =
  {
    open_bag =
      (fun ~stone ->
        note g ("open_bag " ^ stone);
        Ok in_bag);
    use_on = (fun ~stone:_ ~slot -> Ok (note g (Printf.sprintf "use %d" slot)));
    level_up = fake_game_steps g;
    close_bag = (fun () -> Ok (note g "close_bag"));
    log = ignore;
  }

(* The run's result and the steps the fake saw, in order. *)
let stone ?in_bag ?(item = "leaf-stone") looks =
  let g = game looks in
  let r =
    Evolution_stone.run (stone_game_steps ?in_bag g) ~stone:item ~member:gloom
  in
  (r, List.rev g.trace)

let steps names = elements_are (List.map text names)
let declined n = is_ok_and_holds (equal_to ~printer:string_of_int n)
let failed c = is_error_and_holds (code (text c))
let evolving = Pokemon_battle.Level_up.Evolving None
let opened = [ "open_bag leaf-stone"; "use 6" ]

let result_and_steps name looks ?in_bag ?item result trace =
  name >:: fun _ ->
  let r, seen = stone ?in_bag ?item looks in
  assert_that r result;
  assert_that seen (steps trace)

let uses =
  [
    result_and_steps "the scene runs, nothing pressed, back to the bag"
      [ evolving; Back ] (declined 0)
      (opened @ [ "wait"; "close_bag" ]);
    result_and_steps "a move offered after it: declined"
      [ evolving; Move_prompt; Back ]
      (declined 1)
      (opened @ [ "wait"; "no"; "close_bag" ]);
    result_and_steps "no scene: no evolution, the bag closed" [ Back ]
      (failed "no_evolution") (opened @ [ "close_bag" ]);
    result_and_steps "nothing showed: failed, the bag left open" []
      (failed "stone_failed") opened;
    result_and_steps "none in the bag" [] ~in_bag:false (failed "not_in_bag")
      [ "open_bag leaf-stone" ];
    result_and_steps "a stats window: failed, the bag left open" [ stats ]
      (failed "stone_failed") opened;
    result_and_steps "not a stone: nothing pressed" [] ~item:"rare-candy"
      (failed "not_a_stone") [];
  ]

let () = run_test_tt_main ("evolution stone" >::: decoding @ uses)
