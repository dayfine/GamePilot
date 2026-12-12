(* Sv_walk.Aim_chain: a run of aim points ridden in one hold, the stick queued
   in chunks, stopped early when the overworld goes.

   Fakes: [fake_game_steps] keeps a clock that [wait_until] moves, records
   each queued stick press and each submitted batch, and shows the overworld
   until the clock reaches [battle_at_ms] (never, unless given). *)

open OUnit2
open Matchers
module AC = Sv_walk.Aim_chain

type queued = { tilt : (float * float) option; hold_ms : int; click : bool }
type sent = { mutable queued : queued list; mutable submits : int }

(* A tilt to the nearest whole axis value: the tests ride along the axes. *)
let queued_of = function
  | Wire.Press { left_stick; hold_ms; buttons; _ } ->
      let tilt =
        Option.map
          (fun (s : Wire.stick) ->
            let x, y = (s :> float * float) in
            (Float.round x, Float.round y))
          left_stick
      in
      { tilt; hold_ms; click = List.mem Wire.LStick buttons }
  | Wire.Wait { wait_ms } -> { tilt = None; hold_ms = wait_ms; click = false }

let fake_game_steps ?battle_at_ms () =
  let clock = ref 0. in
  let sent = { queued = []; submits = 0 } in
  let steps : Sv_walk.Steer_ride.game_steps =
    {
      queue = (fun cs -> sent.queued <- sent.queued @ List.map queued_of cs);
      wait_until = (fun t -> clock := Float.max !clock t);
      submit = (fun _ -> sent.submits <- sent.submits + 1);
      read_position = (fun ~last:_ -> Ok None);
      read_north = (fun () -> None);
      overworld =
        (fun () ->
          match battle_at_ms with None -> true | Some t -> !clock < t);
      now = (fun () -> !clock);
      log = ignore;
    }
  in
  (steps, sent, clock)

let forward = Some (0., 1.)
let right = Some (1., 0.)
let leg stick_deg hold_ms = { AC.stick_deg; hold_ms }
let held q = q.hold_ms
let tilts sent = List.map (fun q -> q.tilt) sent.queued
let clicks sent = List.map (fun q -> q.click) sent.queued

let fails_with code =
  is_error_and_holds
    (matching
       (fun (c : Engine_run.Failure.cause) -> Some c.code)
       (equal_to code))

let chunks_cut_long_legs_in_order _ =
  let c = AC.chunk_ms in
  assert_that
    (AC.chunks [ leg 0. ((2 * c) + 100); leg 90. c ])
    (equal_to [ leg 0. c; leg 0. c; leg 0. 100; leg 90. c ])

let chunks_drop_legs_of_no_time _ =
  assert_that
    (AC.chunks [ leg 0. 0; leg 90. 100; leg 180. (-5) ])
    (equal_to [ leg 90. 100 ])

(* Two legs, three chunks: all held, the stick turned at the second leg with
   no stop, one batch (the release) submitted after the last chunk's end. *)
let ride_holds_every_leg_then_releases _ =
  let c = AC.chunk_ms in
  let steps, sent, clock = fake_game_steps () in
  let res = AC.ride steps ~dash:false [ leg 0. (2 * c); leg 90. c ] in
  assert_that res (is_ok_and_holds (equal_to (3 * c)));
  assert_that (List.map held sent.queued) (equal_to [ c; c; c ]);
  assert_that (tilts sent) (equal_to [ forward; forward; right ]);
  assert_that (clicks sent) (equal_to [ false; false; false ]);
  assert_that sent.submits (equal_to 1);
  assert_that !clock (equal_to (float_of_int (3 * c)))

let dash_clicks_the_stick_on_the_second_chunk_only _ =
  let steps, sent, _ = fake_game_steps () in
  let res = AC.ride steps ~dash:true [ leg 0. (3 * AC.chunk_ms) ] in
  assert_that res (is_ok_and_holds (equal_to (3 * AC.chunk_ms)));
  assert_that (clicks sent) (equal_to [ false; true; false ])

let ride_of_no_legs_sends_nothing _ =
  let steps, sent, _ = fake_game_steps () in
  assert_that (AC.ride steps ~dash:true []) (is_ok_and_holds (equal_to 0));
  assert_that (List.length sent.queued) (equal_to 0);
  assert_that sent.submits (equal_to 0)

(* One leg shorter than a chunk: one press, no second chunk to click on. *)
let ride_of_one_short_leg_is_one_press _ =
  let steps, sent, _ = fake_game_steps () in
  let res = AC.ride steps ~dash:true [ leg 90. 200 ] in
  assert_that res (is_ok_and_holds (equal_to 200));
  assert_that sent.queued
    (equal_to [ { tilt = right; hold_ms = 200; click = false } ]);
  assert_that sent.submits (equal_to 1)

(* A battle during the first of four chunks: the second is already queued,
   no third; the ms ridden are those to the first chunk's end. *)
let battle_stops_the_queueing _ =
  let c = AC.chunk_ms in
  let steps, sent, _ =
    fake_game_steps ~battle_at_ms:(float_of_int (c / 2)) ()
  in
  let res = AC.ride steps ~dash:false [ leg 0. (4 * c) ] in
  assert_that res (is_ok_and_holds (equal_to c));
  assert_that (List.map held sent.queued) (equal_to [ c; c ]);
  assert_that sent.submits (equal_to 1)

let stick_the_wire_refuses_is_bad_stick _ =
  let steps, sent, _ = fake_game_steps () in
  assert_that
    (AC.ride steps ~dash:false [ leg Float.nan 200 ])
    (fails_with "bad_stick");
  assert_that (List.length sent.queued) (equal_to 0)

(* A bad stick on a later leg: the chunks before it are queued, then the
   error. *)
let bad_stick_on_a_later_leg_fails_after_the_first _ =
  let steps, sent, _ = fake_game_steps () in
  assert_that
    (AC.ride steps ~dash:false [ leg 0. 200; leg Float.nan 200 ])
    (fails_with "bad_stick");
  assert_that (List.map held sent.queued) (equal_to [ 200 ])

let suite =
  "aim_chain"
  >::: [
         "chunks_cut_long_legs_in_order" >:: chunks_cut_long_legs_in_order;
         "chunks_drop_legs_of_no_time" >:: chunks_drop_legs_of_no_time;
         "ride_holds_every_leg_then_releases"
         >:: ride_holds_every_leg_then_releases;
         "dash_clicks_the_stick_on_the_second_chunk_only"
         >:: dash_clicks_the_stick_on_the_second_chunk_only;
         "ride_of_no_legs_sends_nothing" >:: ride_of_no_legs_sends_nothing;
         "ride_of_one_short_leg_is_one_press"
         >:: ride_of_one_short_leg_is_one_press;
         "battle_stops_the_queueing" >:: battle_stops_the_queueing;
         "stick_the_wire_refuses_is_bad_stick"
         >:: stick_the_wire_refuses_is_bad_stick;
         "bad_stick_on_a_later_leg_fails_after_the_first"
         >:: bad_stick_on_a_later_leg_fails_after_the_first;
       ]

let () = run_test_tt_main suite
