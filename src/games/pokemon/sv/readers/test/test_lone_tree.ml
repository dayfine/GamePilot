(* Sv_readers.Lone_tree on real pictures of Area Zero's trees far and near, in
   the sun and in shade, and of lawns and rock without one; then on each with
   its colours shifted nine ways; and which of several patches it takes. *)
open OUnit2
open Matchers
open Sv_readers

type sight =
  | Piece of int * int
      (** the columns the largest unbroken piece of the crown stands between *)
  | Either_tree of (int * int) list  (** any of these *)
  | Missed_tree  (** one is in the picture, and the reader does not see it *)
  | No_tree

let expected =
  [
    (* The whole crown, or all of it that is in the picture. *)
    ("far-from-riverbank", Piece (612, 1080));
    ("far-left-in-shade", Piece (111, 888));
    ("whole-tree-ahead", Piece (610, 1401));
    ("crown-over-middle", Piece (676, 1657));
    ("girafarig-by-arven", Piece (1056, 1509));
    ("raichu-before-rock", Piece (1200, 1560));
    ("none-ledge", Piece (788, 1296));
    (* Cut by the trunk or a branch: more leaves stand right of the piece. *)
    ("crown-left-of-trunk", Piece (841, 1198));
    ("cut-by-right-edge", Piece (1243, 1621));
    ("venomoth-and-item-beam", Piece (628, 1138));
    ("close-crown-overhead", Piece (1065, 1297));
    (* More leaves stand left of the piece. *)
    ("girafarig-straight-ahead", Piece (944, 1358));
    ("open-meadow", Either_tree [ (150, 609); (1824, 1920) ]);
    ("violet-level-meadow", Either_tree [ (276, 630); (1653, 1920) ]);
    (* Far off in haze; and from above, its crown against the lawn. *)
    ("lawn-below-ramp", Missed_tree);
    ("none-tree-close", Missed_tree);
    ("none-tree-above-view", No_tree);
    ("river-ahead", No_tree);
    ("slope-in-shade", No_tree);
    ("none-white-flowers", No_tree);
    ("rock-wall-ahead", No_tree);
    ("sunlit-meadow-open", No_tree);
  ]

let shifts = 9

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let pictures = fixture "lone-tree"
let shifted = fixture "lone-tree.shifted"
let name_of path = Filename.remove_extension (Filename.basename path)
let sight (path, _) = List.assoc (name_of path) expected
let read probes = Lone_tree.read { seq = 1; t_ms = 0.; probes }

let stands ?(within = 5) (left, right) (box : Switch.Native_box.t) =
  abs (box.x - left) <= within && abs (box.x + box.w - right) <= within

let shown = function
  | None -> "no tree"
  | Some (b : Switch.Native_box.t) -> Printf.sprintf "%d to %d" b.x (b.x + b.w)

let test_picture p =
  fst p >:: fun _ ->
  let seen = read (snd p) in
  let one_of places =
    assert_bool (shown seen)
      (Option.fold ~none:false
         ~some:(fun box -> List.exists (fun at -> stands at box) places)
         seen)
  in
  match sight p with
  | Piece (left, right) -> one_of [ (left, right) ]
  | Either_tree places -> one_of places
  | Missed_tree | No_tree -> assert_that seen is_none

let test_shifted_none p = fst p >:: fun _ -> assert_that (read (snd p)) is_none

(* Shifted colours can part a crown or join it to the lawn. *)
let left_edge_within = 100
let least_steady = 80

let left_edge_kept p =
  match (sight p, read (snd p)) with
  | Piece (left, _), Some box -> abs (box.x - left) <= left_edge_within
  | _ -> false

let crowns =
  List.filter
    (fun p -> match sight p with Piece _ -> true | _ -> false)
    shifted

let without_a_tree = List.filter (fun p -> sight p = No_tree) shifted
let kept = List.length (List.filter left_edge_kept crowns)
let test_most_steady _ = assert_that kept (ge (module Int_ord) least_steady)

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

let lawn = blob ~fill:0.9 0. 400. 1920. 680.

let read_patches ?(solid = []) patches =
  read
    [
      ("sv.lone_tree.patches", Wire.Find { blobs = patches });
      ("sv.lone_tree.solid", Wire.Find { blobs = solid });
    ]

let starts_at x read =
  assert_that
    (Option.map (fun (b : Switch.Native_box.t) -> b.x) read)
    (is_some_and (equal_to x))

let small = blob 100. 50. 200. 100.
let large = blob 900. 300. 400. 200.

let test_largest_but_the_lawn _ =
  starts_at 900 (read_patches [ small; lawn; large ]);
  assert_that
    (read_patches [ small; lawn; large ])
    (equal_to (Some { Switch.Native_box.x = 900; y = 300; w = 400; h = 200 }));
  assert_that (read_patches [ lawn ]) is_none;
  assert_that (read_patches []) is_none

let test_above_the_waist _ =
  let ending y = blob 900. (y -. 200.) 400. 200. in
  starts_at 900 (read_patches [ lawn; small; ending 750. ]);
  starts_at 100 (read_patches [ lawn; small; ending 751. ])

(* [large] has 40,000 pixels: two solid parts of it hold 31,600 or 32,400. *)
let test_not_smooth _ =
  let parts fill =
    [ blob ~fill 900. 300. 200. 100.; blob ~fill 1100. 400. 200. 100. ]
  in
  let read solid = read_patches ~solid [ lawn; small; large ] in
  starts_at 900 (read (parts 0.79));
  starts_at 100 (read (parts 0.81));
  (* What is solid beside a patch says nothing of it. *)
  let beside x y = starts_at 900 (read [ blob ~fill:1. x y 400. 200. ]) in
  beside 1200. 300.;
  beside 600. 300.;
  beside 900. 60.;
  beside 900. 510.

let print_headroom () =
  Printf.printf
    "lone-tree: with shifted colours the crown's left edge stays within %d \
     pixels in %d of %d pictures (%d held)\n\
     %!"
    left_edge_within kept (List.length crowns) least_steady

let () =
  print_headroom ();
  run_test_tt_main
    ("sv lone_tree"
    >::: [
           "every picture is there" >:: test_every_picture;
           "pictures" >::: List.map test_picture pictures;
           "no tree in shifted colours"
           >::: List.map test_shifted_none without_a_tree;
           "most crowns stay in shifted colours" >:: test_most_steady;
           "the largest patch but the lawn" >:: test_largest_but_the_lawn;
           "a crown is above the waist" >:: test_above_the_waist;
           "a smooth patch is no tree" >:: test_not_smooth;
           ( "nothing without the probes" >:: fun _ ->
             assert_that (read []) is_none );
         ])
