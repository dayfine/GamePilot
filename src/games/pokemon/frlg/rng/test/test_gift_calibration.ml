(* Unit tests for the gift dialogs' in-game offsets in
   Switch_rng_calibration: a gift dialog that has learned none starts from the
   prize counter's ([gift]) offset and CSF, its own offset is stored under its
   own key, and other press sequences do not fall back. *)

open OUnit2
open Matchers
open Frlg_rng
module C = Switch_rng_calibration

let offset = equal_to ~printer:string_of_int

let prize_learned =
  C.with_csf_offset (C.with_ingame_offset C.empty_entry Gift (-2)) Gift 0.5

let tests =
  [
    ( "a dialog that has learned none starts from the prize's offset"
    >:: fun _ ->
      assert_that (C.ingame_offset prize_learned Gift_dojo) (offset (-2)) );
    ( "a dialog that has learned none starts from the prize's CSF" >:: fun _ ->
      assert_that (C.csf_offset prize_learned Gift_lapras) (equal_to (Some 0.5))
    );
    ( "a dialog's own offset is kept apart from the prize's" >:: fun _ ->
      let learned = C.with_ingame_offset prize_learned Gift_fossil 7 in
      assert_that
        (C.ingame_offset learned Gift_fossil, C.ingame_offset learned Gift)
        (equal_to (7, -2)) );
    ( "a dialog's offset is stored under its own key" >:: fun _ ->
      let json =
        Yojson.Safe.from_string
          {|{"version": 2, "consoles": {"b": {"boot_offset_ms": 0,
             "seed_shift": 0, "ingame_offsets": {"gift": -2,
             "gift_fossil": 5}, "updated_at": ""}}}|}
      in
      assert_that
        (Result.map
           (fun store ->
             Option.map
               (fun e -> C.ingame_offset e Gift_fossil)
               (C.find store ~console_id:"b"))
           (C.of_json json))
        (is_ok_and_holds (equal_to (Some 5))) );
    ( "a non-gift sequence does not start from the prize's" >:: fun _ ->
      assert_that (C.ingame_offset prize_learned Static_talk) (offset 0) );
  ]

let () = run_test_tt_main ("gift_calibration" >::: tests)
