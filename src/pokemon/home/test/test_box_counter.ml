(* Box_view.number on the box counter's captures (home.probes.jsonl): a 2-digit
   box (console A's box 46, right-aligned against the slash) and the 3-digit
   ones, and on box 46 with one window's best score moved into the band
   between a digit and blank paper, or a blank after a digit: no number. *)

open OUnit2
open Matchers
module B = Pokemon_home.Box_view

let fixtures =
  match Wire.read_image_probes "home.probes.jsonl" with
  | Ok f -> f
  | Error e -> failwith e

let probes_of image = List.assoc ("./" ^ image ^ ".png") fixtures
let frame probes : Wire.frame = { seq = 1; t_ms = 0.; probes }
let number_of image = B.number (frame (probes_of image))

(* Box 46 with every template's score in digit windows [ks] set to [score]. *)
let with_windows ks score =
  let in_windows id =
    List.exists
      (fun k ->
        String.starts_with ~prefix:(Printf.sprintf "home.box.digit%d." k) id)
      ks
  in
  frame
    (List.map
       (fun (id, result) ->
         match result with
         | Wire.Template_match t when in_windows id ->
             (id, Wire.Template_match { t with score })
         | _ -> (id, result))
       (probes_of "boxes-46-two-digits"))

let test_two_digits _ =
  assert_that (number_of "boxes-46-two-digits") (is_some_and (equal_to 46))

let test_three_digits _ =
  assert_that
    (List.map number_of
       [
         "boxes-152-after-bank";
         "boxes-158-left-paged";
         "boxes-159-left-paged";
         "boxes-164-left-paged";
         "boxes-167-left-paged";
       ])
    (elements_are
       (List.map
          (fun n -> is_some_and (equal_to n))
          [ 152; 158; 159; 164; 167 ]))

let test_unread_first_window _ =
  assert_that (B.number (with_windows [ 0 ] 0.12)) is_none

let test_blank_after_digit _ =
  assert_that (B.number (with_windows [ 2 ] 0.182)) is_none

let test_all_blank _ =
  assert_that (B.number (with_windows [ 0; 1; 2 ] 0.182)) is_none

let () =
  run_test_tt_main
    ("box_counter"
    >::: [
           "two digits" >:: test_two_digits;
           "three digits" >:: test_three_digits;
           "first window unread" >:: test_unread_first_window;
           "blank after a digit" >:: test_blank_after_digit;
           "every window blank" >:: test_all_blank;
         ])
