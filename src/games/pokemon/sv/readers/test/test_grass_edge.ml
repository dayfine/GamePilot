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
    ("station-2-from-lawn", grass 450.);
    (* Gravel at the player's feet. *)
    ("station-2-from-terrace", grass 662. ~steady:false);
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

(* The line at a column mid-picture, where the player stands in most of these;
   station-2-from-terrace shows no player. *)
let mid_picture_x = 973.

let row_mid_picture =
  [
    ("battle-menu", 454.);
    ("none-white-flowers", 540.);
    ("station-2-from-lawn", 478.);
    ("station-2-from-terrace", 648.);
    (* No grass there: the row between the columns beside it. *)
    ("nurse-menu-cancel", 558.);
    (* The player hides the edge, about 600 by eye. *)
    ("girafarig-low-in-sun", 978.);
    (* The top of a tree at the lawn's end; the lawn ends at about 267, 141 and
       268 by eye. *)
    ("open-meadow", 201.);
    ("raichu-far-shade", 54.);
    ("violet-level-meadow", 189.);
  ]

let line probes = Grass_edge.line { seq = 1; t_ms = 0.; probes }

let test_line (path, probes) =
  path >:: fun _ ->
  match (line probes, List.assoc_opt (name_of path) row_mid_picture) with
  | Some line, Some row ->
      assert_that
        (Grass_edge.row_at line mid_picture_x)
        (is_some_and (float_equal ~epsilon:3. row))
  | line, _ ->
      assert_that (Option.is_some line)
        (equal_to ~printer:string_of_bool (Option.is_some (wanted path).edge))

(* How many of the line's columns move further than [edge_moves_at_most] in one
   shift or another, or lose the line: at trees, at rocks and bodies in the grass, and where the
   ground behind them is green in some. *)
let columns_that_jump =
  [
    ("q-cliff-grey", 22);
    ("q-dark-rock", 5);
    ("battle-menu", 3);
    ("shaded-cliff", 5);
    ("station-2-from-lawn", 3);
    ("station-2-from-terrace", 13);
    ("nurse-menu-cancel", 26);
    ("girafarig-low-in-sun", 29);
    ("none-white-flowers", 0);
    ("raichu-downhill", 11);
    ("raichu-far-shade", 9);
    ("two-venomoths-by-waterfall", 19);
    ("venomoth-and-arven-leaping", 19);
    ("venomoth-and-chansey", 12);
    ("venomoth-before-station", 19);
    ("open-meadow", 11);
    ("rock-wall-ahead", 5);
    ("sunlit-meadow-open", 12);
    ("violet-level-meadow", 8);
    ("none-run-pack-arm-up", 14);
  ]

(* Mid-picture the line jumps only where the player hides the edge, under huts
   with plants on their walls, and in a room. *)
let jumps_mid_picture =
  [
    "shaded-cliff";
    "raichu-downhill";
    "girafarig-low-in-sun";
    "none-run-pack-arm-up";
    "nurse-menu-cancel";
  ]

(* The line's points with the furthest each moves in the shifted copies,
   endlessly far where a copy has no line. *)
let moves (path, probes) =
  let copies =
    List.filter_map
      (fun (copy, probes) ->
        if name_of copy = name_of path then
          Some (Option.value ~default:[] (line probes))
        else None)
      shifted
  in
  let furthest (x, y) =
    let moved copy =
      match Grass_edge.row_at copy x with
      | Some row -> Float.abs (row -. y)
      | None -> Float.infinity
    in
    (x, List.fold_left Float.max 0. (List.map moved copies))
  in
  List.map furthest (Option.value ~default:[] (line probes))

let holds (_, moved) = moved <= edge_moves_at_most

let test_shifted_line ((path, _) as picture) =
  path >:: fun _ ->
  let name = name_of path in
  let moves = moves picture in
  let jumping = List.filter (fun column -> not (holds column)) moves in
  let count = equal_to ~printer:string_of_int in
  assert_that (List.length jumping)
    (count (Option.value ~default:0 (List.assoc_opt name columns_that_jump)));
  assert_that
    (List.exists (fun (x, _) -> x = mid_picture_x) jumping)
    (equal_to ~printer:string_of_bool (List.mem name jumps_mid_picture))

(* The probe gives a column's grass in no promised order. *)
let test_any_order _ =
  let reversed (id, result) =
    match result with
    | Wire.Find { blobs } -> (id, Wire.Find { blobs = List.rev blobs })
    | other -> (id, other)
  in
  let same_line (_, probes) =
    let as_probed = Option.value ~default:[] (line probes) in
    assert_that
      (line (List.map reversed probes))
      (if as_probed = [] then is_none else is_some_and (equal_to as_probed))
  in
  List.iter same_line pictures

let test_row_at _ =
  let row = Grass_edge.row_at [ (100., 500.); (200., 600.) ] in
  let near y = is_some_and (float_equal ~epsilon:0.01 y) in
  assert_that (row 0.) (near 500.);
  assert_that (row 125.) (near 525.);
  assert_that (row 300.) (near 600.);
  assert_that (Grass_edge.row_at [] 100.) is_none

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

let print_line_headroom () =
  let columns = List.concat_map moves pictures in
  let held = List.filter holds columns in
  Printf.printf
    "grass-edge: with shifted colours %d of the line's %d columns hold, moving \
     %.0f px at most (%.0f allowed)\n\
     %!"
    (List.length held) (List.length columns)
    (List.fold_left (fun m (_, moved) -> Float.max m moved) 0. held)
    edge_moves_at_most

let () =
  print_headroom ();
  print_line_headroom ();
  run_test_tt_main
    ("sv grass_edge"
    >::: [
           "every picture is there" >:: test_every_picture;
           "nothing without the probes" >:: test_no_probes;
           "degrees" >:: test_degrees;
           "a line's row" >:: test_row_at;
           "grass in any order" >:: test_any_order;
           "the line" >::: List.map test_line pictures;
           "pictures" >::: List.map test_picture pictures;
           "shifted colours" >::: List.map test_shifted steady_shifted;
           "the line in shifted colours"
           >::: List.map test_shifted_line pictures;
         ])
