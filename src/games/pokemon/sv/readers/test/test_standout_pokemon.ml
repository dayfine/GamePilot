(* Sv_readers.Standout_pokemon over real frames of Area Zero's open ground:
   console A's runs of 2026-12-22 to 25, with wild Pokémon in shade and sun, or
   with companions, trees, flowers, sparkles, water, station walls or the
   player's own Pokémon; and seven of the hand drives of 2026-12-14 (640 wide,
   enlarged) with companions on sunlit grass. What it misses in them is listed
   too, and counted in a printed line. Each frame also comes with its colours
   shifted nine ways as another capture card might show them; in the shade a
   channel 12 up or down changes the hue, so there only a floor is held. *)
open OUnit2
open Matchers
module Standout = Sv_readers.Standout_pokemon
module Overworld = Sv_readers.Overworld_pokemon

type kind = Standout.kind = Warm | Dark_blue | Red_and_white | Violet | Vivid
[@@deriving show { with_path = false }]

type place = kind * (float * float) [@@deriving show]
(** A Pokémon's kind and its feet, in pixels of the 1920x1080 frame. *)

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let frames = fixture "standout-pokemon"
let shifted = fixture "standout-pokemon.shifted"
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

(* Each wild Pokémon that must be seen. *)
let expected =
  [
    ("girafarig-shade-far", [ (Standout.Warm, (531., 329.)) ]);
    ( "girafarig-shade-alert",
      [ (Standout.Warm, (416., 445.)); (Standout.Violet, (124., 76.)) ] );
    ( "corviknight-and-girafarig",
      [
        (Standout.Warm, (1076., 478.));
        (Standout.Dark_blue, (1720., 415.));
        (Standout.Violet, (1159., 238.));
      ] );
    ("girafarig-by-waterfall", [ (Standout.Warm, (1255., 281.)) ]);
    ("girafarig-charging", [ (Standout.Warm, (808., 551.)) ]);
    ( "venomoth-behind-companions",
      [ (Standout.Violet, (1234., 423.)); (Standout.Violet, (1330., 354.)) ] );
    (* Far off, its red has as little pink as a person's: only its white shows. *)
    ("braviary-by-fence", [ (Standout.Violet, (304., 258.)) ]);
    ("corviknight-wings", [ (Standout.Dark_blue, (639., 190.)) ]);
    ( "raichu-and-girafarig-sun",
      [ (Standout.Warm, (520., 396.)); (Standout.Warm, (1671., 285.)) ] );
    ("espeon-far", [ (Standout.Violet, (894., 422.)) ]);
    ("espeon-beside-arven", [ (Standout.Violet, (1513., 575.)) ]);
    ( "venomoth-and-chansey",
      [ (Standout.Violet, (692., 384.)); (Standout.Violet, (1308., 426.)) ] );
    ("none-companions-from-above", []);
    ("none-tree-and-arven", []);
    ("none-penny-and-arven-near", []);
    ("masquerain-and-own-lycanroc", []);
    ("none-white-flowers", []);
    ("none-sparkles", []);
    ("none-companions-running", []);
    ("none-tree-close", []);
    ("girafarig-by-arven", [ (Standout.Warm, (941., 419.)) ]);
    ("talonflame-by-nemona", [ (Standout.Warm, (418., 327.)) ]);
    ("none-penny-far-sun", []);
    ("none-penny-running-sun", []);
    ("none-nemona-far-sun", []);
    ("none-nemona-near-shoes", []);
    ("venomoth-and-arven-leaping", [ (Standout.Violet, (1548., 248.)) ]);
    (* Venomoths before rock or path in the shade. *)
    ("venomoth-before-shaded-path", [ (Standout.Violet, (1001., 300.)) ]);
    ("venomoth-coming", [ (Standout.Violet, (1042., 375.)) ]);
    ("two-venomoths-by-waterfall", [ (Standout.Violet, (1480., 268.)) ]);
    ("venomoth-before-station", [ (Standout.Violet, (746., 166.)) ]);
    ("venomoth-before-shaded-rock", [ (Standout.Violet, (1242., 324.)) ]);
    ("none-river", []);
    ("none-light-beam", []);
    ("none-penny-near", []);
    (* Bodies read by one strong colour of their own; the far Volcarona is read
       twice, a wing each. *)
    ( "volcarona-far",
      [ (Standout.Vivid, (1045., 344.)); (Standout.Vivid, (999., 342.)) ] );
    ("volcarona-ahead", [ (Standout.Vivid, (1034., 351.)) ]);
    ("girafarig-on-gravel", [ (Standout.Vivid, (503., 676.)) ]);
    ("girafarig-behind-player", [ (Standout.Vivid, (893., 705.)) ]);
    ( "golduck-and-flamigo",
      [ (Standout.Vivid, (649., 408.)); (Standout.Vivid, (970., 280.)) ] );
    ("raichu-far-shade", [ (Standout.Warm, (531., 542.)) ]);
    ("golduck-cut-off-and-arven-vest", []);
    ("none-station-hall", []);
    (* Of a yellow close to the walls'. *)
    ("girafarig-shade-near", [ (Standout.Warm, (1113., 285.)) ]);
    ("girafarig-shade-right", [ (Standout.Warm, (1640., 168.)) ]);
    (* Station 3's yellow walls between their ivy: hue 29 to 33, a Girafarig's
       and a Raichu's 17 to 28. *)
    ("none-station-wall-ahead", []);
    ("none-station-door-near", []);
    ("none-station-door-at", []);
    ("none-station-wall-from-lawn", []);
    ("none-station-door-from-lawn", []);
    (* The same door frame, a corner of it or a piece between its ivy that has
       as little of the walls' own hue as a Pokémon. *)
    ("none-station-door-corner", []);
    ("none-station-door-panel", []);
    ("none-station-door-arriving", []);
    (* A tail's eye has as much of that hue: its place is beside a body. *)
    ( "girafarig-tail-over-grass",
      [ (Standout.Warm, (1100., 835.)); (Standout.Warm, (1352., 533.)) ] );
    ("girafarig-beside-player", [ (Standout.Warm, (476., 714.)) ]);
    ( "raichu-tail-far",
      [
        (Standout.Vivid, (1900., 540.));
        (Standout.Warm, (1777., 376.));
        (Standout.Warm, (1329., 336.));
        (Standout.Warm, (1534., 282.));
        (Standout.Warm, (1700., 274.));
      ] );
    (* A Flamigo in the shade, far by its other colours and near by its pink. *)
    ("flamigo-shade-far", [ (Standout.Red_and_white, (927., 135.)) ]);
    ("flamigo-shade", [ (Standout.Vivid, (919., 284.)) ]);
    (* On lower ground, as low on the screen as a companion's shoe or leg; and
       beside them a sparkle, the player's hair and a companion's bag. *)
    ("girafarig-downhill", [ (Standout.Warm, (704., 780.)) ]);
    ("raichu-downhill", [ (Standout.Warm, (1496., 700.)) ]);
    ("girafarig-low-in-sun", [ (Standout.Warm, (586., 706.)) ]);
    ("girafarig-over-player-aside", []);
    ("venomoth-at-edge-and-sparkle", [ (Standout.Violet, (90., 460.)) ]);
    (* Yellow half hidden by the player's arm, legs or pack, or low on the
       screen where text could be; and what is as yellow or as low without
       being one. *)
    ("girafarig-far-on-gravel", [ (Standout.Vivid, (780., 667.)) ]);
    ("girafarig-behind-sleeve", [ (Standout.Vivid, (1016., 718.)) ]);
    ("girafarig-cut-by-arm", [ (Standout.Vivid, (1018., 750.)) ]);
    ("girafarig-at-players-arm", [ (Standout.Vivid, (1045., 777.)) ]);
    ("girafarig-behind-hand", [ (Standout.Vivid, (1019., 820.)) ]);
    ("raichu-before-rock", [ (Standout.Vivid, (122., 692.)) ]);
    ("none-hair-from-the-front", []);
    ("none-station-floor-paint", []);
    (* Low in the picture, beside and under subtitles, or with none there. *)
    ( "pawmi-pack-among-text",
      [
        (Standout.Warm, (350., 884.));
        (Standout.Warm, (699., 945.));
        (Standout.Warm, (1177., 936.));
        (Standout.Warm, (1138., 834.));
      ] );
    ( "pawmi-pack-near",
      [
        (Standout.Warm, (212., 975.));
        (Standout.Warm, (724., 1080.));
        (Standout.Warm, (1288., 882.));
        (Standout.Warm, (1463., 1080.));
      ] );
    ( "small-orange-in-text-rows",
      [
        (Standout.Warm, (864., 1080.));
        (Standout.Warm, (1449., 981.));
        (Standout.Warm, (1100., 804.));
      ] );
    ("girafarig-behind-legs", [ (Standout.Vivid, (934., 882.)) ]);
    (* The red light that stands over an item. *)
    ( "pawmi-pack-and-item-beam",
      [
        (Standout.Warm, (288., 940.));
        (Standout.Warm, (767., 862.));
        (Standout.Warm, (1118., 850.));
        (Standout.Warm, (495., 822.));
      ] );
    ("venomoth-and-item-beam", [ (Standout.Violet, (652., 500.)) ]);
    ("none-item-beam-ahead", []);
    (* A pack of small orange ones, far and close beside the player. *)
    ( "pawmi-pack-far",
      [
        (Standout.Warm, (1107., 720.));
        (Standout.Warm, (1140., 714.));
        (Standout.Warm, (1188., 717.));
      ] );
    ( "pawmi-pack-beside-player",
      [
        (Standout.Warm, (632., 752.));
        (Standout.Warm, (697., 717.));
        (Standout.Warm, (858., 734.));
        (Standout.Warm, (1062., 726.));
      ] );
    ("small-orange-beside-player", [ (Standout.Warm, (1056., 696.)) ]);
    ( "girafarig-far-beside-player",
      [ (Standout.Warm, (876., 645.)); (Standout.Vivid, (1550., 736.)) ] );
    ("none-station-door-open", []);
    ("none-station-door-shut", []);
    (* Known misreadings: the player's hair in the sun, a sparkle beside it. *)
    ("hair-in-the-sun", [ (Standout.Warm, (862., 594.)) ]);
    ( "sparkle-beside-player",
      [ (Standout.Violet, (1166., 426.)); (Standout.Warm, (868., 652.)) ] );
    (* A known misreading: two yellow plates of a station's floor. *)
    ( "station-floor-plates",
      [ (Standout.Vivid, (828., 1080.)); (Standout.Vivid, (1018., 1080.)) ] );
  ]

(* Known misses: the wild Pokémon in view that are not read, counted by eye. *)
let missed =
  [
    ("braviary-by-fence", "Braviary", 4);
    ("corviknight-wings", "Corviknight, in the air", 1);
    ("flamigo-shade", "Golduck, its tail makes it too thin", 1);
    ("flamigo-shade-far", "the same Golduck", 1);
    ("girafarig-by-arven", "Venomoth, large, half behind the minimap", 1);
    ("girafarig-downhill", "Girafarig, far, before a rock", 1);
    ("girafarig-low-in-sun", "small orange ones, far", 5);
    ("girafarig-over-player-aside", "Girafarig, far, in the sun", 1);
    ("golduck-cut-off-and-arven-vest", "Golduck, cut off by the edge", 1);
    ("masquerain-and-own-lycanroc", "Masquerain, in the air", 1);
    ("pawmi-pack-far", "Pawmi, the two nearest the player", 2);
    ("raichu-downhill", "a pink one, cut off by the edge", 1);
    ("small-orange-beside-player", "small orange ones, lower", 2);
    ("sparkle-beside-player", "Venomoth, half behind the first", 1);
    ("talonflame-by-nemona", "a white flier, far", 1);
    ("two-venomoths-by-waterfall", "Venomoth, seen edge-on", 1);
    ("venomoth-before-station", "Venomoth, the nearer one", 1);
    ("venomoth-before-station", "small orange ones, far", 3);
    ("venomoth-behind-companions", "Corviknight and Braviary, in the air", 2);
    ("volcarona-ahead", "small white ones, far", 2);
  ]

(* The far Volcarona's second wing, a Girafarig's tail and a Raichu's. *)
let read_twice = 3

(* The known misreadings of {!expected}. *)
let misread = 4

(* A shift drops a leg or a wing's edge from the box. *)
let near = 30.

let is_near (kind, (x, y)) (seen, (fx, fy)) =
  seen = kind && Float.abs (fx -. x) <= near && Float.abs (fy -. y) <= near

let seen_in probes = Standout.seen (measurements probes)

let places_in probes =
  List.map
    (fun (s : Standout.sighting) -> (s.kind, Overworld.feet s.at))
    (seen_in probes)

let same_places want seen =
  List.length seen = List.length want
  && List.for_all (fun w -> List.exists (is_near w) seen) want

let expected_in path = List.assoc (frame_name path) expected

let frame_case (path, probes) =
  path >:: fun _ ->
  assert_that (places_in probes)
    (equal_to ~cmp:same_places ~printer:[%show: place list] (expected_in path))

(* The player wears a pack of any colour: what is read without the red one's
   pieces is what is read with them. *)
module Colours = Sv_readers.Standout_colours

let on_the_player (b : Wire.Blob_find.blob) =
  let x = b.x +. (b.w /. 2.) and y = b.y +. (b.h /. 2.) in
  x > 850. && x < 1070. && y > 520. && y < 1000.

let without_a_red_pack =
  let is_red = Colours.(among [ Red; Pink ]) in
  let another (b : Wire.Blob_find.blob) = not (is_red b && on_the_player b) in
  List.map (function
    | id, Wire.Find { blobs } when id = Standout.probe_id ->
        (id, Wire.Find { blobs = List.filter another blobs })
    | other -> other)

let the_pack_may_be_any_colour _ =
  let changed =
    List.filter
      (fun (path, probes) ->
        not
          (same_places (expected_in path)
             (places_in (without_a_red_pack probes))))
      frames
  in
  assert_that
    (List.map (fun (path, _) -> frame_name path) changed)
    (equal_to ~printer:(String.concat ", ") [])

(* A blob of this colour, by its place in the probe's filters. *)
let piece colour (x, y) (w, h) : Wire.Blob_find.blob =
  let blob filter : Wire.Blob_find.blob =
    {
      filter;
      x;
      y;
      w;
      h;
      fill = 0.8;
      stray = None;
      score = None;
      overlap = None;
      ground = Some 0.5;
    }
  in
  List.mapi (fun i _ -> blob i) Colours.filters |> List.find (Colours.is colour)

let yellow_at place size =
  let blobs =
    [ piece Colours.Yellow place size; piece Colours.Warm place size ]
  in
  seen_in [ (Standout.probe_id, Wire.Find { blobs }) ]
  |> List.map (fun (s : Standout.sighting) -> s.kind)

let kinds = equal_to ~printer:[%show: kind list]

let a_yellow_pack_is_no_pokemon _ =
  assert_that (yellow_at (926., 620.) (70., 90.)) (kinds [])

(* No red shows, as with a pack of another colour. *)
let yellow_behind_the_legs_is_one _ =
  assert_that (yellow_at (920., 790.) (50., 90.)) (kinds [ Vivid ])

let right (path, probes) = same_places (expected_in path) (places_in probes)

(* Of 783. *)
let min_shifted_right = 438

(* Of the 252 shifted frames of the pictures without a Pokémon. *)
let max_shifted_false = 73

let shifted_floor _ =
  let n = List.length (List.filter right shifted) in
  Printf.printf "standout pokemon, shifted: %d of %d frames right\n" n
    (List.length shifted);
  assert_that n (ge (module Int_ord) min_shifted_right)

let shifted_false_sightings _ =
  let none =
    List.filter
      (fun (path, _) -> String.starts_with ~prefix:"none-" (frame_name path))
      shifted
  in
  let n = List.length (List.filter (fun (_, p) -> seen_in p <> []) none) in
  Printf.printf
    "standout pokemon, shifted: %d of %d frames without one read one\n" n
    (List.length none);
  assert_that n (le (module Int_ord) max_shifted_false)

let sum = List.fold_left ( + ) 0

(* {!frame_case} holds every sighting to {!expected}, so none is false but the
   {!misread} ones; this says how many that is, and how many are missed. *)
let count_found_and_missed _ =
  let found =
    sum (List.map (fun (_, p) -> List.length (seen_in p)) frames)
    - read_twice - misread
  and count_missed = sum (List.map (fun (_, _, n) -> n) missed) in
  let names = List.map (fun (name, _, _) -> name) missed in
  let no_picture =
    List.filter (fun name -> not (List.mem_assoc name expected)) names
  in
  assert_that no_picture (equal_to ~printer:(String.concat ", ") []);
  Printf.printf
    "standout pokemon: %d wild Pokémon found, %d missed, %d of them read \
     twice; %d sightings of something else\n"
    found count_missed read_twice misread

module Shapes = Sv_readers.Standout_shapes
module Looks = Sv_readers.Standout_looks

let shapes_in (_, probes) =
  Switch.Find_probe.read (measurements probes) Standout.probe_id
  |> Shapes.shapes

(* Station 3 from outside, its yellow walls and door frame. *)
let is_station (path, _) =
  List.exists
    (fun prefix -> String.starts_with ~prefix (frame_name path))
    [ "none-station-wall"; "none-station-door" ]

let paint_of_yellow (s : Shapes.shape) = s.colours.wall_paint /. s.colours.warm

(* The shapes that were read as yellow Pokémon. *)
let yellow_ones (path, probes) =
  let is_read (s : Shapes.shape) =
    List.exists
      (fun (seen : Standout.sighting) ->
        seen.kind = Standout.Warm && seen.at.x = s.box.left
        && seen.at.y = s.box.top)
      (seen_in probes)
  in
  List.filter is_read (shapes_in (path, probes))

(* A yellow shape that stands out and is off the people: the rule on wall paint
   is what keeps it from being read as a Pokémon. *)
let could_be_one (s : Shapes.shape) =
  Standout.stands_out s
  && s.colours.warm >= Looks.least_warm
  && not (Sv_readers.Standout_place.part_of_a_person s.box)

let paint_of_beside (s : Shapes.shape) =
  s.paint_beside /. Float.max 1. s.warm_beside

(* Pixels of the walls' hue; the minimap's rim alone has half as many. *)
let much_paint = 2000.

(* A yellow Pokémon and a station's yellow wall are told apart by how much of
   the yellow is the walls' own, in the shape or, where that is as little as in
   a tail, beside it. *)
let headroom _ =
  let stations, others = List.partition is_station frames in
  let most = List.fold_left Float.max 0.
  and least = List.fold_left Float.min 1. in
  let own shapes = List.map paint_of_yellow shapes in
  let walls = List.filter could_be_one (List.concat_map shapes_in stations) in
  let plain, mixed =
    List.partition (fun s -> paint_of_yellow s > Looks.most_paint) walls
  in
  let pokemon = List.concat_map yellow_ones others in
  let much_beside (s : Shapes.shape) = s.paint_beside >= much_paint in
  let beside shapes =
    List.map paint_of_beside (List.filter much_beside shapes)
  in
  Printf.printf
    "standout pokemon headroom: wall paint in the yellow, most in a Pokémon \
     %.2f, least in a station's wall %.2f (the bar is %.2f), but for %d pieces \
     of wall with less; in the yellow beside it, most by a Pokémon %.2f, least \
     by those %.2f (the bar is %.2f)\n"
    (most (own pokemon))
    (least (own plain))
    Looks.most_paint (List.length mixed)
    (most (beside pokemon))
    (least (beside mixed))
    Standout.least_paint_of_beside;
  assert_that (most (own pokemon)) (lt (module Float_ord) (least (own plain)));
  assert_that
    (most (beside pokemon))
    (lt (module Float_ord) (least (beside mixed)));
  assert_that mixed
    (each
       (field
          (fun (s : Shapes.shape) -> s.paint_beside)
          (ge (module Float_ord) much_paint)))

let every_frame_probed _ =
  let every = List.length expected in
  assert_that (List.length frames) (equal_to ~printer:string_of_int every);
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * every))

let () =
  run_test_tt_main
    ("standout_pokemon"
    >::: ("every frame probed" >:: every_frame_probed)
         :: ("shifted floor" >:: shifted_floor)
         :: ("shifted, false sightings" >:: shifted_false_sightings)
         :: ("found and missed" >:: count_found_and_missed)
         :: ("headroom" >:: headroom)
         :: ("the pack may be any colour" >:: the_pack_may_be_any_colour)
         :: ("a yellow pack is no Pokémon" >:: a_yellow_pack_is_no_pokemon)
         :: ("yellow behind the legs is one" >:: yellow_behind_the_legs_is_one)
         :: List.map frame_case frames)
