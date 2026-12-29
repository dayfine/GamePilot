(* Expected_words.find on what an OCR reader gives for Chinese and English
   words: exact, with a wrong character, with extras, and not there. *)

let case name input expectation = { Table_test.name; input; expectation }
let same words = List.map (fun w -> (w, w)) words
let names = same [ "芬恩"; "歐爾貝克"; "畢烏斯"; "Kosmos" ]
let items = same [ "plum"; "Large plum" ]

let found words text () =
  Option.value (Expected_words.find words text) ~default:"-"

let cases =
  [
    case "the word itself" (found names "歐爾貝克") "歐爾貝克";
    case "one character of four misread" (found names "歐爾具克") "歐爾貝克";
    case "one character of four missed" (found names "歐貝克") "歐爾貝克";
    case "a piece of the picture beside it" (found names "芬恩带") "芬恩";
    case "one of two misread is too much" (found names "芬思") "-";
    case "case and spaces do not count" (found names "kos MOS") "Kosmos";
    case "nothing read" (found names "") "-";
    case "another word" (found names "TURN 1") "-";
    case "the longer of two words both there" (found items "Large plum")
      "Large plum";
    case "the shorter when only it is there" (found items "a plum") "plum";
    case "two equally near words" (found (same [ "cat"; "car" ]) "cab") "-";
    case "two words for one thing"
      (found [ ("cat", "pet"); ("car", "pet") ] "cab")
      "pet";
    case "an empty word is never there" (found [ ("", "empty") ] "text") "-";
  ]

let () = Table_test.run "expected_words" cases
