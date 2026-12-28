(* Sv_readers.Grass_ahead on real pictures of Area Zero's grass, gravel and rock
   in sun and shade; then on each with its colours shifted nine ways; and which
   boxes a direction takes. *)
open OUnit2
open Matchers
open Sv_readers

type shares = { left : float; ahead : float; right : float }
(** The shares 25 degrees left, ahead and 25 degrees right. *)

let side = 25.
let shares left ahead right = { left; ahead; right }

let expected =
  [
    ("slope-in-shade", shares 0.94 0.87 0.75);
    ("river-ahead", shares 0. 0. 0.);
    ("lawn-by-huts", shares 0.93 0.82 0.98);
    ("rim-above-cliff", shares 0.95 0.82 0.96);
    ("rocky-ramp", shares 0. 0.02 0.);
    (* Grass beyond the gravel, rock at the left. *)
    ("ramp-grass-patch", shares 0.22 0.82 0.89);
    ("lawn-below-ramp", shares 0.73 0.73 0.99);
    ("shaded-cliff", shares 0. 0. 0.);
    ("none-river", shares 0. 0. 0.);
    ("none-station-hall", shares 0. 0.13 0.);
    ("none-white-flowers", shares 0.95 0.78 0.73);
    ("raichu-downhill", shares 0.95 0.71 0.97);
    ("raichu-far-shade", shares 0.65 0.74 1.);
    ("cave-wall-ahead", shares 0.6 0.08 0.13);
    ("open-meadow", shares 0.93 0.78 1.);
    ("rock-wall-ahead", shares 0. 0.03 0.38);
    ("sunlit-meadow-open", shares 0.97 0.88 1.);
    ("violet-level-meadow", shares 0.99 0.78 1.);
  ]

(* Indoors and in a dark cave a shift turns walls green. *)
let not_steady = [ "none-station-hall"; "cave-wall-ahead" ]
let shifts = 9

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let pictures = fixture "grass-ahead"
let shifted = fixture "grass-ahead.shifted"
let name_of path = Filename.remove_extension (Filename.basename path)
let steady (path, _) = not (List.mem (name_of path) not_steady)
let read probes = Grass_ahead.read { seq = 1; t_ms = 0.; probes }

let share_toward probes degrees =
  Option.bind (read probes) (fun t -> Grass_ahead.toward t degrees)

let near ?(within = 0.01) share =
  is_some_and (float_equal ~epsilon:within share)

let test_picture (path, probes) =
  path >:: fun _ ->
  let wanted = List.assoc (name_of path) expected in
  assert_that (share_toward probes (-.side)) (near wanted.left);
  assert_that (share_toward probes 0.) (near wanted.ahead);
  assert_that (share_toward probes side) (near wanted.right)

let moves_at_most = 0.1

let test_shifted (path, probes) =
  path >:: fun _ ->
  let wanted = List.assoc (name_of path) expected in
  assert_that (share_toward probes 0.) (near ~within:moves_at_most wanted.ahead)

let test_every_picture _ =
  let n = List.length expected in
  let count = equal_to ~printer:string_of_int in
  assert_that (List.length pictures) (count n);
  assert_that (List.length shifted) (count (shifts * n))

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

(* Only the boxes numbered so are grass, from the picture's left. *)
let grass_in numbers =
  let blob : Wire.Blob_find.blob =
    {
      filter = 0;
      x = 0.;
      y = 0.;
      w = 96.;
      h = 153.;
      fill = 1.;
      stray = None;
      score = None;
      overlap = None;
      ground = None;
    }
  in
  List.mapi
    (fun i (p : Wire.probe_spec) ->
      let blobs = if List.mem i numbers then [ blob ] else [] in
      (p.id, Wire.Find { blobs }))
    (Grass_ahead.probes ~picture)

let test_directions _ =
  let right_half = grass_in (List.init 10 (fun i -> i + 10)) in
  assert_that (share_toward right_half 0.) (near 0.5);
  assert_that (share_toward right_half side) (near 1.);
  assert_that (share_toward right_half (-.side)) (near 0.);
  (* 25 degrees right is .806 of the picture's width: .726 to .886. *)
  assert_that (share_toward (grass_in [ 14 ]) side) (near 0.15);
  assert_that (share_toward (grass_in [ 16 ]) side) (near 0.31);
  assert_that (share_toward (grass_in [ 18 ]) side) (near 0.)

let test_out_of_the_picture _ =
  let all = grass_in (List.init 20 Fun.id) in
  assert_that (share_toward all 36.) (near 1.);
  assert_that (share_toward all 39.) is_none;
  assert_that (share_toward all (-39.)) is_none

let test_missing_probe _ =
  assert_that (read []) is_none;
  assert_that (read (List.tl (grass_in []))) is_none

let print_headroom () =
  let moved (path, probes) =
    let wanted = List.assoc (name_of path) expected in
    match share_toward probes 0. with
    | Some share -> Float.abs (share -. wanted.ahead)
    | None -> 1.
  in
  let most =
    List.fold_left
      (fun most p -> Float.max most (moved p))
      0.
      (List.filter steady shifted)
  in
  Printf.printf
    "grass-ahead: with shifted colours the share ahead moves %.2f at most \
     (%.2f held)\n\
     %!"
    most moves_at_most

let () =
  print_headroom ();
  run_test_tt_main
    ("sv grass_ahead"
    >::: [
           "every picture is there" >:: test_every_picture;
           "directions" >:: test_directions;
           "out of the picture" >:: test_out_of_the_picture;
           "nothing with a probe missing" >:: test_missing_probe;
           "pictures" >::: List.map test_picture pictures;
           "shifted colours"
           >::: List.map test_shifted (List.filter steady shifted);
         ])
