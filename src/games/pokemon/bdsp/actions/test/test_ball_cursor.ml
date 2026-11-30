(* Unit tests for Ball_cursor on a fake carousel: console A's ten balls
   (2026-11-30) in the Bag's order, wrapping at both ends, a ball with no
   template (the Master Ball) reading as unknown. *)

open OUnit2
open Matchers
open Bdsp_actions
module BC = Bdsp_readers.Ball_carousel

type fake = {
  balls : string array;
  mutable index : int;
  mutable presses : Ball_cursor.direction list;
  mutable shown : bool;
}

let console_a =
  [|
    "Poké Ball";
    "Premier Ball";
    "Great Ball";
    "Dusk Ball";
    "Quick Ball";
    "Dive Ball";
    "Nest Ball";
    "Net Ball";
    "Ultra Ball";
    "Luxury Ball";
  |]

(* The balls with a template. *)
let known = Array.to_list console_a

let fake ?(balls = console_a) index =
  { balls; index; presses = []; shown = true }

let press f dir =
  let n = Array.length f.balls in
  let step = match dir with Ball_cursor.Left -> -1 | Ball_cursor.Right -> 1 in
  f.index <- (((f.index + step) mod n) + n) mod n;
  f.presses <- dir :: f.presses

let view f =
  if not f.shown then None
  else
    let ball = f.balls.(f.index) in
    Some (if List.mem ball known then BC.Ball ball else BC.Unknown_ball)

let game_steps f : Ball_cursor.game_steps =
  { read_ball = (fun () -> view f); press = press f; log = ignore }

let select f name ~guess = Ball_cursor.select (game_steps f) ~name ~guess
let result = function Ok () -> "Ok" | Error e -> e
let is_ok = equal_to ~printer:result (Ok ())
let presses f = List.rev f.presses

let on ~msg f name =
  assert_that f.balls.(f.index) (equal_to ~msg ~printer:Fun.id name)

let count = equal_to ~printer:string_of_int

let already_on _ =
  let f = fake 9 in
  assert_that (select f "Luxury Ball" ~guess:(-1)) is_ok;
  assert_that (presses f) (equal_to [])

let guess_right _ =
  let f = fake 0 in
  assert_that (select f "Luxury Ball" ~guess:(-1)) is_ok;
  assert_that (presses f) (equal_to [ Ball_cursor.Left ])

(* Two Lefts from the Luxury Ball reach the Nest Ball; three more reads go on
   to the Dusk Ball. *)
let guess_short _ =
  let f = fake 9 in
  assert_that (select f "Dusk Ball" ~guess:(-2)) is_ok;
  on ~msg:"on the Dusk Ball" f "Dusk Ball";
  assert_that (List.length (presses f)) (count 6)

(* Past the end of the Bag the carousel wraps: Rights from the Ultra Ball go
   round to the Premier Ball. *)
let wraps _ =
  let f = fake 8 in
  assert_that (select f "Premier Ball" ~guess:1) is_ok;
  on ~msg:"on the Premier Ball" f "Premier Ball";
  assert_that (List.length (presses f)) (count 3)

(* No guess and not on it: Right, one at a time. *)
let no_guess _ =
  let f = fake 0 in
  assert_that (select f "Great Ball" ~guess:0) is_ok;
  assert_that (presses f) (equal_to [ Ball_cursor.Right; Ball_cursor.Right ])

let not_shown _ =
  let f = fake 0 in
  f.shown <- false;
  assert_that
    (select f "Luxury Ball" ~guess:(-1))
    (equal_to ~printer:result
       (Error
          "BDSP: the ball carousel did not show while looking for Luxury Ball; \
           nothing thrown"));
  assert_that (presses f) (equal_to [])

(* A ball the Bag does not hold: one lap, and the search stops on a ball it
   read before. *)
let not_held _ =
  let f = fake 0 in
  assert_that
    (select f "Timer Ball" ~guess:(-1))
    (equal_to ~printer:result
       (Error
          "BDSP: no Timer Ball in the ball carousel after a full lap (10 \
           presses); nothing thrown"));
  assert_that (List.length (presses f)) (count 11)

(* A Master Ball in the Bag reads as unknown: never taken for the wanted
   ball, whether it is in the Bag or not. From it, the lap ends on the second
   read of the Poké Ball, the first ball known. *)
let master_never_taken _ =
  let balls = Array.append [| "Master Ball" |] console_a in
  let f = fake ~balls 0 in
  assert_that
    (select f "Timer Ball" ~guess:0)
    (equal_to ~printer:result
       (Error
          "BDSP: no Timer Ball in the ball carousel after a full lap (12 \
           presses); nothing thrown"));
  let f = fake ~balls 0 in
  assert_that (select f "Luxury Ball" ~guess:(-1)) is_ok;
  on ~msg:"on the Luxury Ball" f "Luxury Ball";
  let f = fake ~balls:[| "Master Ball"; "Timer Ball" |] 0 in
  assert_that
    (select f "Master Ball" ~guess:0)
    (equal_to ~printer:result
       (Error
          (Printf.sprintf
             "BDSP: no Master Ball in the ball carousel after a full lap (%d \
              presses); nothing thrown"
             Ball_cursor.max_presses)))

(* The Master Ball has no template: asking for it is refused before any
   upload. *)
let master_no_template _ =
  match
    Ball_cursor.templates [ ("Luxury Ball", "png") ] ~wanted:"Master Ball"
  with
  | Ok _ -> assert_failure "a Master Ball template"
  | Error e ->
      assert_that e
        (equal_to ~printer:Fun.id
           "BDSP: no icon template for Master Ball, so the ball carousel \
            cannot be checked for it; nothing thrown")

let guesses _ =
  let guess last_ball = Ball_cursor.guess ~last_ball ~first:(-1) ~switch:(-6) in
  assert_that (guess None "Luxury Ball") (count (-1));
  assert_that (guess (Some "Luxury Ball") "Dusk Ball") (count (-6));
  assert_that (guess (Some "Dusk Ball") "Dusk Ball") (count 0)

let () =
  run_test_tt_main
    ("ball_cursor"
    >::: [
           "already on the ball" >:: already_on;
           "the guess lands on it" >:: guess_right;
           "the guess falls short" >:: guess_short;
           "wraps past the end" >:: wraps;
           "no guess" >:: no_guess;
           "carousel not shown" >:: not_shown;
           "ball not held" >:: not_held;
           "master ball never taken" >:: master_never_taken;
           "master ball has no template" >:: master_no_template;
           "first guesses" >:: guesses;
         ])
