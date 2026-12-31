(* Sv_readers.Station_huts on real pictures of the huts of Research Stations 2
   and 3 far and near, in the sun and in shade, behind lawn that a near rock
   hides, Scarlet and Violet, and on rocks, cliffs, cliff behind a fence, mist,
   other station walls and menus; then on each with its colours shifted nine
   ways. Each picture is probed near the grass edge found in it. *)
open OUnit2
open Matchers
open Sv_readers

type sight =
  | Huts of int * int
      (** they stand between these columns, and the reader sees them *)
  | Missed_huts  (** in sight, but the reader does not see them *)
  | No_huts

let expected =
  [
    ("far-over-dark-ridge", Huts (870, 1086));
    ("beside-tree", Huts (846, 1125));
    ("at-cliff-foot", Huts (600, 1089));
    ("close-from-below", Huts (540, 1434));
    ("q-dark-rock", Huts (309, 705));
    ("none-run-pack-arm-up", Huts (765, 1920));
    ("raichu-downhill", Huts (706, 1360));
    ("raichu-far-shade", Huts (1050, 1360));
    ("venomoth-and-chansey", Huts (920, 1245));
    ("none-nemona-near-shoes", Huts (1200, 1890));
    ("open-meadow", Huts (1029, 1386));
    ("violet-level-meadow", Huts (1040, 1365));
    ("station-2-from-lawn", Huts (503, 998));
    ("station-2-from-terrace", Huts (514, 756));
    ("station-2-over-sunlit-lawn", Huts (618, 997));
    ("station-2-near", Huts (980, 1680));
    ("station-3-past-the-tree", Huts (1370, 1690));
    ("rock-hides-lawn-before-huts", Huts (393, 497));
    ("rock-beside-lawn-before-huts", Huts (240, 373));
    ("over-shaded-lawn", Huts (430, 612));
    ("girafarig-low-in-sun", Missed_huts);
    ("venomoth-and-arven-leaping", Missed_huts);
    ("venomoth-before-station", Missed_huts);
    ("none-pale-cliff-foot", No_huts);
    ("none-cliff-behind-fence", No_huts);
    ("none-cliff-close-behind-fence", No_huts);
    ("none-shaded-cliff-over-lawn", No_huts);
    ("none-rocks-across-river", No_huts);
    ("none-boulder-and-bush", No_huts);
    ("none-boulders-by-waterfall", No_huts);
    ("none-waterfall-mist", No_huts);
    ("q-cliff-grey", No_huts);
    ("battle-menu", No_huts);
    ("shaded-cliff", No_huts);
    ("nurse-menu-cancel", No_huts);
    ("none-river", No_huts);
    ("none-station-door-from-lawn", No_huts);
    ("none-station-wall-from-lawn", No_huts);
    ("none-white-flowers", No_huts);
    ("two-venomoths-by-waterfall", No_huts);
    ("boulder-center", No_huts);
    ("cave-wall-ahead", No_huts);
    ("river-rock-wall", No_huts);
    ("rock-wall-ahead", No_huts);
    ("sunlit-meadow-open", No_huts);
  ]

let shifts = 9

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let pictures = fixture "station-huts"
let shifted = fixture "station-huts.shifted"
let name_of path = Filename.remove_extension (Filename.basename path)
let sight (path, _) = List.assoc (name_of path) expected
let picture probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let read (_, probes) =
  let m = picture probes in
  Option.bind (Grass_edge.line m) (fun line -> Station_huts.read line m)

(* Edges are read a pixel or two off. *)
let slack = 3

let lies_between (left, right) =
  is_some_and (fun (row : Station_huts.row) ->
      assert_that row.box.x (ge (module Int_ord) (left - slack));
      assert_that (row.box.x + row.box.w) (le (module Int_ord) (right + slack)))

let test_picture p =
  fst p >:: fun _ ->
  match sight p with
  | Huts (left, right) -> assert_that (read p) (lies_between (left, right))
  | Missed_huts | No_huts -> assert_that (read p) is_none

