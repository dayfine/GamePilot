(* Sv_walk_live.Tree_ahead on made-up pictures: a patch of leaf colour high
   above the player, with gaps between its leaves. *)

open OUnit2
open Matchers
module Ahead = Sv_walk_live.Tree_ahead
module Sight = Sv_walk_live.Landmark_sight

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let shot t_ms blobs : Effects.measurements =
  let patches, solid =
    match Ahead.probes Ahead.none ~picture with
    | [ patches; solid ] -> (patches.id, solid.id)
    | _ -> assert_failure "the tree's patches, and what is solid in them"
  in
  {
    seq = int_of_float t_ms;
    t_ms;
    probes = [ (patches, Wire.Find { blobs }); (solid, Find { blobs = [] }) ];
  }

(* From the picture's middle to 45 degrees right of it. *)
let crown : Wire.Blob_find.blob =
  {
    filter = 0;
    x = 960.;
    y = 200.;
    w = 1260.;
    h = 300.;
    fill = 0.6;
    stray = None;
    score = None;
    overlap = None;
    ground = None;
  }

let seen_at ~left ~right ~at_ms =
  is_some_and (fun (sight : Sight.t) ->
      assert_that sight.left (float_equal ~epsilon:0.05 left);
      assert_that sight.right (float_equal ~epsilon:0.05 right);
      assert_that sight.at_ms (float_equal ~epsilon:0. at_ms))

let look t (t_ms, camera, blobs) = Ahead.look t ~camera (shot t_ms blobs)
let last looks = Ahead.last (List.fold_left look Ahead.none looks)

let test_the_crown's_edges _ =
  assert_that
    (last [ (200., 0., [ crown ]) ])
    (seen_at ~left:0. ~right:45. ~at_ms:200.);
  assert_that
    (last [ (200., 30., [ crown ]) ])
    (seen_at ~left:30. ~right:75. ~at_ms:200.)

let test_the_newest_stays _ =
  assert_that (last [ (200., 0., []) ]) is_none;
  assert_that
    (last [ (200., 0., [ crown ]); (400., 10., [ crown ]); (600., 20., []) ])
    (seen_at ~left:10. ~right:55. ~at_ms:400.)

let () =
  run_test_tt_main
    ("the tree ahead of a run"
    >::: [
           "the crown's edges" >:: test_the_crown's_edges;
           "the newest stays" >:: test_the_newest_stays;
         ])
