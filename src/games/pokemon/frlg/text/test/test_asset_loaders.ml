(* Regression tests for plain-text asset loaders: CRLF stripping across all
   loaders and Result errors on malformed input or missing files. No fakes are
   needed; parsers run on inline text and load runs on a missing path. *)

open OUnit2
open Matchers
open Frlg_text

let pair_printer (a, b) = Printf.sprintf "(%S, %S)" a b
let int_pair_printer (a, b) = Printf.sprintf "(%d, %d)" a b

let crlf_cases =
  [
    ( "glyph_table strips CR" >:: fun _ ->
      let t =
        Result.get_ok (Glyph_table.of_string "# hdr\r\nbb 2 0041 .#/s.\r\n")
      in
      let g =
        Option.map
          (fun (g : Glyph_table.glyph) -> (g.width, Array.length g.rows))
          (Glyph_table.find t (Uchar.of_char 'A'))
      in
      assert_that g (is_some_and (equal_to ~printer:int_pair_printer (2, 2))) );
    ( "item_names strips CR" >:: fun _ ->
      let items =
        Item_names.of_string "# hdr\r\nitems POTION\r\nkey_items TOWN MAP\r\n"
        |> Result.map (fun t -> Item_names.in_pocket t Items)
      in
      assert_that items
        (is_ok_and_holds (elements_are [ equal_to ~printer:Fun.id "POTION" ]))
    );
    ( "species_names strips CR" >:: fun _ ->
      assert_that
        (Species_names.of_string "# hdr\r\nmr-mime MR. MIME\r\n")
        (elements_are
           [ equal_to ~printer:pair_printer ("mr-mime", "MR. MIME") ]) );
    ( "move_names strips CR" >:: fun _ ->
      let moves = Move_names.of_string "# hdr\r\nkarate-chop KARATE CHOP\r\n" in
      assert_that
        (Move_names.name moves "karate-chop")
        (is_some_and (equal_to ~printer:Fun.id "KARATE CHOP")) );
    ( "tm_moves strips CR" >:: fun _ ->
      assert_that
        (Tm_moves.names (Tm_moves.of_string "TM01 FOCUS PUNCH\r\nHM01 CUT\r\n"))
        (elements_are
           [
             equal_to ~printer:Fun.id "FOCUS PUNCH";
             equal_to ~printer:Fun.id "CUT";
           ]) );
    ( "easy_chat_words strips CR" >:: fun _ ->
      let words =
        Easy_chat_words.of_string "# hdr\r\n0 always STATUS|HP|ATTACK\r\n"
        |> Result.map (fun t ->
               Option.map
                 (fun (g : Easy_chat_words.group) -> g.words)
                 (Easy_chat_words.group t "STATUS"))
      in
      assert_that words
        (is_ok_and_holds
           (is_some_and
              (elements_are
                 [
                   equal_to ~printer:Fun.id "HP";
                   equal_to ~printer:Fun.id "ATTACK";
                 ]))) );
  ]

let error_cases =
  [
    ( "glyph_table rejects malformed lines as Error" >:: fun _ ->
      List.iter
        (fun s -> assert_that (Glyph_table.of_string s) is_error)
        [
          "bb 2 0041 .X/s.\n";
          "bb 2 0041 .\n";
          "bb 1 0041 .\nbc 1 0042 ./.\n";
          "bb -1 0041 .\n";
          "bb 1 zzzz .\n";
        ] );
    ( "item_names rejects unknown pocket and missing space" >:: fun _ ->
      assert_that (Item_names.of_string "bogus POTION\n") is_error;
      assert_that (Item_names.of_string "nospace\n") is_error );
    ( "loaders return Error on missing file" >:: fun _ ->
      let missing = "/nonexistent/frlg_text_asset.txt" in
      assert_that (Glyph_table.load missing) is_error;
      assert_that (Item_names.load missing) is_error;
      assert_that (Species_names.load missing) is_error;
      assert_that (Move_names.load missing) is_error;
      assert_that (Tm_moves.load missing) is_error;
      assert_that (Easy_chat_words.load missing) is_error );
  ]

let () =
  run_test_tt_main ("frlg_text_asset_loaders" >::: crlf_cases @ error_cases)
