(* A program's run options: KEY=VALUE pairs, checked against the program's
   declaration (frlg.ace's item and withdraw here), looked up and shown. *)

open OUnit2
open Matchers
open Run_options

let ace =
  [
    {
      key = "item";
      value = One_of [ "master-ball"; "luxury-ball" ];
      presence = Required;
      doc = "the item to make";
    };
    {
      key = "withdraw";
      value = Int_range (1, 999);
      presence = Default "1";
      doc = "how many go to the bag";
    };
    { key = "note"; value = Text; presence = Optional; doc = "a note" };
  ]

let pairs_of given =
  List.map (fun p -> Result.get_ok (Run_options.pair p)) given

let check ?(decls = ace) given = Run_options.check decls (pairs_of given)

(* The run's options given [given], for a case that reads them. *)
let checked given =
  match check given with
  | Ok t -> t
  | Error e -> assert_failure ("check refused: " ^ e)

let item value presence = [ { key = "item"; value; presence; doc = "" } ]
let quoted = Printf.sprintf "%S"

let is_pair k v =
  is_ok_and_holds
    (equal_to ~printer:[%show: string * string] ~msg:"the pair" (k, v))

let is_refused e =
  is_error_and_holds (equal_to ~printer:quoted ~msg:"the error" e)

(* Checked and accepted: the run's options, in declaration order. *)
let gives expected =
  is_ok_and_holds
    (field pairs
       (equal_to ~printer:[%show: (string * string) list]
          ~msg:"the run's options" expected))

let () =
  run_test_tt_main
    ("run_options"
    >::: [
           ( "a pair" >:: fun _ ->
             assert_that (pair "item=master-ball")
               (is_pair "item" "master-ball") );
           ( "a value with =" >:: fun _ ->
             assert_that (pair "note=a=b") (is_pair "note" "a=b") );
           ( "an empty value" >:: fun _ ->
             assert_that (pair "note=") (is_pair "note" "") );
           ( "no =" >:: fun _ ->
             assert_that (pair "item")
               (is_refused "--options item: not KEY=VALUE") );
           ( "an empty key" >:: fun _ ->
             assert_that (pair "=1") (is_refused "--options =1: an empty key")
           );
           ( "given, in declaration order" >:: fun _ ->
             assert_that
               (check [ "withdraw=50"; "item=luxury-ball" ])
               (gives [ ("item", "luxury-ball"); ("withdraw", "50") ]) );
           ( "a default filled" >:: fun _ ->
             assert_that
               (check [ "item=master-ball" ])
               (gives [ ("item", "master-ball"); ("withdraw", "1") ]) );
           ( "an optional key given" >:: fun _ ->
             assert_that
               (check [ "item=master-ball"; "note=x" ])
               (gives
                  [ ("item", "master-ball"); ("withdraw", "1"); ("note", "x") ])
           );
           ( "a required key missing" >:: fun _ ->
             assert_that (check [ "withdraw=5" ])
               (is_refused
                  "--options item=master-ball | luxury-ball is required") );
           ( "an unknown key" >:: fun _ ->
             assert_that
               (check [ "item=master-ball"; "colour=red" ])
               (is_refused
                  "--options colour: not an option of this program; it takes \
                   item (master-ball | luxury-ball), withdraw (1 to 999), note \
                   (text)") );
           ( "a program that takes none" >:: fun _ ->
             assert_that
               (check ~decls:[] [ "item=master-ball" ])
               (is_refused "--options item: this program takes no options") );
           ( "none given to one that takes none" >:: fun _ ->
             assert_that (check ~decls:[] []) (gives []) );
           ( "a word not listed" >:: fun _ ->
             assert_that
               (check [ "item=great-ball" ])
               (is_refused
                  "--options item=great-ball: item is master-ball | luxury-ball")
           );
           ( "a number out of range" >:: fun _ ->
             assert_that
               (check [ "item=master-ball"; "withdraw=1000" ])
               (is_refused "--options withdraw=1000: withdraw is 1 to 999") );
           ( "not a number" >:: fun _ ->
             assert_that
               (check [ "item=master-ball"; "withdraw=ten" ])
               (is_refused "--options withdraw=ten: withdraw is 1 to 999") );
           ( "a number written oddly" >:: fun _ ->
             assert_that
               (check [ "item=master-ball"; "withdraw=050" ])
               (is_refused "--options withdraw=050: withdraw is 1 to 999") );
           ( "empty text" >:: fun _ ->
             assert_that
               (check [ "item=master-ball"; "note=" ])
               (is_refused "--options note=: note is text") );
           ( "a key given twice" >:: fun _ ->
             assert_that
               (check [ "item=master-ball"; "item=luxury-ball" ])
               (is_refused "--options item is given twice") );
           ( "to_text: given, default and optional" >:: fun _ ->
             assert_that
               (to_text (checked [ "item=master-ball"; "note=x" ]))
               (equal_to ~printer:quoted ~msg:"the text"
                  "item=master-ball withdraw=1 note=x") );
           ( "to_text: none" >:: fun _ ->
             assert_that
               (Result.map to_text (check ~decls:[] []))
               (is_ok_and_holds (equal_to ~printer:quoted ~msg:"the text" ""))
           );
           ( "find" >:: fun _ ->
             assert_that
               (find (checked [ "item=master-ball" ]) "item")
               (is_some_and
                  (equal_to ~printer:quoted ~msg:"the value" "master-ball")) );
           ( "find an optional key not given" >:: fun _ ->
             assert_that (find (checked [ "item=master-ball" ]) "note") is_none
           );
           ( "int" >:: fun _ ->
             assert_that
               (int (checked [ "item=master-ball"; "withdraw=50" ]) "withdraw")
               (is_some_and
                  (equal_to ~printer:string_of_int ~msg:"the number" 50)) );
           ( "describe a required key" >:: fun _ ->
             assert_that
               (describe (List.hd ace))
               (equal_to ~printer:quoted ~msg:"the line"
                  "item=master-ball | luxury-ball (required): the item to make")
           );
           ( "describe a default" >:: fun _ ->
             assert_that
               (describe (List.nth ace 1))
               (equal_to ~printer:quoted ~msg:"the line"
                  "withdraw=1 to 999 (default 1): how many go to the bag") );
           ( "a sound declaration" >:: fun _ ->
             assert_that (check_declaration ace) is_ok );
           ( "a key twice" >:: fun _ ->
             assert_that
               (check_declaration (ace @ ace))
               (is_refused "option item: declared twice") );
           ( "a key in capitals" >:: fun _ ->
             assert_that
               (check_declaration [ { (List.hd ace) with key = "Item" } ])
               (is_refused "option Item: a key is lower case, digits, - and _")
           );
           ( "no word to choose" >:: fun _ ->
             assert_that
               (check_declaration (item (One_of []) Required))
               (is_refused "option item: no value to choose") );
           ( "an empty range" >:: fun _ ->
             assert_that
               (check_declaration (item (Int_range (5, 1)) Required))
               (is_refused "option item: an empty range") );
           ( "a default not taken" >:: fun _ ->
             assert_that
               (check_declaration (item (Int_range (1, 9)) (Default "10")))
               (is_refused "option item: the default 10 is not 1 to 9") );
         ])
