(* Sv_readers.Grass_edge and Station_huts on real pictures of Area Zero in the
   sun and in shade, Scarlet and Violet, and on battles, menus, a dialog and
   rooms; then on each with its colours shifted nine ways. With shifted colours
   the huts are often missed, so what is held there is that nothing else is
   taken for them. *)
open OUnit2
open Matchers
open Sv_readers

type huts = {
  middle : float;  (** where the reader has the row's middle *)
  between : float * float;  (** the columns the huts take up, by eye *)
}

type picture = {
  edge : float option;
  steady : bool;
      (** the edge holds with shifted colours; not where rocks and trees stand
          in the grass, or a dark room turns green *)
  huts : huts option;
}

let huts middle left right = Some { middle; between = (left, right) }
let grass ?(steady = true) ?huts edge = { edge = Some edge; steady; huts }
let no_grass ?(steady = true) ?huts () = { edge = None; steady; huts }

let expected =
  [
    ("none-battle-hp", no_grass ~steady:false ?huts:(huts 524. 320. 726.) ());
    ("q-dark-rock", grass 609. ?huts:(huts 506. 306. 706.));
    ("girafarig-low-in-sun", grass 627. ?huts:(huts 973. 850. 1095.));
    ("raichu-downhill", grass 463. ?huts:(huts 1222. 714. 1368.));
    ("raichu-far-shade", grass 198. ?huts:(huts 1260. 990. 1368.));
    ("venomoth-and-arven-leaping", grass 296. ?huts:(huts 1134. 963. 1305.));
    ("venomoth-and-chansey", grass 321. ?huts:(huts 1136. 828. 1251.));
    ("open-meadow", grass 276. ?huts:(huts 1265. 960. 1395.));
    ("violet-level-meadow", grass 312. ?huts:(huts 1254. 900. 1368.));
    ("none-white-flowers", grass 512.);
    ("none-battle-menu", grass 436.);
    ("none-shaded-cliff", grass 753.);
    ("rock-wall-ahead", grass 603.);
    ("sunlit-meadow-open", grass 0.);
    (* Huts so near that the picture's top cuts them: missed. *)
    ("venomoth-before-station", grass 126.);
    ("none-run-pack-arm-up", grass 627.);
    ("q-cliff-grey", grass 624. ~steady:false);
    ("two-venomoths-by-waterfall", grass 408. ~steady:false);
    (* Plants behind the counter. *)
    ("nurse-menu-cancel", grass 656. ~steady:false);
    ("none-river", no_grass ());
    ("none-station-door-from-lawn", no_grass ~steady:false ());
    ("none-station-hall", no_grass ~steady:false ());
    ("cave-wall-ahead", no_grass ~steady:false ());
    ("at-sea-small", no_grass ~steady:false ());
    ("auto-heal-card-page-2", no_grass ());
    ("autosave-on-zh-Hant", no_grass ());
    ("evolution-forget-list", no_grass ());
    ("clavell-outside-printing", no_grass ());
  ]

let shifts = 9

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let pictures = fixture "station-huts"
let shifted = fixture "station-huts.shifted"
let name_of path = Filename.remove_extension (Filename.basename path)
let wanted path = List.assoc (name_of path) expected
let frame probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let read probes =
  let m = frame probes in
  let edge = Grass_edge.read m in
  (edge, Station_huts.read m ~edge)

let middle (h : Station_huts.t) = (h.left +. h.right) /. 2.
let near ~within = Option.map (fun v -> float_equal ~epsilon:within v)

let same_edge ~within wanted edge =
  match near ~within wanted with
  | None -> assert_that edge is_none
  | Some there -> assert_that edge (is_some_and there)

let test_picture (path, probes) =
  path >:: fun _ ->
  let want = wanted path in
  let edge, found = read probes in
  same_edge ~within:3. want.edge edge;
  match want.huts with
  | None -> assert_that (Option.map middle found) is_none
  | Some h ->
      assert_that (Option.map middle found)
        (is_some_and (float_equal ~epsilon:3. h.middle))

let on_the_huts want found =
  match (want.huts, found) with
  | _, None -> true
  | None, Some _ -> false
  | Some { between = left, right; _ }, Some h ->
      middle h > left && middle h < right

(* 12 more blue gives this grey cliff the walls' and the stripe's colours. *)
let taken_for_huts = [ "bplus12/images/curious-mark/q-cliff-grey.jpg" ]

(* 3.2 degrees at the picture's middle. *)
let edge_moves_at_most = 70.

let test_shifted (path, probes) =
  path >:: fun _ ->
  let want = wanted path in
  let edge, found = read probes in
  if want.steady then same_edge ~within:edge_moves_at_most want.edge edge;
  assert_that (on_the_huts want found)
    (equal_to ~printer:string_of_bool (not (List.mem path taken_for_huts)))

let with_huts = List.filter (fun (path, _) -> (wanted path).huts <> None)

let found_in pictures =
  List.length
    (List.filter
       (fun (_, probes) -> snd (read probes) <> None)
       (with_huts pictures))

let test_every_picture _ =
  let n = List.length expected in
  let count = equal_to ~printer:string_of_int in
  assert_that (List.length pictures) (count n);
  assert_that (List.length shifted) (count (shifts * n));
  assert_that (found_in shifted) (count 48)

let test_no_probes _ =
  let edge, found = read [] in
  assert_that edge is_none;
  assert_that found is_none

let test_degrees _ =
  let near = float_equal ~epsilon:0.01 in
  assert_that (Grass_edge.degrees_below 540.) (near 0.);
  assert_that (Grass_edge.degrees_below 0.) (near (-23.2));
  let huts =
    {
      Station_huts.left = 1180.;
      right = 1240.;
      top = 400.;
      feet = 460.;
      walls = 3;
    }
  in
  assert_that (Station_huts.degrees_right huts) (near 11.22)

let print_headroom () =
  let moved (path, probes) =
    match (wanted path, fst (read probes)) with
    | { edge = Some a; steady = true; _ }, Some b -> Float.abs (a -. b)
    | _ -> 0.
  in
  let most = List.fold_left (fun m p -> Float.max m (moved p)) 0. shifted in
  Printf.printf
    "station-huts: huts found in %d of %d pictures of them, with shifted \
     colours in %d of %d; a steady edge moves %.0f px at most (%.0f held)\n\
     %!"
    (found_in pictures)
    (List.length (with_huts pictures))
    (found_in shifted)
    (List.length (with_huts shifted))
    most edge_moves_at_most

let () =
  print_headroom ();
  run_test_tt_main
    ("sv grass_edge and station_huts"
    >::: [
           "every picture is there" >:: test_every_picture;
           "nothing without the probes" >:: test_no_probes;
           "degrees" >:: test_degrees;
           "pictures" >::: List.map test_picture pictures;
           "shifted colours" >::: List.map test_shifted shifted;
         ])