(* With shifted colours huts may go unseen; what is seen is still huts. *)
let test_shifted p =
  fst p >:: fun _ ->
  match (sight p, read p) with
  | Huts (left, right), (Some _ as row) ->
      assert_that row (lies_between (left, right))
  | (Missed_huts | No_huts), row ->
      assert_that (Option.is_some row) (equal_to ~printer:string_of_bool false)
  | Huts _, None -> ()

let shifted_huts =
  List.filter
    (fun p -> match sight p with Huts _ -> true | _ -> false)
    shifted

let seen_shifted = List.filter_map read shifted_huts
let least_seen_shifted = 135

let test_most_seen_shifted _ =
  assert_that (List.length seen_shifted)
    (ge (module Int_ord) least_seen_shifted)

let test_every_picture _ =
  let n = List.length expected in
  assert_that (List.length pictures) (equal_to n);
  assert_that (List.length shifted) (equal_to (shifts * n))

let quad left right : Wire.Upright_quads.quad =
  {
    left;
    right;
    top = (400., 400.);
    bottom = (500., 500.);
    level = 100;
    fit = 0.9;
    over = Some 0.;
  }

let level_edge = [ (0., 500.); (1920., 500.) ]

let read_quads quads =
  Station_huts.read level_edge
    (picture [ (Station_huts.probe_id, Wire.Upright_quads quads) ])

let panels_read quads =
  Option.fold ~none:0
    ~some:(fun (row : Station_huts.row) -> List.length row.panels)
    (read_quads quads)

let a = quad 100. 180.
let b = quad 190. 270.
let c = quad 280. 360.
let reads quads n = assert_that (panels_read quads) (equal_to n)

let test_rows _ =
  reads [ a ] 0;
  reads [ c; a; b ] 3;
  reads [ quad 600. 680.; quad 690. 770.; c; a; b ] 3

