open OUnit2
open Matchers
open Sv_ground_shape

let near = float_equal ~epsilon:1e-9
let solve = Linear_equations.solve

let test_solved _ =
  assert_that
    (solve [| [| 2.; 1. |]; [| 1.; 3. |] |] [| 4.; 7. |])
    (is_some_and (field Array.to_list (elements_are [ near 1.; near 2. ])))

let test_nothing_on_the_diagonal _ =
  assert_that
    (solve
       [| [| 0.; 1.; 0. |]; [| 0.; 0.; 2. |]; [| 4.; 0.; 0. |] |]
       [| 5.; 6.; 8. |])
    (is_some_and
       (field Array.to_list (elements_are [ near 2.; near 5.; near 3. ])))

let test_no_single_answer _ =
  assert_that (solve [| [| 1.; 2. |]; [| 2.; 4. |] |] [| 1.; 2. |]) is_none

let suite =
  "linear equations"
  >::: [
         "solved" >:: test_solved;
         "nothing on the diagonal" >:: test_nothing_on_the_diagonal;
         "no single answer" >:: test_no_single_answer;
       ]

let () = run_test_tt_main suite
