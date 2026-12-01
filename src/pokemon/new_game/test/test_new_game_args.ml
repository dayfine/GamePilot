(* New_game_args: a new game's choices read from a plan event's args and from a
   run's options, over a language list of two tags. *)

open OUnit2
open Matchers
module Args = Pokemon_new_game.New_game_args

type language = En | Fr [@@deriving show]

type 'language args_of = 'language Args.t = {
  language : 'language option;
  look : int option;
  name : string option;
}
[@@deriving show]

type args = language args_of [@@deriving show]

let of_tag = function "en" -> Some En | "fr" -> Some Fr | _ -> None
let language tag = Option.to_result (of_tag tag) ~none:("not a language: " ^ tag)
let is_args = equal_to ~printer:[%show: (args, string) result]
let of_args = Args.of_args ~language

let test_args _ =
  assert_that
    (of_args
       [ ("language", `String "fr"); ("look", `Int 5); ("name", `String "Ana") ])
    (is_args (Ok { language = Some Fr; look = Some 5; name = Some "Ana" }))

let test_no_args _ = assert_that (of_args []) (is_args (Ok Args.none))

let test_last_wins _ =
  assert_that
    (of_args [ ("look", `Int 2); ("look", `Int 3) ])
    (is_args (Ok { Args.none with look = Some 3 }))

let test_unknown_key _ =
  assert_that
    (of_args [ ("hat", `String "red") ])
    (is_args
       (Error
          "hat: the args are language (a tag), look (a whole number) and name \
           (a string)"))

let test_bad_language _ =
  assert_that
    (of_args [ ("language", `String "xx"); ("look", `String "1") ])
    (is_args (Error "not a language: xx"))

let decls =
  Args.decls ~tags:[ "en"; "fr" ] ~looks:8
    { language_doc = "l"; look_doc = "k"; name_doc = "n" }

let options pairs =
  Result.bind (Run_options.check decls pairs) (Args.of_run_options ~of_tag)

let test_options _ =
  assert_that
    (options [ ("language", "en"); ("name", "Bo") ])
    (is_args (Ok { language = Some En; look = None; name = Some "Bo" }))

let test_options_given _ =
  assert_that
    (Result.map Args.given (options []))
    (equal_to ~printer:[%show: (bool, string) result] (Ok false))

let test_look_range _ =
  assert_that (Result.is_error (options [ ("look", "9") ])) (equal_to true)

let () =
  run_test_tt_main
    ("new_game_args"
    >::: [
           "args: each choice" >:: test_args;
           "args: none" >:: test_no_args;
           "args: a key twice, the last" >:: test_last_wins;
           "args: an unknown key" >:: test_unknown_key;
           "args: the first error, the language's" >:: test_bad_language;
           "options: read" >:: test_options;
           "options: none given" >:: test_options_given;
           "options: the look is 1 to looks" >:: test_look_range;
         ])
