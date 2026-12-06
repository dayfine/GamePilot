(* Box_view.number on the box counter's captures (home.probes.jsonl): a 1-digit
   box (console A's box 6), a 2-digit one (box 46) and the 3-digit ones; and
   on those captures changed: a window's best score moved into the band
   between a digit and blank paper, a guard that is not blank, the slash where
   no length puts it, and a 3-digit box whose slash is read where a shorter
   number's would be: no number. *)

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
let frame_width = 1920.

(* [image] with every template's score in the windows whose ids start with
   [prefixes] set to [score]. *)
let with_windows image prefixes score =
  let in_windows id =
    List.exists (fun prefix -> String.starts_with ~prefix id) prefixes
  in
  frame
    (List.map
       (fun (id, result) ->
         match result with
         | Wire.Template_match t when in_windows id ->
             (id, Wire.Template_match { t with score })
         | _ -> (id, result))
       (probes_of image))

(* [image] with its slash found at [x] pixels. *)
let with_slash_at image x =
  frame
    (List.map
       (fun (id, result) ->
         match result with
         | Wire.Template_match t when id = "home.box.slash" ->
             (id, Wire.Template_match { t with x = x /. frame_width })
         | _ -> (id, result))
       (probes_of image))

let test_one_digit _ =
  assert_that
    (number_of "boxes-6-one-digit")
    (is_some_and (equal_to ~printer:string_of_int 6))

let test_two_digits _ =
  assert_that
    (number_of "boxes-46-two-digits")
    (is_some_and (equal_to ~printer:string_of_int 46))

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
          (fun n -> is_some_and (equal_to ~printer:string_of_int n))
          [ 152; 158; 159; 164; 167 ]))

let test_unread_digit _ =
  assert_that
    (B.number
       (with_windows "boxes-46-two-digits" [ "home.box.len2.digit0." ] 0.12))
    is_none

let test_unread_guard _ =
  assert_that
    (B.number
       (with_windows "boxes-6-one-digit" [ "home.box.len1.guard." ] 0.12))
    is_none

let test_blank_digit _ =
  assert_that
    (B.number
       (with_windows "boxes-46-two-digits" [ "home.box.len2.digit1." ] 0.182))
    is_none

let test_slash_between_lengths _ =
  assert_that (B.number (with_slash_at "boxes-46-two-digits" 202.)) is_none

let test_three_digits_never_fewer _ =
  assert_that
    (List.map B.number
       [
         with_slash_at "boxes-152-after-bank" 200.;
         with_slash_at "boxes-152-after-bank" 196.;
         with_slash_at "boxes-167-left-paged" 200.;
         with_slash_at "boxes-167-left-paged" 196.;
       ])
    (each is_none)

let () =
  run_test_tt_main
    ("box_counter"
    >::: [
           "one digit" >:: test_one_digit;
           "two digits" >:: test_two_digits;
           "three digits" >:: test_three_digits;
           "a digit window unread" >:: test_unread_digit;
           "the guard unread" >:: test_unread_guard;
           "a digit window blank" >:: test_blank_digit;
           "the slash between two lengths' places"
           >:: test_slash_between_lengths;
           "a 3-digit box with a shorter number's slash"
           >:: test_three_digits_never_fewer;
         ])
