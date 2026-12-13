(* Minimap_objective_marker on run frames (images/minimap-objective-marker with
   images/minimap-destination-marker's and images/minimap-gym-icon's),
   redacted to the minimap. Eleven show the objective's whole hexagon: the
   Great Tusk's and Dondozo's Titan grounds (1080p failure.png of 16.02 and
   17.03 runs, and three 640-wide run frames of 16.01, 17.02 and 17.03) and
   the Glaseado Gym's; each lists its icon's centre and bearing. Nine show the
   hexagon under the radar's beam, behind the player or shrunk at the rim: a
   read there may be missing, and is near the listed icon when it is not. The
   rest show no hexagon and must read nothing: the destination flag alone
   (over sand, sea and grass, 1080p and 640 wide), Tera raid crystals, a
   battle's flash, a scene's flash and a Pokémon close up. Shifted as another
   capture card might show them (fixtures/objective-marker.shifted.probes.jsonl,
   named <shift>/<frame>), every frame reads as itself. The headroom between
   the weakest hexagon read and the strongest blob of a frame without one is
   printed. *)

open OUnit2
open Matchers
open Sv_readers

let read (probes : (string * Wire.probe_result) list) =
  Minimap_objective_marker.read { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

(* Each whole hexagon's icon centre and bearing, degrees. *)
let icons =
  [
    ("dondozo-1703-b2", (1684.5, 983.0, 213.5));
    ("dondozo-1703-t10", (1649.5, 901.0, 268.7));
    ("tusk-1602-t6", (1741.0, 990.5, 179.4));
    ("small-dondozo-1702", (1753.5, 799.0, 7.7));
    ("small-dondozo-1703-b4", (1804.5, 914.5, 103.5));
    ("small-tusk-1601", (1735.5, 793.0, 357.6));
    ("flag-in-beam", (1646.5, 907.0, 265.1));
    ("glaseado-plaza", (1810.5, 902.5, 92.8));
    ("gym-east", (1785.5, 897.5, 88.1));
    ("gym-se-far", (1785.0, 964.5, 145.5));
    ("gym-sw-far", (1680.0, 957.0, 226.0));
  ]

(* Each partly hidden hexagon's icon centre: the Gym portrait's where the icon
   is the Gym's, else the green ring's as seen. *)
let hidden =
  [
    ("flag-behind", (1774.5, 850.5));
    ("objective-in-beam", (1736.0, 862.5));
    ("orange-ground", (1759.0, 876.0));
    ("small-flag-behind", (1735.5, 853.0));
    ("small-objective-only", (1762.5, 783.0));
    ("gym-se-close", (1756.0, 917.5));
    ("gym-se-near", (1758.5, 915.0));
    ("gym-sw-on-player", (1732.5, 906.5));
    ("shrunk-at-rim", (1700.0, 1018.0));
  ]

let none =
  [
    "flag-right";
    "flag-sand";
    "small-flag-left";
    "small-flag-in-beam";
    "ice-tera-raid";
    "water-tera-raid";
    "battle-flash";
    "small-scene-flash";
    "small-pokemon-close";
  ]

(* A read centre this close to a listed one is that icon; a shifted copy's
   colours move its blob's edge by a pixel or two. A hidden hexagon's blob is
   only its visible part, and a shrunk one sits closer to its icon. *)
let near_px = 4.
let near_deg = 5.
let hidden_px = 25.
let frames = fixture "objective-marker"
let shifted = fixture "objective-marker.shifted"
let shifts = 9
let listed = List.length icons + List.length hidden + List.length none
let count_is n list _ = assert_that list (size_is n)

let is_listed name =
  List.mem_assoc name icons || List.mem_assoc name hidden || List.mem name none

let centre_near px (x, y) =
  all_of
    [
      field (fun (i : Minimap_gym_icon.icon) -> i.x) (float_equal ~epsilon:px x);
      field (fun (i : Minimap_gym_icon.icon) -> i.y) (float_equal ~epsilon:px y);
    ]

let is_icon (x, y, deg) =
  is_some_and
    (all_of
       [
         centre_near near_px (x, y);
         field
           (fun (i : Minimap_gym_icon.icon) -> i.bearing_deg)
           (float_equal ~epsilon:near_deg deg);
       ])

let assert_hidden icon probes =
  Option.iter
    (fun reading -> assert_that reading (centre_near hidden_px icon))
    (read probes)

let assert_reads path probes =
  let name = frame_name path in
  match (List.assoc_opt name icons, List.assoc_opt name hidden) with
  | Some expected, _ -> assert_that (read probes) (is_icon expected)
  | None, Some icon -> assert_hidden icon probes
  | None, None ->
      assert_that (is_listed name) (equal_to ~msg:(name ^ ": not listed") true);
      assert_that (read probes) is_none

let case (path, probes) = path >:: fun _ -> assert_reads path probes

let every_frame_listed _ =
  List.iter
    (fun (path, _) ->
      let name = frame_name path in
      assert_that (is_listed name) (equal_to ~msg:(name ^ ": not listed") true))
    frames

let distance_is_from_centre _ =
  let cx, cy = Minimap_gym_icon.centre in
  assert_that
    (List.find_map
       (fun (p, probes) ->
         if frame_name p = "tusk-1602-t6" then read probes else None)
       frames)
    (is_some_and (fun (icon : Minimap_gym_icon.icon) ->
         assert_that
           (Float.round icon.distance_px)
           (float_equal
              (Float.round (Float.hypot (icon.x -. cx) (icon.y -. cy))))))

let missing_probes _ = assert_that (read []) is_none

let scores probes =
  List.filter_map
    (fun (b : Wire.Blob_find.blob) -> b.score)
    (Switch.Find_probe.read
       { seq = 1; t_ms = 0.; probes }
       Minimap_objective_marker.id)

(* The weakest read of a whole hexagon, and the strongest blob of a frame with
   no hexagon. *)
let headroom_of set =
  List.fold_left
    (fun (weakest, strongest) (path, probes) ->
      let name = frame_name path in
      if List.mem_assoc name icons then
        ( Option.fold ~none:weakest
            ~some:(fun (i : Minimap_gym_icon.icon) -> Float.max weakest i.score)
            (read probes),
          strongest )
      else if List.mem name none then
        (weakest, List.fold_left Float.min strongest (scores probes))
      else (weakest, strongest))
    (0., Float.infinity) set

(* The 640-wide run frames are named small-*. *)
let is_small (path, _) =
  String.starts_with ~prefix:"small-" (Filename.basename path)

let headroom _ =
  let print what set =
    let print_part size part =
      let weakest, strongest = headroom_of part in
      Printf.printf
        "minimap objective marker (%s, %s): weakest hexagon %.1f, strongest \
         other %.1f, limit %.0f\n"
        what size weakest strongest Minimap_objective_marker.max_score
    in
    let small, full = List.partition is_small set in
    print_part "1080p" full;
    print_part "640 wide" small
  in
  print "frames" frames;
  print "shifted" shifted

let () =
  run_test_tt_main
    ("SV minimap objective marker"
    >::: [
           "every frame listed" >:: count_is listed frames;
           "every frame has an expectation" >:: every_frame_listed;
           "every frame shifted 9 ways" >:: count_is (shifts * listed) shifted;
           "distance is from the minimap's centre" >:: distance_is_from_centre;
           "no probes, no marker" >:: missing_probes;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted)
