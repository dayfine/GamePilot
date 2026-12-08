(* New_game_choices: shared validation (UTF-8 character count, look range, name
   rules), option/arg overlaying, and log formatting over a two-language test
   type (no fakes needed; pure functions). *)

open OUnit2
open Matchers
module Choices = Pokemon_new_game.New_game_choices
module Args = Pokemon_new_game.New_game_args

type language = En | Fr [@@deriving show]

type 'language choices_of = 'language Choices.t = {
  language : 'language;
  look : int;
  name : string;
}
[@@deriving show]

type choices = language choices_of [@@deriving show]

let of_tag = function "en" -> Some En | "fr" -> Some Fr | _ -> None
let to_tag = function En -> "en" | Fr -> "fr"
let language tag = Option.to_result (of_tag tag) ~none:("not a language: " ^ tag)
let default : choices = { language = En; look = 1; name = "Kosmos" }
let is_opt = equal_to ~printer:[%show: string option]
let is_res = equal_to ~printer:[%show: (choices, string) result]
let is_choices = equal_to ~printer:show_choices

let hangul_6 =
  "\xec\xbd\x94\xec\x8a\xa4\xeb\xaa\xa8\xec\x8a\xa4\xec\xbd\x94\xec\x8a\xa4"

let test_utf8_length _ =
  assert_that (Choices.utf8_length "") (equal_to ~printer:string_of_int 0);
  assert_that (Choices.utf8_length "Kosmos") (equal_to ~printer:string_of_int 6);
  assert_that
    (Choices.utf8_length "Jos\xc3\xa9")
    (equal_to ~printer:string_of_int 4);
  assert_that (Choices.utf8_length hangul_6) (equal_to ~printer:string_of_int 6)

let test_look_problem _ =
  assert_that (Choices.look_problem ~looks:8 1) (is_opt None);
  assert_that (Choices.look_problem ~looks:8 8) (is_opt None);
  assert_that
    (Choices.look_problem ~looks:8 0)
    (is_opt (Some "look 0 is not 1 to 8"));
  assert_that
    (Choices.look_problem ~looks:8 9)
    (is_opt (Some "look 9 is not 1 to 8"))

let test_name_problem _ =
  assert_that (Choices.name_problem ~limit:12 "Kosmos") (is_opt None);
  assert_that (Choices.name_problem ~limit:6 "Kosmos") (is_opt None);
  assert_that
    (Choices.name_problem ~limit:12 "")
    (is_opt (Some "the name is empty"));
  assert_that
    (Choices.name_problem ~limit:12 "a#")
    (is_opt (Some "the keyboard's first page has no key for \"#\""));
  assert_that
    (Choices.name_problem ~limit:12 "Abcdefghijklm")
    (is_opt (Some "the name \"Abcdefghijklm\" has 13 characters, over 12"));
  assert_that
    (Choices.name_problem ~limit:6 "Kosmoss")
    (is_opt (Some "the name \"Kosmoss\" has 7 characters, over 6"))

let test_over _ =
  assert_that (Choices.over Args.none default) (is_choices default);
  assert_that
    (Choices.over
       { language = Some Fr; look = None; name = Some "Ana" }
       default)
    (is_choices { language = Fr; look = 1; name = "Ana" })

let decls =
  Args.decls ~tags:[ "en"; "fr" ] ~looks:8
    { language_doc = "l"; look_doc = "k"; name_doc = "n" }

let test_over_options _ =
  let opts =
    match Run_options.check decls [ ("language", "fr"); ("look", "5") ] with
    | Ok o -> o
    | Error e -> failwith e
  in
  assert_that
    (Choices.over_options ~of_tag opts default)
    (is_res (Ok { language = Fr; look = 5; name = "Kosmos" }))

let test_of_args _ =
  assert_that
    (Choices.of_args ~language ~default
       [ ("look", `Int 3); ("name", `String "Bo") ])
    (is_res (Ok { language = En; look = 3; name = "Bo" }));
  assert_that
    (Choices.of_args ~language ~default [ ("hat", `String "red") ])
    (is_res
       (Error
          "hat: the args are language (a tag), look (a whole number) and name \
           (a string)"))

let test_describe _ =
  assert_that
    (Choices.describe ~tag:to_tag default)
    (equal_to ~printer:Fun.id "en, look 1, \"Kosmos\"");
  assert_that
    (Choices.describe ~tag:to_tag { language = Fr; look = 5; name = "Ana" })
    (equal_to ~printer:Fun.id "fr, look 5, \"Ana\"")

let () =
  run_test_tt_main
    ("new_game_choices"
    >::: [
           "utf8_length" >:: test_utf8_length;
           "look_problem" >:: test_look_problem;
           "name_problem" >:: test_name_problem;
           "over" >:: test_over;
           "over_options" >:: test_over_options;
           "of_args" >:: test_of_args;
           "describe" >:: test_describe;
         ])
