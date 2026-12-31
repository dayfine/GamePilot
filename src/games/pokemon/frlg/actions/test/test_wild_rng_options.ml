(* Wild_rng_plan option validation: malformed or out-of-range numeric and enum
   --options return descriptive errors instead of falling back to plan args or
   defaults; valid options still override plan args and defaults. No fakes are
   needed: all tests run directly on pure plan decoding. *)

open OUnit2
open Matchers
open Frlg_actions

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let options_of pairs =
  List.fold_left (fun o (k, v) -> Run_options.set o k v) Run_options.none pairs

let text = equal_to ~printer:Fun.id
let int = equal_to ~printer:string_of_int

let ekans_no_ids =
  {|{"species": "ekans", "location": "route_10", "frame_model": "mgba"}|}

let ekans_with_ids =
  {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
     "attempts": 5, "frame_model": "mgba"}|}

let decode ?options ?fallback json =
  Wild_rng_plan.decode ?options ?fallback (obj json)
  |> Result.map_error Pokemon_engine.Failure.cause_to_string

let numeric_option_tests =
  [
    ( "out-of-range low --options attempts is refused, not fallen back"
    >:: fun _ ->
      let options = options_of [ ("attempts", "0") ] in
      assert_that
        (decode ~options ekans_with_ids)
        (is_error_and_holds
           (text "bad_args: wild_rng: attempts is 0, not 1..99")) );
    ( "out-of-range high --options attempts is refused, not fallen back"
    >:: fun _ ->
      let options = options_of [ ("attempts", "100") ] in
      assert_that
        (decode ~options ekans_with_ids)
        (is_error_and_holds
           (text "bad_args: wild_rng: attempts is 100, not 1..99")) );
    ( "non-integer --options attempts is refused, not fallen back" >:: fun _ ->
      let options = options_of [ ("attempts", "abc") ] in
      assert_that
        (decode ~options ekans_with_ids)
        (is_error_and_holds
           (text "bad_args: wild_rng: attempts is \"abc\", not an integer")) );
    ( "valid --options attempts overrides plan attempts" >:: fun _ ->
      let options = options_of [ ("attempts", "12") ] in
      assert_that
        (Result.map
           (fun (p : Wild_rng_plan.t) -> p.capture.max_encounters)
           (decode ~options ekans_with_ids))
        (is_ok_and_holds (int 12)) );
    ( "out-of-range --options tid is refused, not fallen back" >:: fun _ ->
      let options = options_of [ ("tid", "70000"); ("sid", "1") ] in
      assert_that
        (decode ~options ekans_with_ids)
        (is_error_and_holds
           (text "bad_args: wild_rng: tid is 70000, not 0..65535")) );
    ( "negative --options tid is refused, not fallen back" >:: fun _ ->
      let options = options_of [ ("tid", "-1"); ("sid", "1") ] in
      assert_that
        (decode ~options ekans_no_ids)
        (is_error_and_holds
           (text "bad_args: wild_rng: tid is -1, not 0..65535")) );
    ( "non-integer --options sid is refused, not fallen back to plan"
    >:: fun _ ->
      let options = options_of [ ("tid", "1"); ("sid", "bad") ] in
      assert_that
        (decode ~options ekans_with_ids)
        (is_error_and_holds
           (text "bad_args: wild_rng: sid is \"bad\", not an integer")) );
    ( "out-of-range fallback tid is refused" >:: fun _ ->
      assert_that
        (decode ~fallback:{ tid = Some 70000; sid = Some 1 } ekans_no_ids)
        (is_error_and_holds
           (text "bad_args: wild_rng: tid is 70000, not 0..65535")) );
    ( "valid --options tid and sid override plan and fallback" >:: fun _ ->
      let options = options_of [ ("tid", "42"); ("sid", "99") ] in
      let ids =
        Result.map
          (fun (p : Wild_rng_plan.t) -> (p.tid, p.sid))
          (decode ~options
             ~fallback:{ tid = Some 10; sid = Some 20 }
             ekans_with_ids)
      in
      assert_that ids
        (is_ok_and_holds
           (equal_to
              ~printer:(fun (t, s) -> Printf.sprintf "(%d, %d)" t s)
              (42, 99))) );
  ]

let enum_option_tests =
  [
    ( "malformed --options catch_mode is refused, not fallen back to plan"
    >:: fun _ ->
      let options = options_of [ ("catch_mode", "master_only") ] in
      assert_that
        (decode ~options
           {|{"species": "ekans", "location": "route_10", "tid": 1, "sid": 2,
              "catch_mode": "phase1", "frame_model": "mgba"}|})
        (is_error_and_holds
           (text
              "bad_args: wild_rng: catch_mode is master_only, not throw_only, \
               phase1, phase2, or spore_ball")) );
    ( "malformed --options version is refused" >:: fun _ ->
      let options = options_of [ ("version", "emerald") ] in
      assert_that
        (decode ~options ekans_with_ids)
        (is_error_and_holds
           (text
              "bad_args: wild_rng: version is emerald, not firered or leafgreen"))
    );
    ( "malformed --options game is refused when plan omits version" >:: fun _ ->
      let options = options_of [ ("game", "emerald") ] in
      assert_that
        (decode ~options ekans_with_ids)
        (is_error_and_holds
           (text
              "bad_args: wild_rng: version is emerald, not firered or leafgreen"))
    );
    ( "valid --options game=leafgreen succeeds" >:: fun _ ->
      let options = options_of [ ("game", "leafgreen") ] in
      assert_that
        (Result.map
           (fun (p : Wild_rng_plan.t) -> p.version)
           (decode ~options ekans_with_ids))
        (is_ok_and_holds (text "leafgreen")) );
  ]

let option_or_int_tests =
  [
    ( "option_or_int prefers valid option over plan and default" >:: fun _ ->
      let options = options_of [ ("n", "7") ] in
      assert_that
        (Wild_rng_plan.option_or_int ~where:"test: " ~options ~default:3 ~low:1
           ~high:10 "n"
           [ ("n", `Int 5) ])
        (is_ok_and_holds (int 7)) );
    ( "option_or_int falls back to plan when option is absent" >:: fun _ ->
      assert_that
        (Wild_rng_plan.option_or_int ~where:"test: " ~options:Run_options.none
           ~default:3 ~low:1 ~high:10 "n"
           [ ("n", `Int 5) ])
        (is_ok_and_holds (int 5)) );
    ( "option_or_int falls back to default when option and plan are absent"
    >:: fun _ ->
      assert_that
        (Wild_rng_plan.option_or_int ~where:"test: " ~options:Run_options.none
           ~default:3 ~low:1 ~high:10 "n" [])
        (is_ok_and_holds (int 3)) );
    ( "option_or_int rejects non-integer option instead of falling back"
    >:: fun _ ->
      let options = options_of [ ("n", "nope") ] in
      assert_that
        (Wild_rng_plan.option_or_int ~where:"test: " ~options ~default:3 ~low:1
           ~high:10 "n"
           [ ("n", `Int 5) ])
        (is_error_and_holds (text "test: n is \"nope\", not an integer")) );
    ( "option_or_int rejects out-of-range option instead of falling back"
    >:: fun _ ->
      let options = options_of [ ("n", "11") ] in
      assert_that
        (Wild_rng_plan.option_or_int ~where:"test: " ~options ~default:3 ~low:1
           ~high:10 "n"
           [ ("n", `Int 5) ])
        (is_error_and_holds (text "test: n is 11, not 1..10")) );
  ]

let () =
  run_test_tt_main
    ("wild_rng_options"
    >::: numeric_option_tests @ enum_option_tests @ option_or_int_tests)
