(* Sv_dodging.Stick_turns: a recorded stick turned by any angle is one the daemon
   takes, along the turned way. *)
open OUnit2
open Matchers

let move (x, y) : Sv_rules.Walk_args.stick_move =
  { x; y; right_stick = (0., 0.); hold_ms = 3000; jump = false; dash = false }

let way (x, y) = Float.atan2 x y *. 180. /. Float.pi

(* How far the stick, turned by [deg], points from where it should. *)
let off_way stick deg =
  let turned = Sv_dodging.Stick_turns.turned_moves deg [ move stick ] in
  let off (m : Sv_rules.Walk_args.stick_move) =
    let off = way (m.x, m.y) -. way stick -. deg in
    off -. (360. *. Float.round (off /. 360.))
  in
  List.map off turned

let sent stick deg =
  Sv_dodging.Stick_turns.presses deg [ move stick ] |> Result.map List.length

let one_press = is_ok_and_holds (equal_to ~printer:string_of_int 1)

(* The longest are a little over 1, as a recording may hold them. *)
let sticks = [ (0., 1.); (0.5, 0.87); (-0.11, 0.9954); (0.325, 1.) ]
let turns = List.init 73 (fun i -> float_of_int ((i * 5) - 180))

let any_turn_is_sent stick _ =
  assert_that (List.map (sent stick) turns) (each one_press);
  assert_that
    (List.concat_map (off_way stick) turns)
    (each (float_equal ~epsilon:1e-6 0.))

let unturned_goes_out_as_recorded _ =
  let recorded = [ move (0.325, 1.) ] in
  assert_that
    (Sv_dodging.Stick_turns.turned_moves 0. recorded)
    (equal_to recorded)

let out_of_range_is_an_error _ =
  assert_that
    (Result.is_error (Sv_dodging.Stick_turns.presses 0. [ move (1.2, 1.) ]))
    (equal_to ~printer:string_of_bool true)

let is want = equal_to ~printer:string_of_bool want

let another_from_15_degrees _ =
  let another ?(centring = false) =
    Sv_dodging.Stick_turns.is_another ~centring
  in
  assert_that (another ~deg:10. 25.) (is true);
  assert_that (another ~deg:10. (-4.)) (is false);
  assert_that (another ~deg:10. (-5.)) (is true);
  assert_that (another ~deg:3. 0.) (is true);
  assert_that (another ~deg:0. 0.) (is false);
  assert_that (another ~centring:true ~deg:10. 15.) (is true);
  assert_that (another ~centring:true ~deg:10. 14.) (is false)

let flees_at_once_from_5_degrees _ =
  let flees = Sv_dodging.Stick_turns.flees_at_once ~was_fleeing:false in
  assert_that (flees ~deg:20. 25.) (is true);
  assert_that (flees ~deg:20. 24.) (is false);
  assert_that (flees ~deg:20. (-20.)) (is true)

let not_to_the_other_side_in_one_flight _ =
  let flees = Sv_dodging.Stick_turns.flees_at_once ~was_fleeing:true in
  assert_that (flees ~deg:20. (-20.)) (is false);
  assert_that (flees ~deg:(-20.) 20.) (is false);
  assert_that (flees ~deg:20. 45.) (is true);
  assert_that (flees ~deg:20. 0.) (is true)

let () =
  run_test_tt_main
    ("stick_turns"
    >::: [
           "any turn is sent, along its way"
           >::: List.map
                  (fun (x, y) ->
                    Printf.sprintf "%g, %g" x y >:: any_turn_is_sent (x, y))
                  sticks;
           "no turn: as recorded" >:: unturned_goes_out_as_recorded;
           "a stick out of range is an error" >:: out_of_range_is_an_error;
           "another from 15 degrees" >:: another_from_15_degrees;
           "flees at once from 5 degrees" >:: flees_at_once_from_5_degrees;
           "not to the other side in one flight"
           >:: not_to_the_other_side_in_one_flight;
         ])
