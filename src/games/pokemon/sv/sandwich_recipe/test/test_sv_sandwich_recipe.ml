(* The Normal Encounter sandwich's data and arithmetic, against the fork's
   tables: the recipe splits into fillings and condiments, the fillings sort
   and fill plates as the fork counts them, placement boxes follow the fork's
   lists for each layout, plate targets and labels map as the fork's switch
   does, and the hand steering's boxes and pushes. *)

open OUnit2
open Matchers
module Filling = Sv_sandwich_recipe.Filling
module Recipe = Sv_sandwich_recipe.Recipe
module Plates = Sv_sandwich_recipe.Plates
module Hand = Sv_sandwich_recipe.Hand_steer

let ints =
  equal_to ~printer:(fun l -> String.concat "; " (List.map string_of_int l))

let int = equal_to ~printer:string_of_int
let strings = equal_to ~printer:(String.concat "; ")

let counts =
  equal_to ~printer:(fun l ->
      String.concat "; "
        (List.map (fun (s, n) -> Printf.sprintf "%s x%d" s n) l))

let box_text (b : Wire.box) =
  Printf.sprintf "(%.3f %.3f %.3f %.3f)" b.x b.y b.w b.h

let box = equal_to ~printer:box_text
let boxes = equal_to ~printer:(fun l -> String.concat " " (List.map box_text l))
let close a b = Float.abs (a -. b) < 1e-9

let pair =
  equal_to
    ~printer:(fun (a, b) -> Printf.sprintf "(%.4f, %.4f)" a b)
    ~cmp:(fun (a, b) (c, d) -> close a c && close b d)

let get slug = Option.get (Filling.find slug)
let left : Wire.box = { x = 0.386; y = 0.507; w = 0.060; h = 0.055 }
let centre : Wire.box = { x = 0.470; y = 0.507; w = 0.060; h = 0.055 }
let right : Wire.box = { x = 0.554; y = 0.507; w = 0.060; h = 0.055 }
let normal = Recipe.of_ingredients Recipe.normal_encounter

let placement slug servings want _ =
  assert_that
    (Filling.placement (get slug) ~servings)
    (is_ok_and_holds (boxes want))

let nth_placement slug servings i want _ =
  assert_that
    (Result.map
       (fun l -> List.nth l i)
       (Filling.placement (get slug) ~servings))
    (is_ok_and_holds (box want))

let fork_box (x, y, w, h) : Wire.box = { x; y; w; h }

let fork_lists_of (f : Filling.t) =
  match f.layout with
  | Flat_circle -> Fork_placements.flat_circle
  | Big_single -> Fork_placements.big_single
  | Four_pieces -> Fork_placements.four_pieces
  | Cherry_tomato -> Fork_placements.cherry_tomato

(* All 24 of the fork's lists, through every filling that uses each. *)
let fork_lists _ =
  assert_that
    (List.length (List.concat_map snd Fork_placements.all))
    (int (4 * Filling.max_servings));
  List.iter
    (fun (f : Filling.t) ->
      List.iter
        (fun (servings, want) ->
          assert_that
            (Filling.placement f ~servings)
            (is_ok_and_holds (boxes (List.map fork_box want))))
        (fork_lists_of f))
    Filling.all

let refused r _ = assert_that r (is_error_and_holds (fun _ -> ()))

let filling_tests =
  [
    ( "the fork's 36 fillings, baguette first" >:: fun _ ->
      assert_that (List.length Filling.all) (int 36);
      assert_that (List.hd Filling.all).name
        (equal_to ~printer:Fun.id "baguette") );
    ( "chorizo: 3 pieces, 2 servings a plate" >:: fun _ ->
      let f = get "chorizo" in
      assert_that [ f.pieces_per_serving; f.servings_per_plate ] (ints [ 3; 2 ])
    );
    ( "condiments and the accented jalapeno" >:: fun _ ->
      assert_that
        (List.map Filling.is_filling
           [ "mayonnaise"; "whipped-cream"; "jalape\xc3\xb1o"; "banana" ])
        (equal_to [ false; false; true; true ]) );
    "flat circle: left, centre, right a serving"
    >:: placement "chorizo" 2 [ left; centre; right; left; centre; right ];
    "big single, 1: the centre" >:: placement "hamburger" 1 [ centre ];
    "big single, 3: left, right, centre"
    >:: placement "rice" 3 [ left; right; centre ];
    "big single, 6: left and right three times"
    >:: placement "noodles" 6 [ left; right; left; right; left; right ];
    ( "basil: four pieces a serving" >:: fun _ ->
      assert_that
        (Result.map List.length (Filling.placement (get "basil") ~servings:2))
        (is_ok_and_holds (int 8)) );
    "cherry tomatoes, 4: the fourth row's first box"
    >:: nth_placement "cherry-tomatoes" 4 9
          { x = 0.412; y = 0.462; w = 0.062; h = 0.067 };
    "cherry tomatoes, 5: the flat circle after four rows"
    >:: nth_placement "cherry-tomatoes" 5 12 left;
    "cherry tomatoes, 6: the flat circle twice after four rows"
    >:: nth_placement "cherry-tomatoes" 6 17 right;
    "every layout, 1 to 6 servings: the fork's lists" >:: fork_lists;
    "no placement for 0 servings"
    >:: refused (Filling.placement (get "egg") ~servings:0);
    "no placement for 7 servings"
    >:: refused (Filling.placement (get "egg") ~servings:7);
  ]

let recipe_tests =
  [
    ( "Normal Encounter: chorizo x4, banana x2 as fillings" >:: fun _ ->
      assert_that normal.fillings (counts [ ("banana", 2); ("chorizo", 4) ]) );
    ( "Normal Encounter: mayonnaise x3, whipped cream x1 as condiments"
    >:: fun _ ->
      assert_that normal.condiments
        (counts [ ("mayonnaise", 3); ("whipped-cream", 1) ]) );
  ]

let amounts slugs want _ =
  assert_that
    (Plates.plate_amounts (Recipe.of_ingredients slugs))
    (is_ok_and_holds (ints want))

let target i side r_presses _ =
  let t = Plates.plate_target ~previous:Plates.first_plate i in
  assert_that (t.side, t.r_presses) (equal_to (side, r_presses))

let plate_tests =
  [
    ( "Normal Encounter: chorizo before banana" >:: fun _ ->
      assert_that
        (Plates.sorted_fillings normal)
        (strings [ "chorizo"; "banana" ]) );
    "Normal Encounter: three plates of 6 pieces"
    >:: amounts Recipe.normal_encounter [ 6; 6; 6 ];
    "a part plate after the full ones"
    >:: amounts
          [ "lettuce"; "lettuce"; "chorizo"; "chorizo"; "chorizo" ]
          [ 6; 3; 3; 3 ];
    "hamburger: a plate a serving"
    >:: amounts [ "hamburger"; "hamburger" ] [ 1; 1 ];
    "baguette goes on no plate"
    >:: refused (Plates.plate_amounts (Recipe.of_ingredients [ "baguette" ]));
    ( "pieces to place: 12 for 4 chorizo" >:: fun _ ->
      assert_that
        (Plates.pieces_to_place "chorizo" ~servings:4)
        (is_ok_and_holds (int 12)) );
    "no pieces of a condiment"
    >:: refused (Plates.pieces_to_place "mayonnaise" ~servings:1);
    "plate 0: centre" >:: target 0 Plates.Centre 0;
    "plate 2: right" >:: target 2 Plates.Right 0;
    "plate 5: left after 3 R" >:: target 5 Plates.Left 3;
    ( "plate 7: the previous plate's box, read on the centre" >:: fun _ ->
      let previous = (Plates.plate_target ~previous:Plates.first_plate 2).box in
      let t = Plates.plate_target ~previous 7 in
      assert_that (t.side, t.r_presses) (equal_to (Plates.Centre, 0));
      assert_that t.box (box previous) );
    ( "two chorizo plates" >:: fun _ ->
      assert_that
        (Plates.plate_indices
           ~plate_order:[ "chorizo"; "banana"; "chorizo" ]
           "chorizo")
        (is_ok_and_holds (ints [ 0; 2 ])) );
    ( "one plate: taken as the filling" >:: fun _ ->
      assert_that
        (Plates.plate_indices ~plate_order:[ "ham" ] "chorizo")
        (is_ok_and_holds (ints [ 0 ])) );
    "unread filling on several plates"
    >:: refused (Plates.plate_indices ~plate_order:[ "ham"; "egg" ] "chorizo");
  ]

let near = equal_to ~printer:string_of_float ~cmp:close

let hand_tests =
  [
    ( "hand box centred on the hand" >:: fun _ ->
      assert_that (Hand.hand_box (0.5, 0.5)).x (near (0.5 -. 0.0355)) );
    ( "expanded box kept on screen" >:: fun _ ->
      assert_that
        (Hand.expand_box { x = 0.05; y = 0.9; w = 0.1; h = 0.1 })
        (box { x = 0.0; y = 0.75; w = 0.4; h = 0.25 }) );
    ( "reached within half the target" >:: fun _ ->
      assert_that
        (List.map (Hand.reached ~target:left) [ (0.416, 0.534); (0.45, 0.534) ])
        (equal_to [ true; false ]) );
    ( "far right and down: full push right" >:: fun _ ->
      assert_that (Hand.push ~target:right (0.0, 0.5345)) (pair (1.0, 0.0)) );
    ( "below the target: push up" >:: fun _ ->
      assert_that (Hand.push ~target:centre (0.5, 1.0)) (pair (0.0, 1.0)) );
    ( "near: in proportion" >:: fun _ ->
      let tx = 0.5 and ty = 0.5345 in
      assert_that
        (Hand.push ~target:centre (tx -. 0.0625, ty))
        (pair (0.25, 0.0)) );
    ( "on the centre: no push" >:: fun _ ->
      assert_that (Hand.push ~target:centre (0.5, 0.5345)) (pair (0.0, 0.0)) );
  ]

let () =
  run_test_tt_main
    ("sv_sandwich_recipe"
    >::: [
           "filling" >::: filling_tests;
           "recipe" >::: recipe_tests;
           "plates" >::: plate_tests;
           "hand_steer" >::: hand_tests;
         ])
