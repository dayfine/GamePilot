(* Pokemon_action_decode's route: [avoid_holes] is true unless the args say
   false, so only a route that means to drop through a hole may; a plan of a
   game whose walk does not honour an optional arg may not set it. No fakes:
   decoding is pure. *)

open OUnit2
open Matchers
open Pokemon_rules

let target : Yojson.Safe.t =
  `Assoc
    [ ("map", `String "Town"); ("tiles", `List [ `List [ `Int 4; `Int 0 ] ]) ]

let decode_in game args =
  match Pokemon_plan_format.action_of_plan ~game "route" with
  | Some decode -> decode ~where:"args." (("target", target) :: args)
  | None -> Error "no route decoder"

let decode = decode_in "frlg"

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
           ( "count_tiles: false unless set" >:: fun _ ->
             assert_that
               (List.map
                  (fun args ->
                    Result.map
                      (function
                        | Pokemon_action.Route r -> r.count_tiles | _ -> false)
                      (decode args))
                  [ []; [ ("count_tiles", `Bool true) ] ])
               (equal_to [ Ok false; Ok true ]) );
           ( "a BDSP plan may not count tiles" >:: fun _ ->
             assert_that
               (decode_in "bdsp" [ ("count_tiles", `Bool true) ])
               is_error );
           ( "avoid_holes not a bool is refused" >:: fun _ ->
             assert_that (decode [ ("avoid_holes", `String "no") ]) is_error );
           ( "the text says a route drops through holes" >:: fun _ ->
             assert_that
               (Result.map Pokemon_action.to_string
                  (decode [ ("avoid_holes", `Bool false) ]))
               (is_ok_and_holds
                  (equal_to ~printer:Fun.id
                     "route to Town (4, 0) dropping through holes")) );
           ( "a BDSP plan may drop through a hole" >:: fun _ ->
             assert_that
               (decode_in "bdsp" [ ("avoid_holes", `Bool false) ])
               (is_ok_and_holds
                  (field avoid_holes
                     (is_some_and (equal_to ~printer:string_of_bool false)))) );
           ( "a PLZA plan may not set avoid_holes" >:: fun _ ->
             assert_that
               (decode_in "plza" [ ("avoid_holes", `Bool true) ])
               (is_error_and_holds
                  (equal_to ~printer:Fun.id
                     "args.avoid_holes is not valid in a plza plan: only frlg \
                      and bdsp plans take it.")) );
           ( "a PLZA plan without the optional args takes the defaults"
           >:: fun _ ->
             assert_that (decode_in "plza" [])
               (is_ok_and_holds
                  (field avoid_holes
                     (is_some_and (equal_to ~printer:string_of_bool true)))) );
           ( "a BDSP plan may not fight trainers or wild Pokémon" >:: fun _ ->
             assert_that
               (List.map
                  (fun arg -> decode_in "bdsp" [ (arg, `Bool true) ])
                  [ "fight_trainers"; "fight_wild" ])
               (each is_error) );
         ])
