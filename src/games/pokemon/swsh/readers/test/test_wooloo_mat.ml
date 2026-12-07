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

(* Run frames of the herd (images/pens/, fixtures/pens.probes.jsonl), seen from
   the player's row: the wool in the pen and at the pen's own mat (north of
   the player), whether the last pen's mat is south of the player (the pen's
   south edge), and whether a mat is beside or ahead of the player, near enough
   that its bales would show. On the last pen's mat at the start, the wool
   ahead is this pen's. *)
let pens = fixture "fixtures/pens.probes.jsonl"
let usual_player_y = 575.

let from_player (image, probes) =
  let m : Effects.measurements = { seq = 0; t_ms = 0.; probes } in
  let player_y =
    Option.fold ~none:usual_player_y ~some:snd (Wooloo_flock.player m)
  in
  let mats = Wooloo_mat.read m in
  let at_mat, in_pen =
    List.partition
      (Wooloo_mat.beyond (Wooloo_mat.north_of ~player_y mats))
      (Wooloo_flock.wool m)
  in
  ( image,
    ( (List.length in_pen, List.length at_mat),
      Wooloo_mat.south_of ~player_y mats <> [],
      Wooloo_mat.beside_or_ahead ~player_y mats ) )

let test_from_the_player _ =
  assert_that
    (List.map from_player pens)
    (equal_to
       ~printer:(fun l ->
         String.concat "\n"
           (List.map
              (fun (i, ((a, b), s, n)) ->
                Printf.sprintf "(%S, ((%d, %d), %b, %b));" i a b s n)
              l))
       [
         ("bales-far-from-west-wall.jpg", ((0, 1), false, false));
         ("bales-far.jpg", ((1, 3), false, false));
         ("bales-in-top-strip.jpg", ((3, 0), false, false));
         ("bales-near-mat.jpg", ((1, 2), false, true));
         ("cutscene-arrow-board.jpg", ((1, 0), false, true));
         ("cutscene-bales-low-angle.jpg", ((0, 3), false, true));
         ("cutscene-bales-over-mat.jpg", ((1, 0), false, true));
         ("lane-bright-dirt.jpg", ((0, 0), false, false));
         ("next-pen-dirt.jpg", ((2, 0), false, false));
         ("pen-done-at-mat.jpg", ((1, 4), false, true));
         ("pen-done-beside-mat.jpg", ((4, 0), false, true));
         ("previous-mat-below.jpg", ((0, 0), true, false));
         ("start-on-previous-mat.jpg", ((4, 0), false, true));
         ("walking-north-near-mat.jpg", ((1, 0), false, false));
         ("walking-north-to-mat.jpg", ((1, 1), false, false));
       ])

let () =
  run_test_tt_main
    ("wooloo_mat"
    >::: [
           "mat in view" >:: test_mat_in_view;
           "wool at the mat" >:: test_wool_at_the_mat;
           "from the player" >:: test_from_the_player;
         ])
