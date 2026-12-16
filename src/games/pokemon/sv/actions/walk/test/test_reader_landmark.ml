(* Sv_walk.Reader_landmark.beam_sighting: the item beam as a landmark, its
   sighting at the foot of the tallest beam inside the landmark's area. The
   feet are the reader's on Area Zero runs (2026-12-16): 99.47 f2 at the walk's
   end, the item on the right (1855, 580); 99.48 h4 at the wrong tree, another
   item ahead left (550, 741). *)
open OUnit2
open Matchers
module R = Sv_walk.Reader_landmark

let beam foot_x foot_y height : Sv_readers.Item_beam.beam =
  { foot_x; foot_y; height; width = 20. }

let right_side : Camera_aim.box = { x = 1250; y = 300; w = 670; h = 500 }

let left_of sighting =
  Option.map (fun (s : Camera_aim.sighting) -> s.left_px) sighting

let tests =
  [
    ( "the item on the right reads at its foot, zero wide" >:: fun _ ->
      assert_that
        (R.beam_sighting right_side [ beam 1855. 580. 190. ])
        (equal_to
           (Some
              {
                Camera_aim.scale = 1.;
                left_px = 1855;
                width_px = 0;
                score = 1.;
              })) );
    ( "another item outside the area is not the landmark" >:: fun _ ->
      assert_that
        (left_of (R.beam_sighting right_side [ beam 550. 741. 150. ]))
        (equal_to None) );
    ( "the tallest beam in the area wins over a taller one outside it"
    >:: fun _ ->
      assert_that
        (left_of
           (R.beam_sighting right_side
              [ beam 550. 741. 300.; beam 1860. 590. 200.; beam 1700. 500. 90. ]))
        (equal_to (Some 1860)) );
    ( "a foot below the area is not read" >:: fun _ ->
      assert_that
        (left_of (R.beam_sighting right_side [ beam 1500. 900. 200. ]))
        (equal_to None) );
  ]

let () = run_test_tt_main ("reader_landmark" >::: tests)
