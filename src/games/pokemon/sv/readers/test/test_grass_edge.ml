(* Sv_readers.Grass_edge on real pictures of Area Zero in the sun and in shade,
   Scarlet and Violet, and on battles, menus, a dialog and rooms; then on each
   with its colours shifted nine ways. *)
open OUnit2
open Matchers
open Sv_readers

type picture = {
  edge : float option;
  steady : bool;
      (** the edge holds with shifted colours; not where rocks and trees stand
          in the grass, or a dark room turns green *)
}

let grass ?(steady = true) edge = { edge = Some edge; steady }
let no_grass ?(steady = true) () = { edge = None; steady }

let expected =
  [
    ("q-dark-rock", grass 609.);
    ("girafarig-low-in-sun", grass 627.);
    ("raichu-downhill", grass 463.);
    ("raichu-far-shade", grass 198.);
    ("venomoth-and-arven-leaping", grass 296.);
    ("venomoth-and-chansey", grass 321.);
    ("open-meadow", grass 276.);
    ("violet-level-meadow", grass 312.);
    ("none-white-flowers", grass 512.);
    ("battle-menu", grass 436.);
    ("shaded-cliff", grass 753.);
    ("rock-wall-ahead", grass 603.);
    ("sunlit-meadow-open", grass 0.);
    ("venomoth-before-station", grass 126.);
    ("none-run-pack-arm-up", grass 627.);
    ("q-cliff-grey", grass 624. ~steady:false);
    ("two-venomoths-by-waterfall", grass 408. ~steady:false);
    (* Plants behind the counter. *)
    ("nurse-menu-cancel", grass 656. ~steady:false);
    ("none-river", no_grass ());
    ("none-battle-hp", no_grass ~steady:false ());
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

let pictures = fixture "grass-edge"
let shifted = fixture "grass-edge.shifted"
let name_of path = Filename.remove_extension (Filename.basename path)
let wanted path = List.assoc (name_of path) expected
let read probes = Grass_edge.read { seq = 1; t_ms = 0.; probes }

let same_edge ~within wanted edge =
  match wanted with
  | None -> assert_that edge is_none
  | Some there ->
      assert_that edge (is_some_and (float_equal ~epsilon:within there))

let test_picture (path, probes) =
  path >:: fun _ -> same_edge ~within:3. (wanted path).edge (read probes)

(* 3.2 degrees at the picture's middle. *)
let edge_moves_at_most = 70.
let steady_shifted = List.filter (fun (path, _) -> (wanted path).steady) shifted

let test_shifted (path, probes) =
  path >:: fun _ ->
  same_edge ~within:edge_moves_at_most (wanted path).edge (read probes)

let test_every_picture _ =
  let n = List.length expected in
  let count = equal_to ~printer:string_of_int in
  assert_that (List.length pictures) (count n);
  assert_that (List.length shifted) (count (shifts * n))

let test_no_probes _ = assert_that (read []) is_none

let test_degrees _ =
  let near = float_equal ~epsilon:0.01 in
  assert_that (Grass_edge.degrees_below 540.) (near 0.);
  assert_that (Grass_edge.degrees_below 0.) (near (-23.2))

let print_headroom () =
  let moved (path, probes) =
    match ((wanted path).edge, read probes) with
    | Some a, Some b -> Float.abs (a -. b)
    | _ -> 0.
  in
  let most =
    List.fold_left (fun m p -> Float.max m (moved p)) 0. steady_shifted
  in
  Printf.printf
    "grass-edge: with shifted colours the edge moves %.0f px at most in %d \
     steady pictures (%.0f held)\n\
     %!"
    most
    (List.length steady_shifted)
    edge_moves_at_most

let () =
  print_headroom ();
  run_test_tt_main
    ("sv grass_edge"
    >::: [
           "every picture is there" >:: test_every_picture;
           "nothing without the probes" >:: test_no_probes;
           "degrees" >:: test_degrees;
           "pictures" >::: List.map test_picture pictures;
           "shifted colours" >::: List.map test_shifted steady_shifted;
         ])
