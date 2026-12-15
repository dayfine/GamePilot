(* Sv_readers.Lock_plate: finds the overworld ZL lock-on Lv.XX charcoal pill
   closest to screen centre, rejects out-of-range blobs, builds mark probes
   beside the pill, and classifies uncaught vs caught Poké Ball icons.

   Fakes: [measurements] constructs synthetic [Wire.Find] and [Wire.Color_count]
   probe results from measured console A Scarlet frames (2026-12-02, uncaught
   and caught Fidough), standing in for the daemon's probes. *)

open OUnit2
open Matchers
open Sv_readers

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let blob ?(fill = 0.80) ~x ~y ~w ~h () : Wire.Blob_find.blob =
  {
    filter = 0;
    x;
    y;
    w;
    h;
    fill;
    stray = None;
    score = None;
    overlap = None;
    ground = None;
  }

let m_of probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let test_pill_detected_and_picks_nearest_center _ =
  let left = blob ~x:200. ~y:370. ~w:145. ~h:39. () in
  let center = blob ~x:885. ~y:373. ~w:145. ~h:39. () in
  let too_small = blob ~x:900. ~y:370. ~w:40. ~h:20. () in
  let m =
    m_of
      [
        ("sv.lock_plate.pill", Wire.Find { blobs = [ left; too_small; center ] });
      ]
  in
  assert_that (Lock_plate.pill m)
    (is_some_and
       (equal_to { Lock_plate.x = 885.; y = 373.; w = 145.; h = 39. }))

let test_pill_none_when_absent_or_noise _ =
  let noise = blob ~x:885. ~y:373. ~w:350. ~h:39. () in
  assert_that
    (Lock_plate.pill
       (m_of [ ("sv.lock_plate.pill", Wire.Find { blobs = [ noise ] }) ]))
    is_none;
  assert_that (Lock_plate.pill (m_of [])) is_none

let test_mark_probes_and_caught _ =
  let p : Lock_plate.pill = { x = 858.; y = 372.; w = 149.; h = 39. } in
  assert_that (List.length (Lock_plate.mark_probes ~picture p)) (equal_to 2);
  let uncaught_m =
    m_of
      [
        ( "sv.lock_plate.mark_red",
          Wire.Color_count { fraction = 0.0; mean = None } );
        ( "sv.lock_plate.mark_white",
          Wire.Color_count { fraction = 0.0; mean = None } );
      ]
  in
  let caught_m =
    m_of
      [
        ( "sv.lock_plate.mark_red",
          Wire.Color_count { fraction = 0.050; mean = None } );
        ( "sv.lock_plate.mark_white",
          Wire.Color_count { fraction = 0.070; mean = None } );
      ]
  in
  assert_that (Lock_plate.caught uncaught_m) (is_some_and (equal_to false));
  assert_that (Lock_plate.caught caught_m) (is_some_and (equal_to true));
  assert_that (Lock_plate.caught (m_of [])) is_none

let () =
  run_test_tt_main
    ("Sv_readers.Lock_plate"
    >::: [
           "detects pill nearest center"
           >:: test_pill_detected_and_picks_nearest_center;
           "rejects noise and empty frames"
           >:: test_pill_none_when_absent_or_noise;
           "mark probes and caught classification"
           >:: test_mark_probes_and_caught;
         ])
