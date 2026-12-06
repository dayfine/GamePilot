(* Wooloo_mat on the frames of Turffield's Gym mission (images/wooloo/):
   fixtures/wooloo_mat.probes.jsonl is probe_images output of the mat's probe
   (regen_fixture.sh), read with the Wooloo reader's fixture of the same
   frames. The mat shows on the frames near it and nowhere else, and the wool
   level with or beyond it (a landed flock, the count board) is not in the
   pen. *)

open OUnit2
open Matchers
open Swsh_readers

let fixture name = Image_probe_fixtures.read_image_probes name
let wool_probes = fixture "fixtures/wooloo.probes.jsonl"
let mat_probes = fixture "fixtures/wooloo_mat.probes.jsonl"

let measurements image : Effects.measurements =
  {
    seq = 0;
    t_ms = 0.;
    probes = List.assoc image wool_probes @ List.assoc image mat_probes;
  }

(* Frames with the mat in view. *)
let with_mat =
  [
    "flock-at-mat.jpg";
    "flock-left-edge.jpg";
    "mat-16-board-far.jpg";
    "mat-16-board-near.jpg";
    "mat-16-zoomed.jpg";
    "mat-close-board-cut.jpg";
    "on-mat-bales-down.jpg";
    "walk-through-2.jpg";
    "walk-through-3.jpg";
    "walk-through-4.jpg";
  ]

let test_mat_in_view _ =
  List.iter
    (fun (image, _) ->
      assert_that
        (Wooloo_mat.read (measurements image) <> [])
        (equal_to ~msg:image (List.mem image with_mat)))
    mat_probes

(* Wool in the pen and wool at the mat, per frame: the landed flock and the
   board's picture are at the mat; up close the board's lower parts, below the
   mat's edge, still read as wool in the pen (the herd's blacklist ignores
   them, since they never move). *)
let split image =
  let m = measurements image in
  let mats = Wooloo_mat.read m in
  let at_mat, in_pen =
    List.partition (Wooloo_mat.beyond mats) (Wooloo_flock.wool m)
  in
  (List.length in_pen, List.length at_mat)

let test_wool_at_the_mat _ =
  assert_that
    (List.map (fun (image, _) -> (image, split image)) mat_probes)
    (equal_to
       ~printer:(fun l ->
         String.concat "\n"
           (List.map
              (fun (i, (a, b)) -> Printf.sprintf "(%S, (%d, %d));" i a b)
              l))
       [
         ("flock-at-mat.jpg", (1, 0));
         ("flock-left-edge.jpg", (2, 1));
         ("flock-start.jpg", (12, 0));
         ("mat-16-board-far.jpg", (0, 2));
         ("mat-16-board-near.jpg", (2, 1));
         ("mat-16-zoomed.jpg", (0, 2));
         ("mat-close-board-cut.jpg", (0, 0));
         ("on-mat-bales-down.jpg", (0, 0));
         ("one-by-wall.jpg", (2, 0));
         ("south-wall-bucket.jpg", (0, 0));
         ("walk-through-1.jpg", (10, 0));
         ("walk-through-2.jpg", (9, 0));
         ("walk-through-3.jpg", (8, 1));
         ("walk-through-4.jpg", (4, 1));
       ])

let () =
  run_test_tt_main
    ("wooloo_mat"
    >::: [
           "mat in view" >:: test_mat_in_view;
           "wool at the mat" >:: test_wool_at_the_mat;
         ])
