(* What species 0x0351's name overwrites, computed from pret's pokefirered
   (ce6406d) rather than read from a game: src/data.c ends with gSpeciesNames
   and gMoveNames, and src/battle_bg.c's constants are linked next in both ld
   scripts: ld_script_rev10.ld (the Switch release) and ld_script.ld (the
   earlier ones), each for FireRed and LeafGreen. Neither C file has a version
   branch, so the numbers are every release's. The design doc's mGBA figures
   (FireRed 1.1, docs/design/frlg/FRLG-ACE-Execution.md) are the check: a name
   of 157 bytes that sets [monPlaceChangeFunc] to 0x02070602. *)

open OUnit2
open Matchers

let species = 0x0351

(* include/constants: NUM_SPECIES names of 11 bytes, MOVES_COUNT of 13. *)
let species_names = 412
let species_name_bytes = 11
let move_names = 355
let move_name_bytes = 13

(* battle_bg.c's constants before the window templates: 2 unused bytes and 2 of
   padding, then the OAM, affine and background tables. *)
let before_templates = 148

(* sStandardBattleWindowTemplates: bg, tilemapLeft, tilemapTop, width, height,
   paletteNum, baseBlock (16 bits), in the B_WIN enum's order.
   DUMMY_WIN_TEMPLATE, whose bg is 0xFF, ends it, and ends the name. *)
let templates =
  [
    (0, 1, 15, 28, 4, 0, 0x090);
    (0, 1, 35, 14, 4, 0, 0x1c0);
    (0, 17, 35, 12, 4, 5, 0x190);
    (0, 2, 55, 8, 2, 5, 0x300);
    (0, 11, 55, 8, 2, 5, 0x310);
    (0, 2, 57, 8, 2, 5, 0x320);
    (0, 11, 57, 8, 2, 5, 0x330);
    (0, 21, 55, 3, 2, 5, 0x290);
    (0, 21, 57, 8, 2, 5, 0x296);
    (0, 24, 55, 5, 2, 5, 0x2a6);
    (0, 25, 57, 0, 0, 5, 0x2b0);
    (0, 21, 55, 8, 4, 5, 0x2b0);
    (1, 19, 8, 10, 11, 5, 0x100);
    (2, 18, 0, 12, 3, 6, 0x16e);
    (0, 25, 9, 4, 4, 5, 0x100);
    (1, 2, 3, 7, 2, 5, 0x020);
    (2, 2, 3, 7, 2, 5, 0x040);
    (1, 2, 2, 7, 2, 5, 0x020);
    (2, 2, 2, 7, 2, 5, 0x040);
    (1, 2, 6, 7, 2, 5, 0x060);
    (2, 2, 6, 7, 2, 5, 0x080);
    (0, 11, 2, 8, 2, 0, 0x0a0);
    (0, 4, 2, 8, 2, 0, 0x0a0);
    (0, 19, 2, 8, 2, 0, 0x0b0);
    (0, 2, 15, 26, 4, 7, 0x090);
  ]

let template_bytes (bg, left, top, width, height, palette, block) =
  [ bg; left; top; width; height; palette; block land 0xff; block lsr 8 ]

let align4 n = (n + 3) / 4 * 4

(* Where the name starts in battle_bg.c's constants. *)
let name_start =
  (species * species_name_bytes)
  - align4
      ((species_names * species_name_bytes) + (move_names * move_name_bytes))

let name =
  let rec to_end = function
    | [] | 0xff :: _ -> []
    | b :: rest -> b :: to_end rest
  in
  List.concat_map template_bytes templates @ [ 0xff ]
  |> List.filteri (fun i _ -> i >= name_start - before_templates)
  |> to_end

(* struct PokemonStorageSystemData: displayMonTexts is 4 texts of 36 bytes, then
   3 bytes of padding, then monPlaceChangeFunc. The name goes into the second
   text after a slash ([displayMonSpeciesNameText]). *)
let text_bytes = 36
let padding = 3
let slash = 1
let func_byte = (3 * text_bytes) + padding - slash

let word_at i =
  List.fold_right
    (fun k word -> (word lsl 8) lor List.nth name (i + k))
    [ 0; 1; 2; 3 ] 0

let int_equal = equal_to ~printer:(Printf.sprintf "0x%x")

let suite =
  "ace name jump"
  >::: [
         ( "the name starts inside the window templates" >:: fun _ ->
           assert_that
             (name_start >= before_templates)
             (equal_to ~printer:string_of_bool true) );
         ( "the name runs on for 157 bytes" >:: fun _ ->
           assert_that (List.length name) (equal_to ~printer:string_of_int 157)
         );
         ( "the word over monPlaceChangeFunc is the jump into Box 13"
         >:: fun _ -> assert_that (word_at func_byte) (int_equal 0x02070602) );
       ]

let () = run_test_tt_main suite
