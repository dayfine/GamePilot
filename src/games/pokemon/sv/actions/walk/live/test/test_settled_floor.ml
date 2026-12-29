(* Sv_walk_live.Settled_floor: which floor a walk runs over, from what one
   picture after another reads. *)

open OUnit2
open Matchers
module Floor = Sv_readers.Floor_underfoot
module Settled = Sv_walk_live.Settled_floor

let grass = Some Floor.Grass
let stone = Some Floor.Cave_stone

let floor_is =
  equal_to ~printer:(function
    | Floor.Grass -> "grass"
    | Floor.Cave_stone -> "cave stone")

(* Pictures 100 ms apart, each reading what [reads] says of its time. *)
let after ?(from = Settled.start) ?(pictures = 1) ~at reads =
  List.init pictures (fun i -> at +. (100. *. float_of_int i))
  |> List.fold_left (fun t t_ms -> Settled.saw t ~t_ms (reads t_ms)) from

let always read _ = read

(* From the first picture to the last, [settle_ms]. *)
let long_enough = 1 + int_of_float (Settled.settle_ms /. 100.)
let in_the_cave = after ~at:0. ~pictures:long_enough (always stone)

let test_starts_on_grass _ =
  assert_that (Settled.floor Settled.start) (floor_is Grass)

let test_the_other_floor_counts_once_it_has_been_read_for_long _ =
  let short = after ~at:0. ~pictures:(long_enough - 1) (always stone) in
  assert_that (Settled.floor short) (floor_is Grass);
  assert_that (Settled.floor in_the_cave) (floor_is Cave_stone)

let test_and_back _ =
  let out n = after ~from:in_the_cave ~at:5_000. ~pictures:n (always grass) in
  assert_that (Settled.floor (out (long_enough - 1))) (floor_is Cave_stone);
  assert_that (Settled.floor (out long_enough)) (floor_is Grass)

let test_undecided_keeps_the_last _ =
  let t = after ~from:in_the_cave ~at:5_000. ~pictures:50 (always None) in
  assert_that (Settled.floor t) (floor_is Cave_stone)

(* One picture in the middle that reads otherwise. *)
let test_another_reading_begins_the_wait_anew read _ =
  let reads t_ms = if t_ms = 500. then read else stone in
  let t = after ~at:0. ~pictures:(long_enough + 5) reads in
  assert_that (Settled.floor t) (floor_is Grass);
  let t = after ~at:0. ~pictures:(long_enough + 6) reads in
  assert_that (Settled.floor t) (floor_is Cave_stone)

(* A battle between two pictures of the same rock's shade. *)
let test_a_time_without_pictures_begins_the_wait_anew _ =
  let before = after ~at:0. (always stone) in
  let later n = after ~from:before ~at:30_000. ~pictures:n (always stone) in
  assert_that (Settled.floor (later (long_enough - 1))) (floor_is Grass);
  assert_that (Settled.floor (later long_enough)) (floor_is Cave_stone)

let () =
  run_test_tt_main
    ("Settled_floor"
    >::: [
           "starts on grass" >:: test_starts_on_grass;
           "the other floor counts once it has been read for long"
           >:: test_the_other_floor_counts_once_it_has_been_read_for_long;
           "and back" >:: test_and_back;
           "undecided keeps the last" >:: test_undecided_keeps_the_last;
           "an undecided picture begins the wait anew"
           >:: test_another_reading_begins_the_wait_anew None;
           "the settled floor begins the wait anew"
           >:: test_another_reading_begins_the_wait_anew grass;
           "a time without pictures begins the wait anew"
           >:: test_a_time_without_pictures_begins_the_wait_anew;
         ])
