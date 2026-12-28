(* Sv_readers.Standout_pokemon.doubtful: on frames of our own console runs, and
   on made-up pieces in the subtitles' rows. *)
open OUnit2
open Matchers
module Standout = Sv_readers.Standout_pokemon

let lawn = Sv_readers.Standout_lawn.area

module Shapes = Sv_readers.Standout_shapes

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")
  |> List.map (fun (path, probes) ->
         ( Filename.remove_extension (Filename.basename path),
           measurements probes ))

let frames = fixture "standout-pokemon"
let feet = Sv_readers.Overworld_pokemon.feet
let near (x, y) = pair (float_equal ~epsilon:12. x) (float_equal ~epsilon:12. y)

let stand_at places =
  field (List.map feet) (elements_are (List.map near places))

(* A companion close by is no Pokémon, but something that stands there. *)
let companions_count _ =
  let penny = List.assoc "none-penny-near" frames in
  assert_that (Standout.sightings lawn penny) is_empty;
  assert_that (Standout.doubtful lawn penny) (stand_at [ (1314., 1080.) ])

(* The wild Pokémon first, by its feet, a leg or its tail, two of them far off
   down the hill; the others are its other parts, the player's shoes, sunlit
   ground and a boulder. In the last picture the wild one is not read: these
   are the player's own Lycanroc and a friend's shoes. *)
let low_pokemon =
  [
    ("raichu-downhill", [ (1494., 704.) ]);
    ("girafarig-beside-player", [ (476., 714.); (1271., 972.); (613., 705.) ]);
    ("girafarig-tail-over-grass", [ (1100., 841.); (1302., 744.) ]);
    ("girafarig-downhill", [ (712., 770.); (324., 896.) ]);
    ("girafarig-low-in-sun", [ (592., 702.); (368., 710.) ]);
    ( "masquerain-and-own-lycanroc",
      [ (1346., 1020.); (776., 735.); (837., 729.) ] );
  ]

let low_pokemon_count _ =
  List.iter
    (fun (name, places) ->
      assert_that
        (Standout.doubtful lawn (List.assoc name frames))
        (stand_at places))
    low_pokemon

(* A Girafarig with gravel round it, where only the player counts, and one in
   the player's own box. *)
let known_misses _ =
  let doubtful name = Standout.doubtful lawn (List.assoc name frames) in
  assert_that (doubtful "girafarig-on-gravel") (stand_at [ (1129., 1032.) ]);
  assert_that (doubtful "girafarig-behind-player") is_empty

let nothing_low _ =
  List.iter
    (fun name ->
      assert_that (Standout.doubtful lawn (List.assoc name frames)) is_empty)
    [
      "braviary-by-fence";
      "corviknight-wings";
      "flamigo-shade";
      "girafarig-charging";
      "girafarig-shade-alert";
      "girafarig-shade-far";
      "girafarig-shade-near";
      "girafarig-shade-right";
      "golduck-and-flamigo";
      "none-river";
      "none-station-door-from-lawn";
      "none-station-door-panel";
      "raichu-and-girafarig-sun";
      "raichu-far-shade";
      "venomoth-and-chansey";
      "venomoth-before-shaded-path";
      "venomoth-before-shaded-rock";
      "venomoth-before-station";
      "venomoth-coming";
    ]

(* {1 Colours shifted as another capture card might show them} *)

(* The wild Pokémon of {!low_pokemon}. *)
let wild =
  List.filter_map
    (function
      | "masquerain-and-own-lycanroc", _ | _, [] -> None
      | name, place :: _ -> Some (name, place))
    low_pokemon

let shifted_px = 30.

let is_at (x, y) (fx, fy) =
  Float.abs (fx -. x) <= shifted_px && Float.abs (fy -. y) <= shifted_px

(* Of the 45 shifted frames of the wild ones. *)
let min_shifted_kept = 37
let shifted_frames = fixture "standout-pokemon.shifted"

(* Where the subtitles' rows begin. *)
let subtitle_top = 780.

(* Where the text begins. In the first its letters join when the colours shift;
   the second has two that are joined and taller. *)
let subtitles =
  [ ("girafarig-behind-player", 0.); ("girafarig-by-waterfall", 500.) ]

let no_letters _ =
  let in_text left (s : Sv_readers.Overworld_pokemon.sighting) =
    s.x >= left && s.y >= subtitle_top
  in
  let read (name, left) =
    List.filter (fun (n, _) -> n = name) (frames @ shifted_frames)
    |> List.concat_map (fun (_, m) -> Standout.doubtful lawn m)
    |> List.filter (in_text left)
    |> List.map feet
  in
  assert_that (List.concat_map read subtitles) is_empty

let shifted_floor _ =
  let of_wild =
    List.filter_map
      (fun (name, m) ->
        List.assoc_opt name wild |> Option.map (fun place -> (place, m)))
      shifted_frames
  in
  let kept =
    List.filter
      (fun (place, m) ->
        List.exists (is_at place) (List.map feet (Standout.doubtful lawn m)))
      of_wild
    |> List.length
  in
  Printf.printf "doubtful shapes, shifted: %d of %d wild Pokémon kept\n" kept
    (List.length of_wild);
  assert_that kept (ge (module Int_ord) min_shifted_kept)

let box_feet (b : Shapes.box) = ((b.left +. b.right) /. 2., b.bottom)

(* How much of what is round the wild ones is grass, the least of them, and
   round the one on gravel, which is missed. *)
let headroom _ =
  let ring name place =
    Switch.Find_probe.read (List.assoc name frames) lawn.id
    |> Shapes.shapes ~near:true
    |> List.filter (fun (s : Shapes.shape) -> is_at place (box_feet s.box))
    |> List.fold_left
         (fun most (s : Shapes.shape) -> Float.max most s.best_ring)
         0.
  in
  let least =
    List.fold_left
      (fun least (name, place) -> Float.min least (ring name place))
      1. wild
  and on_gravel = ring "girafarig-on-gravel" (503., 676.) in
  Printf.printf
    "doubtful shapes headroom: grass round a wild Pokémon, least %.3f; round \
     the one missed on gravel %.3f\n"
    least on_gravel;
  assert_that least (gt (module Float_ord) on_gravel)

(* Red's place among the probe's filters. *)
let red_filter = 1

let red_piece ~h : Wire.Blob_find.blob =
  {
    filter = red_filter;
    x = 600.;
    y = 800.;
    w = 60.;
    h;
    fill = 0.6;
    stray = None;
    score = None;
    overlap = None;
    ground = Some 0.8;
  }

let among_subtitles _ =
  let read h =
    Standout.doubtful lawn
      (measurements [ (lawn.id, Wire.Find { blobs = [ red_piece ~h ] }) ])
  in
  assert_that (read 36.) is_empty;
  assert_that (read 60.) (stand_at [ (630., 860.) ])

let () =
  run_test_tt_main
    ("Sv_readers.Standout_pokemon.doubtful"
    >::: [
           "companions count" >:: companions_count;
           "low Pokémon count" >:: low_pokemon_count;
           "known misses" >:: known_misses;
           "nothing low" >:: nothing_low;
           "no letters" >:: no_letters;
           "shifted floor" >:: shifted_floor;
           "headroom" >:: headroom;
           "among subtitles" >:: among_subtitles;
         ])
