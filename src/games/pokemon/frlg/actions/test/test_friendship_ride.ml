(* Friendship_ride: its args, where its laps end, the ride over fake_game_steps
   (each logs its name), and the live presses on a Scripted_screen that shows
   the overworld throughout, or a text box from the first press on. *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen
module R = Daycare_step_route

type cause = Pokemon_engine.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher, show]

let int = equal_to ~printer:string_of_int
let bool = equal_to ~printer:string_of_bool
let text = equal_to ~printer:Fun.id
let strings = equal_to ~printer:[%show: string list]
let man = (16, 14)
let args json = Yojson.Safe.Util.to_assoc (Yojson.Safe.from_string json)
let decode json = Friendship_ride.decode (args json)
let fails_with code = match_cause ~code:(text code) ~detail:__ ~repeats:__

let fake_game_steps ~on ~laps ~off calls : Friendship_ride.game_steps =
  let call s = calls := s :: !calls in
  {
    get_on_bike =
      (fun () ->
        call "on";
        on);
    ride_laps =
      (fun ~steps ->
        call (Printf.sprintf "ride %d" steps);
        laps);
    get_off_bike =
      (fun () ->
        call "off";
        off);
  }

(* The steps called, in order, and the result. *)
let ridden ?(on = Ok ()) ?(laps = Friendship_ride.All_ridden) ?(off = Ok ())
    steps =
  let calls = ref [] in
  let result =
    Friendship_ride.ride (fake_game_steps ~on ~laps ~off calls) ~steps
  in
  (List.rev !calls, result)

let decode_tests =
  [
    ( "args: steps" >:: fun _ ->
      assert_that (decode {|{"steps": 10500}|}) (is_ok_and_holds (int 10500)) );
    ( "args: the most steps" >:: fun _ ->
      assert_that (decode {|{"steps": 65535}|}) (is_ok_and_holds (int 65535)) );
    ( "args: steps missing" >:: fun _ ->
      assert_that (decode "{}")
        (is_error_and_holds (text "friendship_ride.steps is missing.")) );
    ( "args: steps 0 is refused" >:: fun _ ->
      assert_that (decode {|{"steps": 0}|})
        (is_error_and_holds (text "friendship_ride.steps is 0, not 1..65535"))
    );
    ( "args: too many steps are refused" >:: fun _ ->
      assert_that
        (decode {|{"steps": 65536}|})
        (is_error_and_holds
           (text "friendship_ride.steps is 65536, not 1..65535")) );
  ]

let lap_legs = List.length Egg_hatch_ride.lap
let way_in = List.length Egg_hatch_ride.man_to_lap

let laps steps =
  (List.length (Egg_hatch_ride.legs ~max_steps:steps) - way_in) / lap_legs

let lap_tests =
  [
    ("10500 steps ride 276 laps" >:: fun _ -> assert_that (laps 10500) (int 276));
    ("13600 steps ride 358 laps" >:: fun _ -> assert_that (laps 13600) (int 358));
    ( "a step past the way in rides a whole lap" >:: fun _ ->
      assert_that (laps 15) (int 1) );
    ( "the ride ends at the lap's east end" >:: fun _ ->
      assert_that
        (R.ends_at man (Egg_hatch_ride.legs ~max_steps:10500))
        (equal_to ~printer:[%show: int * int] (28, 16)) );
    ( "the ride ends facing east" >:: fun _ ->
      let last = List.hd (List.rev (Egg_hatch_ride.legs ~max_steps:10500)) in
      assert_that last.direction
        (equal_to ~printer:Grid_geometry.Direction.name East) );
  ]

let ride_tests =
  [
    ( "on the bike, the laps, off the bike" >:: fun _ ->
      let calls, _ = ridden 10500 in
      assert_that calls (strings [ "on"; "ride 10500"; "off" ]) );
    ( "the steps of the way in and the whole laps are told" >:: fun _ ->
      let _, result = ridden 10500 in
      assert_that result (is_ok_and_holds (int (14 + (38 * 276)))) );
    ( "a hatch ends the ride on the bike" >:: fun _ ->
      let calls, _ = ridden ~laps:(Egg_hatched 2560) 10500 in
      assert_that calls (strings [ "on"; "ride 10500" ]) );
    ( "a hatch fails, and would again" >:: fun _ ->
      let _, result = ridden ~laps:(Egg_hatched 2560) 10500 in
      assert_that result
        (is_error_and_holds
           (match_cause
              ~code:(text "friendship_egg_hatched")
              ~detail:
                (text
                   "a party egg hatched within 2560 steps: hatch it before the \
                    ride")
              ~repeats:(bool true))) );
    ( "the bike did not go on: nothing ridden" >:: fun _ ->
      let calls, result = ridden ~on:(Error "a box") 10500 in
      assert_that calls (strings [ "on" ]);
      assert_that result
        (is_error_and_holds (fails_with "friendship_ride_failed")) );
    ( "laps that never started fail, still on the bike" >:: fun _ ->
      let calls, result = ridden ~laps:Not_started 10500 in
      assert_that calls (strings [ "on"; "ride 10500" ]);
      assert_that result
        (is_error_and_holds (fails_with "friendship_ride_failed")) );
    ( "the bike did not come off" >:: fun _ ->
      let _, result = ridden ~off:(Error "a box") 10500 in
      assert_that result
        (is_error_and_holds (fails_with "friendship_ride_failed")) );
  ]

let event : Pokemon_engine.Plan.event =
  {
    id = "ride";
    kind = Named_action [];
    way = Some Friendship_ride.name;
    why = "";
    skip_if = [];
    declared_after = None;
    once_per_save = false;
    time_limit_s = None;
  }

(* The registered handler on [screen]: its result and the buttons pressed. *)
let live screen json =
  let handler =
    List.assoc Friendship_ride.name (Friendship_ride.handlers ~log:ignore)
  in
  let result = S.run screen (fun () -> handler event (args json)) in
  let presses =
    List.sort
      (fun (a : S.press) (b : S.press) -> compare a.at_ms b.at_ms)
      screen.presses
  in
  (result, List.concat_map (fun (p : S.press) -> p.buttons) presses)

let show_buttons bs = String.concat " " (List.map Wire.string_of_button bs)
let buttons = equal_to ~printer:show_buttons

let live_tests =
  [
    ( "live: SELECT, the way in, a lap, SELECT" >:: fun _ ->
      let result, pressed = live (S.create ()) {|{"steps": 52}|} in
      assert_that result is_ok;
      assert_that pressed (buttons [ Select; Down; Right; Left; Right; Select ])
    );
    ( "live: a box at SELECT ends the ride there" >:: fun _ ->
      let react screen (p : S.press) = S.show screen ~at_ms:p.at_ms S.Dialog in
      let result, pressed = live (S.create ~react ()) {|{"steps": 52}|} in
      assert_that result
        (is_error_and_holds (fails_with "friendship_ride_failed"));
      assert_that pressed (buttons [ Select ]) );
    ( "live: bad args press nothing" >:: fun _ ->
      let result, pressed = live (S.create ()) "{}" in
      assert_that result
        (is_error_and_holds
           (match_cause ~code:(text "bad_args") ~detail:__ ~repeats:(bool true)));
      assert_that pressed (buttons []) );
  ]

let () =
  run_test_tt_main
    ("friendship_ride" >::: decode_tests @ lap_tests @ ride_tests @ live_tests)
