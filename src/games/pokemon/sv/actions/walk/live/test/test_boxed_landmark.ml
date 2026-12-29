(* Sv_walk_live.Boxed_landmark by its two kinds, a tree's crown and a patch of
   bare ground, each a made-up patch right of the picture's middle. *)

open OUnit2
open Matchers
module Sight = Sv_walk_live.Landmark_sight

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

(* From the picture's middle to 45 degrees right of it. *)
let patch ~y ~h : Wire.Blob_find.blob =
  {
    filter = 0;
    x = 960.;
    y;
    w = 1260.;
    h;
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

module On (Ahead : Sv_walk_live.Landmark_reader.S) = struct
  (* The first probe finds the blobs, any other one nothing. *)
  let shot t_ms blobs : Effects.measurements =
    let find i (probe : Wire.probe_spec) =
      (probe.id, Wire.Find { blobs = (if i = 0 then blobs else []) })
    in
    {
      seq = int_of_float t_ms;
      t_ms;
      probes = List.mapi find (Ahead.probes Ahead.none ~picture);
    }

  let look t (t_ms, camera, blobs) = Ahead.look t ~camera (shot t_ms blobs)
  let last looks = Ahead.last (List.fold_left look Ahead.none looks)

  let test_its_edges patch _ =
    assert_that
      (last [ (200., 0., [ patch ]) ])
      (seen_at ~left:0. ~right:45. ~at_ms:200.);
    assert_that
      (last [ (200., 30., [ patch ]) ])
      (seen_at ~left:30. ~right:75. ~at_ms:200.);
    assert_that
      (last [ (200., -30., [ patch ]) ])
      (seen_at ~left:(-30.) ~right:15. ~at_ms:200.)

  let test_the_newest_stays patch _ =
    assert_that (last [ (200., 0., []) ]) is_none;
    assert_that
      (last [ (200., 0., [ patch ]); (400., 10., [ patch ]); (600., 20., []) ])
      (seen_at ~left:10. ~right:55. ~at_ms:400.)

  let tests patch =
    [
      "its edges" >:: test_its_edges patch;
      "the newest stays" >:: test_the_newest_stays patch;
    ]
end

module Tree = On (Sv_walk_live.Tree_ahead)
module Bare_patch = On (Sv_walk_live.Bare_patch_ahead)

(* Each is a shape that the other kind's reader refuses: too tall to lie flat,
   and too low for a crown. *)
let crown = patch ~y:100. ~h:600.
let bare = patch ~y:660. ~h:95.

let () =
  run_test_tt_main
    ("a landmark in one box ahead of a run"
    >::: [
           "a tree" >::: Tree.tests crown;
           "a bare patch" >::: Bare_patch.tests bare;
         ])
