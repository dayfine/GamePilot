(* Expected_words.find on what an OCR reader gives for Chinese and English
   words: exact, with a wrong character, with extras, and not there. *)

open OUnit2
open Matchers

let same words = List.map (fun w -> (w, w)) words
let names = same [ "芬恩"; "歐爾貝克"; "畢烏斯"; "Kosmos" ]
let items = same [ "plum"; "Large plum" ]

let case name words text expected =
  name >:: fun _ ->
  assert_that (Expected_words.find words text) (equal_to expected)

let cases =
  [
    case "the word itself" names "歐爾貝克" (Some "歐爾貝克");
    case "one character of four misread" names "歐爾具克" (Some "歐爾貝克");
    case "one character of four missed" names "歐貝克" (Some "歐爾貝克");
    case "a piece of the picture beside it" names "芬恩带" (Some "芬恩");
    case "one of two misread is too much" names "芬思" None;
    case "case and spaces do not count" names "kos MOS" (Some "Kosmos");
    case "nothing read" names "" None;
    case "another word" names "TURN 1" None;
    case "the longer of two words both there" items "Large plum"
      (Some "Large plum");
    case "the shorter when only it is there" items "a plum" (Some "plum");
    case "two equally near words" (same [ "cat"; "car" ]) "cab" None;
    case "two words for one thing"
      [ ("cat", "pet"); ("car", "pet") ]
      "cab" (Some "pet");
    case "an empty word is never there" [ ("", "empty") ] "text" None;
  ]

let () = run_test_tt_main ("expected_words" >::: cases)
