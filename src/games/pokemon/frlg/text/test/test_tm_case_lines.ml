(* Tm_case_lines on the mGBA TM case frames of the text fixtures: each row
   read on both lines at once, as the teach action reads it, from the
   tm_case and hm_case probes of the same image. *)

open OUnit2
open Matchers
open Frlg_text

let moves =
  match Repo_io.Repo_files.locate Data_files.tm_hm_moves_eng with
  | Some path -> Tm_moves.load path
  | None -> failwith "TM moves not found"

let frames =
  List.concat_map
    (fun screen ->
      Image_probe_fixtures.read_image_probes
        ("fixtures/" ^ screen ^ ".probes.jsonl"))
    [ "tm_case"; "hm_case" ]

let frame image : Effects.measurements =
  let probes =
    List.concat_map (fun (i, p) -> if i = image then p else []) frames
  in
  { seq = 0; t_ms = 0.; probes }

let pick image row =
  Tm_case_lines.pick moves row (frame ("mgba/tm-case/" ^ image ^ ".png"))

let text = equal_to ~printer:Fun.id
let number = equal_to ~printer:string_of_int

(* One row of one frame: the move it shows, or no row (CLOSE, the bag). *)
let shows image row move =
  Printf.sprintf "%s row %d: %s" image row move >:: fun _ ->
  assert_that (pick image row) (is_some_and (text move))

let no_row image row =
  Printf.sprintf "%s row %d: no row" image row >:: fun _ ->
  assert_that (pick image row) is_none

let rows =
  [
    shows "01-top-hms" 0 "CUT";
    shows "01-top-hms" 3 "STRENGTH";
    shows "01-top-hms" 4 "CALM MIND";
    shows "02-hm-menu" 2 "SURF";
    shows "03-hms-and-tms" 1 "STRENGTH";
    shows "03-hms-and-tms" 2 "CALM MIND";
    shows "04-tms" 0 "TOXIC";
    shows "04-tms" 4 "FIRE BLAST";
    shows "05-close" 3 "ROCK TOMB";
    no_row "05-close" 4;
    no_row "07-bag-key-items" 0;
    no_row "07-bag-key-items" 1;
    no_row "08-bag-items" 0;
  ]

let row_lines = Tm_case_lines.lines moves 2
let tm_line, tm_names = List.nth row_lines 0
let hm_line, hm_names = List.nth row_lines 1

let lines =
  [
    ( "the TM line is the TM case row" >:: fun _ ->
      assert_that tm_line.left (number (Text_lines.tm_case_row 2).left) );
    ( "the TM line's names are the 50 TMs' moves" >:: fun _ ->
      assert_that tm_names (size_is 50) );
    ( "the HM line starts 13 px right of the TM line" >:: fun _ ->
      assert_that hm_line.left (number (tm_line.left + 13)) );
    ( "the HM line's names are the 8 HMs' moves" >:: fun _ ->
      assert_that hm_names (size_is 8) );
    ( "the HM line's first name is HM01's" >:: fun _ ->
      assert_that (List.hd hm_names) (text "CUT") );
  ]

let () = run_test_tt_main ("tm_case_lines" >::: lines @ rows)
