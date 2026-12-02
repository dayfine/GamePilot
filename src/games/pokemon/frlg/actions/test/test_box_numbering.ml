(* Box_numbering: absolute box numbering from the unique Stars box, title
   cross-check (ignoring shared names like "A"), and Pc_box_walk.slot_position
   for snaking rows. *)

open OUnit2
open Matchers
open Frlg_actions
module N = Box_numbering

let presets = Result.get_ok (Ace_presets.load ())
let obs ?(stars = false) ?title walked : N.box_obs = { walked; stars; title }
let show_ints xs = "[" ^ String.concat "; " (List.map string_of_int xs) ^ "]"

let console_b_obs =
  [
    obs 0 ~title:"A";
    obs 1 ~title:"A";
    obs 2 ~stars:true ~title:"xFUnDRRn";
    obs 3;
    obs 4;
    obs 5;
    obs 6;
    obs 7;
    obs 8;
    obs 9;
    obs 10;
    obs 11;
    obs 12;
    obs 13 ~title:"A";
  ]

let cases =
  [
    ( "console B layout: walked 2 is Box 1, walked 0-1 are Boxes 13-14"
    >:: fun _ ->
      match N.resolve presets console_b_obs with
      | Error (c, m) -> assert_failure (c ^ ": " ^ m)
      | Ok abs_of ->
          assert_that (List.init 14 abs_of)
            (equal_to ~printer:show_ints
               [ 13; 14; 1; 2; 3; 4; 5; 6; 7; 8; 9; 10; 11; 12 ]) );
    ( "no Stars box fails as box_one_unread" >:: fun _ ->
      let none = List.init 14 (fun w -> obs w) in
      match N.resolve presets none with
      | Error ("box_one_unread", _) -> ()
      | _ -> assert_failure "expected box_one_unread" );
    ( "two Stars boxes fails as box_one_unread" >:: fun _ ->
      let two = List.init 14 (fun w -> obs ~stars:(w = 0 || w = 5) w) in
      match N.resolve presets two with
      | Error ("box_one_unread", _) -> ()
      | _ -> assert_failure "expected box_one_unread" );
    ( "conflicting unique title fails as box_numbers_disagree" >:: fun _ ->
      let bad =
        List.init 14 (fun w ->
            obs ~stars:(w = 0) ?title:(if w = 1 then Some "BOX5" else None) w)
      in
      match N.resolve presets bad with
      | Error ("box_numbers_disagree", _) -> ()
      | _ -> assert_failure "expected box_numbers_disagree" );
    ( "shared name A on Boxes 12-14 does not trigger disagreement" >:: fun _ ->
      let ok =
        List.init 14 (fun w ->
            obs ~stars:(w = 0) ?title:(if w = 0 then Some "A" else None) w)
      in
      assert_that
        (Result.is_ok (N.resolve presets ok))
        (equal_to ~printer:string_of_bool true) );
    ( "slot_position converts snaking walk slots to row-major positions"
    >:: fun _ ->
      let positions = List.init 30 Pc_box_walk.slot_position in
      assert_that positions
        (equal_to ~printer:show_ints
           [
             0;
             1;
             2;
             3;
             4;
             5;
             11;
             10;
             9;
             8;
             7;
             6;
             12;
             13;
             14;
             15;
             16;
             17;
             23;
             22;
             21;
             20;
             19;
             18;
             24;
             25;
             26;
             27;
             28;
             29;
           ]) );
  ]

let () = run_test_tt_main ("box numbering" >::: cases)
