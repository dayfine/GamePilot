(* Sv_readers.Bare_patch on real pictures of the dip where a lawn of Area Zero
   ends and of the dirt path by a station, and of lawns, rock and trees
   without either; then on each with its colours shifted nine ways; and which
   of several patches it takes. *)
open OUnit2
open Matchers
open Sv_readers

type sight =
  | Bare of int * int  (** the columns the patch, or its part, lies between *)
  | Missed_patch  (** one is in the picture, and the reader does not see it *)
  | No_patch

let expected =
  [
    ("dip-far-left-corviknight", Bare (574, 707));
    ("dip-with-venomoth", Bare (930, 1200));
    ("dip-near-girafarig", Bare (904, 1280));
    ("dip-beside-tree", Bare (1162, 1369));
    ("rocky-ramp", Bare (946, 1919));
    (* The dirt path by Station 1, up on the left. *)
    ("venomoth-and-arven-leaping", Bare (0, 503));
    (* The larger of two parts: the player's head or a Pokémon is between. *)
    ("dip-behind-player", Bare (970, 1111));
    ("dip-behind-herd", Bare (987, 1176));
    (* A dirt path, seen up a slope, small behind a boulder or at the edge. *)
    ("girafarig-at-edge", Missed_patch);
    ("girafarig-straight-ahead", Missed_patch);
    ("none-boulder-shoulder", Missed_patch);
    ("talonflame-by-nemona", Missed_patch);
    ("lawn-below-ramp", No_patch);
    ("river-ahead", No_patch);
    ("open-meadow", No_patch);
    ("sunlit-meadow-open", No_patch);
    ("violet-level-meadow", No_patch);
    ("rock-wall-ahead", No_patch);
    (* In the same colours: a rock; a river's earth bank, steep as a wall. *)
    ("river-rock-wall", No_patch);
    ("boulder-face", No_patch);
    ("river-bed-sunlit-bank", No_patch);
    (* And a tree's trunk, in the last one the player's hair too. *)
    ("none-stream-subtitle", No_patch);
    ("raichu-before-rock", No_patch);
    ("girafarig-low-in-sun", No_patch);
    ("whole-tree-ahead", No_patch);
    ("girafarig-by-arven", No_patch);
  ]

let shifts = 9

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let pictures = fixture "bare-patch"
let shifted = fixture "bare-patch.shifted"
let name_of path = Filename.remove_extension (Filename.basename path)
let sight (path, _) = List.assoc (name_of path) expected
let read probes = Bare_patch.read { seq = 1; t_ms = 0.; probes }

let shown = function
  | None -> "no patch"
  | Some (b : Switch.Native_box.t) -> Printf.sprintf "%d to %d" b.x (b.x + b.w)

let middle left right = (left + right) / 2

let test_picture p =
  fst p >:: fun _ ->
  let seen = read (snd p) in
  match (sight p, seen) with
  | (Missed_patch | No_patch), _ -> assert_that seen is_none
  | Bare _, None -> assert_failure (shown seen)
  | Bare (left, right), Some box ->
      assert_that box.x
        (all_of
           [ ge (module Int_ord) (left - 5); le (module Int_ord) (left + 5) ]);
      assert_that (box.x + box.w)
        (all_of
           [ ge (module Int_ord) (right - 5); le (module Int_ord) (right + 5) ])

(* 60 columns are 2.7 degrees. *)
let middle_within = 60
let least_steady = 45

let middle_kept p =
  match (sight p, read (snd p)) with
  | Bare (left, right), Some b ->
      abs (middle b.x (b.x + b.w) - middle left right) <= middle_within
  | _ -> false

let is_bare p = match sight p with Bare _ -> true | _ -> false
let patches = List.filter is_bare shifted
let without = List.filter (fun p -> sight p = No_patch) shifted
let kept = List.length (List.filter middle_kept patches)
let read_without = List.filter (fun p -> Option.is_some (read (snd p))) without
let most_read_without = 4
let test_steady _ = assert_that kept (ge (module Int_ord) least_steady)

let test_none_when_shifted _ =
  assert_that (List.length read_without) (le (module Int_ord) most_read_without)

let test_every_picture _ =
  let n = List.length expected in
  assert_that (List.length pictures) (equal_to n);
  assert_that (List.length shifted) (equal_to (shifts * n))

let blob ?(fill = 0.5) x y w h : Wire.Blob_find.blob =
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

let of_blobs blobs = read [ ("sv.bare_patch", Wire.Find { blobs }) ]
let box x y w h = is_some_and (equal_to { Switch.Native_box.x; y; w; h })

let test_largest _ =
  let small = blob 100. 400. 300. 50. and large = blob 900. 400. 400. 50. in
  assert_that (of_blobs [ small; large ]) (box 900 400 400 50);
  assert_that (of_blobs [ large; small ]) (box 900 400 400 50);
  (* By what is bare in it, not by its box. *)
  let thin = blob ~fill:0.3 1400. 400. 500. 50. in
  assert_that (of_blobs [ large; thin ]) (box 900 400 400 50);
  assert_that (of_blobs []) is_none

let test_lies_flat _ =
  let upright = blob 100. 100. 269. 100. in
  let flat = blob 900.6 400.6 271.9 100.6 in
  assert_that (of_blobs [ upright ]) is_none;
  assert_that (of_blobs [ flat ]) (box 900 400 271 100);
  assert_that
    (of_blobs [ blob ~fill:1. 100. 100. 260. 100.; flat ])
    (box 900 400 271 100)

let print_headroom () =
  Printf.printf
    "bare-patch: with shifted colours the middle stays within %d pixels in %d \
     of %d pictures (%d held); %d of %d without one read one (%d allowed)\n\
     %!"
    middle_within kept (List.length patches) least_steady
    (List.length read_without) (List.length without) most_read_without

let () =
  print_headroom ();
  run_test_tt_main
    ("sv bare_patch"
    >::: [
           "every picture is there" >:: test_every_picture;
           "pictures" >::: List.map test_picture pictures;
           "most middles stay in shifted colours" >:: test_steady;
           "no patch in shifted colours" >:: test_none_when_shifted;
           "the largest patch" >:: test_largest;
           "a patch lies flat" >:: test_lies_flat;
           ( "nothing without the probe" >:: fun _ ->
             assert_that (read []) is_none );
         ])
