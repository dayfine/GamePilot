(* Sv_readers.Standout_lawn over real frames of Area Zero's open ground:
   console A's runs of 2026-12-22 to 31, with wild Pokémon in shade and sun, or
   with companions, trees, flowers, sparkles, water, station walls or the
   player's own Pokémon; and some of the hand drives of 2026-12-14 (640 wide,
   enlarged) with companions on sunlit grass. What it misses in them is listed
   too, and counted in a printed line. Each frame also comes with its colours
   shifted nine ways as another capture card might show them; in the shade a
   channel 12 up or down changes the hue, so there only a floor is held. *)
open OUnit2
open Matchers
module Standout = Sv_readers.Standout_lawn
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
    ( "venomoth-before-station",
      [ (Standout.Violet, (746., 166.)); (Standout.Warm, (1112., 210.)) ] );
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
    (* The grey of her hood is violet enough, with her red hair on it. *)
    ("none-pennys-hood-in-station", []);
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
        (Standout.Warm, (1884., 552.));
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
    (* Yellow, low on the screen or half hidden by the player: beside the legs
       it is read, a short piece beside the pack is not told from one. The hair
       and a hall's floor are as yellow. *)
    ("girafarig-far-on-gravel", [ (Standout.Vivid, (780., 667.)) ]);
    ("girafarig-behind-sleeve", []);
    ("girafarig-cut-by-arm", []);
    ("girafarig-at-players-arm", []);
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
    ("girafarig-behind-legs", []);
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
    (* Packs of small orange ones, far off. *)
    ( "pawmi-pack-far",
      [
        (Standout.Warm, (1076., 716.));
        (Standout.Warm, (1107., 720.));
        (Standout.Warm, (1140., 714.));
        (Standout.Warm, (1188., 717.));
      ] );
    ( "pawmi-pack-uphill",
      [
        (Standout.Warm, (913., 384.));
        (Standout.Warm, (1180., 374.));
        (Standout.Warm, (1237., 366.));
        (Standout.Warm, (1295., 408.));
        (Standout.Violet, (131., 282.));
        (Standout.Violet, (1283., 210.));
        (Standout.Violet, (1653., 191.));
      ] );
    ("sparkles-and-girafarig", []);
    (* The player's hair in the sun, and companions' faces. *)
    ("players-hair-and-venomoth-far", []);
    ("players-hair-and-masquerain-far", []);
    ("nemona-and-golduck-far", []);
    ("arven-and-golduck-far", []);
    (* Orange as skin with little grass behind it, and violet with red as the
       player's pack. *)
    ( "farigiraf-before-rock",
      [
        (Standout.Vivid, (214., 600.));
        (Standout.Vivid, (359., 612.));
        (Standout.Vivid, (91., 624.));
        (Standout.Warm, (427., 608.));
      ] );
    ("farigiraf-on-a-ridge", [ (Standout.Vivid, (1397., 570.)) ]);
    ("buizel-on-gravel", [ (Standout.Vivid, (568., 630.)) ]);
    ("masquerain-beside-companion", [ (Standout.Violet, (189., 498.)) ]);
    ("braviary-flying-off", [ (Standout.Violet, (842., 234.)) ]);
    ("golduck-on-gravel", [ (Standout.Vivid, (454., 132.)) ]);
    ("golduck-on-gravel-alert", [ (Standout.Vivid, (483., 382.)) ]);
    ("golduck-on-gravel-and-companions", [ (Standout.Vivid, (157., 484.)) ]);
    ("golduck-on-gravel-shade", [ (Standout.Vivid, (356., 512.)) ]);
    ("golduck-on-gravel-shade-far", [ (Standout.Vivid, (387., 210.)) ]);
    ("golducks-across-the-river", [ (Standout.Vivid, (543., 567.)) ]);
    ("penny-hair-by-rock", []);
    ("none-penny-hair-near", []);
    ("none-penny-hair-small", []);
    ( "penny-hair-and-venomoths",
      [ (Standout.Violet, (927., 256.)); (Standout.Violet, (1179., 384.)) ] );
    (* Golduck, Girafarig and a known misreading: the player's own face, turned
       to the side with grass behind it. *)
    ( "golduck-by-the-lawn",
      [
        (Standout.Vivid, (436., 442.));
        (Standout.Vivid, (778., 600.));
        (Standout.Warm, (1874., 525.));
      ] );
    (* Known misreadings: a light blue crystal at the foot of a tree, and light
       blue paint on a station's wall. *)
    ("crystal-by-a-tree", [ (Standout.Vivid, (1216., 478.)) ]);
    ("station-wall-painting", [ (Standout.Vivid, (807., 154.)) ]);
    (* A known misreading: two yellow plates of a station's floor. *)
    ( "station-floor-plates",
      [ (Standout.Vivid, (828., 1080.)); (Standout.Vivid, (1018., 1080.)) ] );
  ]

(* Known misses: the wild Pokémon in view that are not read, counted by eye. *)
let missed =
  [
    ("arven-and-golduck-far", "Golduck, far", 1);
    ("braviary-by-fence", "Braviary", 4);
    ("braviary-flying-off", "a flier, cut off by the edge", 1);
    ("buizel-on-gravel", "Buizel, at the edge", 2);
    ("corviknight-wings", "Corviknight, in the air", 1);
    ("farigiraf-before-rock", "Girafarig, cut off by the edge", 1);
    ("farigiraf-on-a-ridge", "Girafarig, far", 3);
    ("flamigo-shade", "Golduck, its tail makes it too thin", 1);
    ("flamigo-shade-far", "the same Golduck", 1);
    ("girafarig-at-players-arm", "Girafarig, beside the pack", 1);
    ("girafarig-behind-legs", "Girafarig, behind the player", 1);
    ("girafarig-behind-legs", "a violet flier, far", 1);
    ("girafarig-behind-sleeve", "Girafarig, beside the pack", 1);
    ("girafarig-by-arven", "Venomoth, large, half behind the minimap", 1);
    ("girafarig-cut-by-arm", "Girafarig, beside the pack", 1);
    ("girafarig-downhill", "Girafarig, far, before a rock", 1);
    ("girafarig-low-in-sun", "small orange ones, far", 5);
    ("girafarig-over-player-aside", "Girafarig, far, in the sun", 1);
    ("golduck-by-the-lawn", "Golduck, cut off by the edge, and Tadbulb", 2);
    ("golduck-cut-off-and-arven-vest", "Golduck, cut off by the edge", 1);
    ("golduck-on-gravel", "Bellibolt, beside it, and four Tadbulb", 5);
    ("golduck-on-gravel-alert", "Bellibolt, beside it, and four Tadbulb", 5);
    ("golduck-on-gravel-and-companions", "a dark one, cut off, near", 1);
    ("golducks-across-the-river", "two Golduck and a Masquerain", 3);
    ("masquerain-and-own-lycanroc", "Masquerain, in the air", 1);
    ("nemona-and-golduck-far", "Golduck and two Masquerain, far", 3);
    ("penny-hair-and-venomoths", "the nearest Venomoth, a brown one behind", 2);
    ("penny-hair-by-rock", "one in the air and a Flamigo, far", 2);
    ("pawmi-pack-and-item-beam", "one of two Pawmi read as one", 1);
    ("pawmi-pack-far", "Pawmi, the one nearest the player", 1);
    ("pawmi-pack-uphill", "Girafarig, half behind a rock", 1);
    ("pawmi-pack-uphill", "a dark blue one, far", 1);
    ("players-hair-and-masquerain-far", "Masquerain, far", 1);
    ("players-hair-and-venomoth-far", "Venomoth, far", 1);
    ("raichu-downhill", "a pink one, cut off by the edge", 1);
    ("sparkles-and-girafarig", "Girafarig, far, before a rock", 1);
    ("talonflame-by-nemona", "a white flier, far", 1);
    ("two-venomoths-by-waterfall", "Venomoth, seen edge-on", 1);
    ("venomoth-before-station", "Venomoth, the nearer one", 1);
    ("venomoth-before-station", "small orange ones, far", 2);
    ("venomoth-behind-companions", "Corviknight and Braviary, in the air", 2);
    ("volcarona-ahead", "small white ones, far", 2);
  ]

(* The far Volcarona's second wing, a Girafarig's tail and a Raichu's. *)
let read_twice = 3

(* The known misreadings of {!expected}. *)
let misread = 5

(* A shift drops a leg or a wing's edge from the box. *)
let near = 30.

let is_near (kind, (x, y)) (seen, (fx, fy)) =
  seen = kind && Float.abs (fx -. x) <= near && Float.abs (fy -. y) <= near

let found_in probes =
  Switch.Find_probe.read (measurements probes) Standout.area.id

let seen_in probes = Standout.seen (found_in probes)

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

module Colours = Sv_readers.Standout_colours

(* A blob of this colour, by its place in the probe's filters. *)
let piece ?(ring = 0.5) ?(fill = 0.8) colour (x, y) (w, h) : Wire.Blob_find.blob
    =
  let blob filter : Wire.Blob_find.blob =
    {
      filter;
      x;
      y;
      w;
      h;
      fill;
      stray = None;
      score = None;
      overlap = None;
      ground = Some ring;
    }
  in
  List.mapi (fun i _ -> blob i) Colours.filters |> List.find (Colours.is colour)

let kinds_in blobs =
  seen_in [ (Standout.area.id, Wire.Find { blobs }) ]
  |> List.map (fun (s : Standout.sighting) -> s.kind)

let yellow_at place size =
  kinds_in [ piece Colours.Yellow place size; piece Colours.Warm place size ]

let kinds = equal_to ~printer:[%show: kind list]

(* Behind the player, and at the side of a player who has turned. *)
let a_yellow_pack_is_no_pokemon _ =
  let read = yellow_at (926., 620.) (70., 90.)
  and turned = yellow_at (1003.5, 634.5) (36., 30.) in
  assert_that (read @ turned) (kinds [])

let yellow_beside_the_legs_is_one _ =
  assert_that (yellow_at (1003.5, 770.) (36., 60.)) (kinds [ Vivid ])

let yellow_on_the_legs_is_none _ =
  assert_that (yellow_at (940., 770.) (36., 60.)) (kinds [])

(* The shine on the pack of a player who has turned, beside the usual place. *)
let a_light_violet_pack_is_no_pokemon _ =
  let at colour = piece colour (1120., 650.) (56., 65.) in
  assert_that (kinds_in [ at Light_violet ]) (kinds [ Violet ]);
  assert_that (kinds_in [ at Light_violet; at Red ]) (kinds []);
  assert_that (kinds_in [ at Light_violet; at Pink ]) (kinds []);
  let high colour = piece colour (1120., 180.) (56., 65.) in
  assert_that (kinds_in [ high Light_violet; high Red ]) (kinds [ Violet ])

(* A companion's face, a Volcarona's wing with grass behind it, one with rock
   behind it higher up, and a Girafarig with rock behind it. *)
let skin_is_no_wing _ =
  let orange ?(y = 500.) ?legs ring =
    let legs =
      Option.map (fun c -> piece c (1420., y +. 60.) (20., 12.)) legs
    in
    kinds_in (piece ~ring Orange (1400., y) (67., 66.) :: Option.to_list legs)
  in
  assert_that (orange 0.) (kinds []);
  assert_that (orange 0.32) (kinds [ Vivid ]);
  assert_that (orange ~y:300. 0.) (kinds [ Vivid ]);
  assert_that (orange ~legs:Yellow 0.) (kinds [ Vivid ]);
  assert_that (orange ~legs:Wall_paint 0.) (kinds [ Vivid ])

(* The hair, a Girafarig in the shade in the same place, and one beside it. *)
let the_players_hair_is_no_pokemon _ =
  let warm place size = kinds_in [ piece ~ring:0.9 Warm place size ] in
  assert_that (warm (1105., 535.) (76., 48.)) (kinds []);
  assert_that (warm (1084., 501.) (42., 75.)) (kinds [ Warm ]);
  assert_that (warm (1400., 535.) (76., 48.)) (kinds [ Warm ])

(* A Golduck with its arms out and no grass round it, one too wide, and Penny's
   hair: as blue, as low as a head and with red ends. *)
let blue_on_bare_ground _ =
  let blue ?(y = 500.) ?(w = 80.) ?ends () =
    let red h = piece Colours.Red (1400., y +. 80.) (w, h) in
    kinds_in
      (piece ~ring:0. ~fill:0.4 Light_blue (1400., y) (w, 90.)
      :: Option.to_list (Option.map red ends))
  in
  assert_that (blue ()) (kinds [ Vivid ]);
  assert_that (blue ~w:120. ()) (kinds []);
  assert_that (blue ~ends:40. ()) (kinds []);
  assert_that (blue ~ends:8. ()) (kinds [ Vivid ]);
  assert_that (blue ~y:200. ~ends:40. ()) (kinds [ Vivid ])

let right (path, probes) = same_places (expected_in path) (places_in probes)

(* Of 945. *)
let min_shifted_right = 520

(* Of the 261 shifted frames of the pictures without a Pokémon. *)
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

let shapes_in (_, probes) = found_in probes |> Shapes.shapes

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

(* Pixels of the walls' hue; the line under a subtitle's speaker has up to
   1,600. *)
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
         :: ("a yellow pack is no Pokémon" >:: a_yellow_pack_is_no_pokemon)
         :: ("yellow beside the legs is one" >:: yellow_beside_the_legs_is_one)
         :: ("yellow on the legs is none" >:: yellow_on_the_legs_is_none)
         :: ("a light violet pack is no Pokémon"
           >:: a_light_violet_pack_is_no_pokemon)
         :: ("skin is no wing" >:: skin_is_no_wing)
         :: ("blue on bare ground" >:: blue_on_bare_ground)
         :: ("the player's hair is no Pokémon"
           >:: the_players_hair_is_no_pokemon)
         :: List.map frame_case frames)