(* Each pair is one that just makes a row and one that just does not. *)
let test_joined _ =
  let gap g = quad (180. +. g) (260. +. g) in
  reads [ a; gap 103. ] 2;
  reads [ a; gap 105. ] 0;
  reads [ a; gap (-3.) ] 2;
  reads [ a; gap (-5.) ] 0;
  reads [ a; quad 190. 231. ] 2;
  reads [ a; quad 190. 229. ] 0;
  let top y = { b with top = (y, 400.) } in
  reads [ a; top 411. ] 2;
  reads [ a; top 413. ] 0;
  let bottom y = { b with bottom = (y, 500.) } in
  reads [ a; bottom 489. ] 2;
  reads [ a; bottom 487. ] 0;
  let twice_as_high = { a with top = (200., 400.) } in
  let up_to far = { b with top = (400., far) } in
  reads [ twice_as_high; up_to 398. ] 2;
  reads [ twice_as_high; up_to 405. ] 0;
  (* The smaller panel's height sets how far apart the corners may be. *)
  let smaller foot = { b with top = (400., 370.); bottom = (foot, 500.) } in
  reads [ twice_as_high; smaller 489. ] 2;
  reads [ twice_as_high; smaller 485. ] 0

let test_which_row _ =
  let left_of quads =
    Option.map (fun (r : Station_huts.row) -> r.box.x) (read_quads quads)
  in
  let starts_at x quads =
    assert_that (left_of quads) (is_some_and (equal_to x))
  in
  let wide = [ quad 600. 690.; quad 700. 790. ] in
  starts_at 600 (a :: b :: wide);
  starts_at 100 (a :: b :: c :: wide);
  starts_at 100 [ a; quad 105. 180.; b ];
  (* Two rows of two that share their last panel: a higher left end joins only
     [upper], a lower one only [lower]. *)
  let left_top y q = { q with Wire.Upright_quads.top = (y, 400.) } in
  let right_top y q = { q with Wire.Upright_quads.top = (400., y) } in
  let upper = left_top 391. (quad 200. 280.)
  and lower = left_top 418. (quad 190. 270.) in
  starts_at 100
    [ a; right_top 409. (quad 110. 180.); lower; upper; quad 290. 370. ]

let test_on_the_grass _ =
  let moved y (q : Wire.Upright_quads.quad) =
    { q with top = (400. +. y, 400. +. y); bottom = (500. +. y, 500. +. y) }
  in
  let row y = List.map (moved y) [ a; b ] in
  reads (row (-29.)) 2;
  reads (row (-31.)) 0;
  reads (row 29.) 2;
  reads (row 31.) 0;
  let low top =
    let narrow = [ quad 100. 140.; quad 150. 190. ] in
    List.map (fun q -> { q with Wire.Upright_quads.top }) narrow
  in
  reads (low (460., 460.)) 2;
  reads (low (462., 462.)) 0;
  let under share =
    [ { a with over = Some share }; { b with over = Some 0. } ]
  in
  reads (under 0.98) 2;
  reads (under 1.) 0

let test_no_wider_than_tall _ =
  let two width = [ quad 100. (100. +. width); quad 230. (230. +. width) ] in
  reads (two 114.) 2;
  reads (two 116.) 0;
  reads (a :: b :: two 116.) 2

let test_degrees_right _ =
  let degrees left right =
    Option.map Station_huts.degrees_right
      (read_quads [ quad left (left +. 80.); quad (right -. 80.) right ])
  in
  let near d = is_some_and (float_equal ~epsilon:0.1 d) in
  assert_that (degrees 870. 1050.) (near 0.);
  assert_that (degrees 1670. 1850.) (near 32.4);
  assert_that (degrees 70. 250.) (near (-32.4))

let test_grass_over_asked _ =
  let asked p =
    match List.assoc_opt Station_huts.probe_id (snd p) with
    | Some (Wire.Upright_quads quads) ->
        List.for_all
          (fun (q : Wire.Upright_quads.quad) -> Option.is_some q.over)
          quads
    | _ -> true
  in
  assert_that (List.filter (fun p -> not (asked p)) pictures) is_empty

let test_no_probe _ =
  assert_that (Station_huts.read level_edge (picture [])) is_none

(* How far the direction read is from the middle of the huts themselves: walls
   that are not read pull it aside. *)
let degrees_off p =
  match (sight p, read p) with
  | Huts (left, right), Some row ->
      let box = { row.box with x = left; w = right - left } in
      let huts = Station_huts.degrees_right { row with box } in
      Some (Float.abs (Station_huts.degrees_right row -. huts))
  | _ -> None

let print_directions () =
  let off = List.filter_map degrees_off pictures in
  let within = List.filter (fun d -> d <= 5.) off in
  Printf.printf
    "station-huts: the direction is within 5 degrees of the huts' middle in %d \
     of %d pictures, %.0f off at most\n\
     %!"
    (List.length within) (List.length off)
    (List.fold_left Float.max 0. off)

let print_headroom () =
  let panels =
    List.concat_map (fun (r : Station_huts.row) -> r.panels) seen_shifted
  in
  let worst pick keep start =
    List.fold_left (fun w q -> pick w (keep q)) start panels
  in
  let fit = worst Float.min (fun q -> q.fit) 1. in
  let over = worst Float.max (fun q -> Option.value ~default:1. q.over) 0. in
  Printf.printf
    "station-huts: with shifted colours %d of %d pictures of huts are seen (%d \
     held), the weakest panel fits %.2f (0.75 needed), at most %.2f grass over \
     one (a row's mean under 0.5 needed)\n\
     %!"
    (List.length seen_shifted) (List.length shifted_huts) least_seen_shifted fit
    over

let () =
  print_headroom ();
  print_directions ();
  run_test_tt_main
    ("sv station_huts"
    >::: [
           "every picture is there" >:: test_every_picture;
           "a row of panels" >:: test_rows;
           "panels joined side by side" >:: test_joined;
           "the longest row, then the widest" >:: test_which_row;
           "panels standing where the grass ends" >:: test_on_the_grass;
           "panels no wider than tall" >:: test_no_wider_than_tall;
           "the direction to their middle" >:: test_degrees_right;
           "the probe tells the grass over a panel" >:: test_grass_over_asked;
           "nothing without the probe" >:: test_no_probe;
           "most are seen in shifted colours" >:: test_most_seen_shifted;
           "pictures" >::: List.map test_picture pictures;
           "shifted colours" >::: List.map test_shifted shifted;
         ])
