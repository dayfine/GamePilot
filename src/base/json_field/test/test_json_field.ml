(* Json_field: typed JSON object readers, their field-path error messages and
   the combinators that chain them, tested on in-memory Yojson.Safe.t values
   (no external mocks or files). *)

open OUnit2
open Matchers
open Json_field

let where = "test.json: "
let parse s = Yojson.Safe.from_string s

let obj s =
  match as_object "test.json" (parse s) with
  | Ok fields -> fields
  | Error message -> assert_failure message

let fails_with message = is_error_and_holds (equal_to message)
let reads value = is_ok_and_holds (equal_to value)

let reader_tests =
  [
    ( "as_object rejects non-object" >:: fun _ ->
      assert_that
        (as_object "root" (parse "42"))
        (fails_with "root is not a JSON object.") );
    ( "int reads integer field" >:: fun _ ->
      assert_that (int ~where "x" (obj {|{"x": 7}|})) (reads 7) );
    ( "int rejects missing field" >:: fun _ ->
      assert_that
        (int ~where "x" (obj {|{}|}))
        (fails_with "test.json: x is missing.") );
    ( "int rejects wrong type" >:: fun _ ->
      assert_that
        (int ~where "x" (obj {|{"x": "7"}|}))
        (fails_with "test.json: x is not an integer.") );
    ( "string reads string field" >:: fun _ ->
      assert_that (string ~where "name" (obj {|{"name": "ok"}|})) (reads "ok")
    );
    ( "string rejects wrong type" >:: fun _ ->
      assert_that
        (string ~where "name" (obj {|{"name": 1}|}))
        (fails_with "test.json: name is not a string.") );
    ( "string_opt returns None when omitted" >:: fun _ ->
      assert_that (string_opt ~where "name" (obj {|{}|})) (reads None) );
    ( "bool_or uses default when omitted" >:: fun _ ->
      assert_that
        (bool_or ~where ~default:true "flag" (obj {|{}|}))
        (reads true) );
    ( "bool_or rejects non-boolean" >:: fun _ ->
      assert_that
        (bool_or ~where ~default:false "flag" (obj {|{"flag": 1}|}))
        (fails_with "test.json: flag is not true or false.") );
    ( "list_opt rejects non-array" >:: fun _ ->
      assert_that
        (list_opt ~where "items" (obj {|{"items": 1}|}))
        (fails_with "test.json: items is not an array.") );
    ( "object_opt rejects non-object" >:: fun _ ->
      assert_that
        (object_opt ~where "args" (obj {|{"args": 1}|}))
        (fails_with "test.json: args is not a JSON object.") );
    ( "entries is empty when omitted" >:: fun _ ->
      assert_that (entries ~where "table" (obj {|{}|})) (reads []) );
    ( "records passes indexed prefix to item reader" >:: fun _ ->
      assert_that
        (records ~where "items" (obj {|{"items": [{"n": 1}, {"n": "bad"}]}|})
           (fun ~where o -> int ~where "n" o))
        (fails_with "test.json: items[1].n is not an integer.") );
    ( "records names an item that is not an object" >:: fun _ ->
      assert_that
        (records ~where "items" (obj {|{"items": [1]}|}) (fun ~where o ->
             int ~where "n" o))
        (fails_with "test.json: items[0] is not a JSON object.") );
    ( "required_records reads each item" >:: fun _ ->
      assert_that
        (required_records ~where "items"
           (obj {|{"items": [{"n": 1}, {"n": 2}]}|}) (fun ~where o ->
             int ~where "n" o))
        (reads [ 1; 2 ]) );
    ( "required_records rejects a missing list" >:: fun _ ->
      assert_that
        (required_records ~where "items" (obj {|{}|}) (fun ~where o ->
             int ~where "n" o))
        (fails_with "test.json: items is missing.") );
    ( "number reads integers and fractions" >:: fun _ ->
      let two = obj {|{"a": 2, "b": -2.5}|} in
      assert_that (number ~where "a" two) (reads 2.);
      assert_that (number ~where "b" two) (reads (-2.5)) );
    ( "number rejects a missing field, a string and no end" >:: fun _ ->
      let three = obj {|{"a": "2", "b": 1e999}|} in
      assert_that (number ~where "a" three)
        (fails_with "test.json: a is not a number.");
      assert_that (number ~where "b" three)
        (fails_with "test.json: b is not a number.");
      assert_that (number ~where "c" three)
        (fails_with "test.json: c is missing.") );
    ( "number_value names the value itself" >:: fun _ ->
      assert_that
        (number_value "at[0]" `Null)
        (fails_with "at[0] is not a number.") );
    ( "strings reads string list" >:: fun _ ->
      assert_that (strings "tags" (parse {|["a","b"]|})) (reads [ "a"; "b" ]) );
    ( "strings rejects non-string element" >:: fun _ ->
      assert_that
        (strings "tags" (parse {|["a", 2]|}))
        (fails_with "tags[1] is not a string.") );
  ]

let pair_of fields =
  let* x = int ~where "x" fields in
  let+ y = int ~where "y" fields in
  (x, y)

let positive i n = if n > 0 then Ok n else error "item %d is %d." i n

let combinator_tests =
  [
    ( "error formats its message" >:: fun _ ->
      assert_that
        (error "%s%s is missing." where "x" : (unit, string) result)
        (fails_with "test.json: x is missing.") );
    ( "let* and let+ chain reads" >:: fun _ ->
      assert_that (pair_of (obj {|{"x": 1, "y": 2}|})) (reads (1, 2)) );
    ( "let* stops at the first failed read" >:: fun _ ->
      assert_that
        (pair_of (obj {|{"x": "a", "y": "b"}|}))
        (fails_with "test.json: x is not an integer.") );
    ( "map_list reads every item in order" >:: fun _ ->
      assert_that
        (map_list (fun n -> positive 0 n) [ 1; 2; 3 ])
        (reads [ 1; 2; 3 ]) );
    ( "map_list reports the first item's error" >:: fun _ ->
      assert_that
        (map_list (fun n -> positive n n) [ 1; -2; -3 ])
        (fails_with "item -2 is -2.") );
    ( "mapi_list gives each item its index" >:: fun _ ->
      assert_that (mapi_list positive [ 4; 0; -1 ]) (fails_with "item 1 is 0.")
    );
    ( "iter_list reports the first item's error" >:: fun _ ->
      assert_that
        (iter_list (fun n -> Result.map ignore (positive n n)) [ 1; -2; -3 ])
        (fails_with "item -2 is -2.") );
    ( "map_option reads a value that is there" >:: fun _ ->
      assert_that (map_option (positive 0) (Some 5)) (reads (Some 5)) );
    ( "map_option is None when there is no value" >:: fun _ ->
      assert_that (map_option (positive 0) None) (reads None) );
  ]

let () = run_test_tt_main ("json_field" >::: reader_tests @ combinator_tests)
