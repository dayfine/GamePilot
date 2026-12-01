(* Pokemon_action_decode's route: [avoid_holes] is true unless the args say
   false, so only a route that means to drop through a hole may. No fakes:
   decoding is pure. *)

open OUnit2
open Matchers
open Pokemon_rules

let target : Yojson.Safe.t =
  `Assoc
    [ ("map", `String "Town"); ("tiles", `List [ `List [ `Int 4; `Int 0 ] ]) ]

let decode args =
  match Pokemon_plan_format.action_of_plan "route" with
  | Some decode -> decode ~where:"args." (("target", target) :: args)
  | None -> Error "no route decoder"

let avoid_holes : Pokemon_action.t -> bool option = function
  | Route r -> Some r.avoid_holes
  | _ -> None

let route_case name args expected =
  name >:: fun _ ->
  assert_that (decode args)
    (is_ok_and_holds
       (field avoid_holes
          (is_some_and (equal_to ~printer:string_of_bool expected))))

let () =
  run_test_tt_main
    ("route_decode"
    >::: [
           route_case "no avoid_holes: holes avoided" [] true;
           route_case "avoid_holes false: may drop through a hole"
             [ ("avoid_holes", `Bool false) ]
             false;
           route_case "avoid_holes true: holes avoided"
             [ ("avoid_holes", `Bool true) ]
             true;
           ( "avoid_holes not a bool is refused" >:: fun _ ->
             assert_that (decode [ ("avoid_holes", `String "no") ]) is_error );
           ( "the text says a route drops through holes" >:: fun _ ->
             assert_that
               (Result.map Pokemon_action.to_string
                  (decode [ ("avoid_holes", `Bool false) ]))
               (is_ok_and_holds
                  (equal_to ~printer:Fun.id
                     "route to Town (4, 0) dropping through holes")) );
         ])
