(* Sv_readers.Floor_underfoot on real pictures: Area Zero's grass, gravel,
   river bed and boulders in sun and shade, its cave and its stations; then on
   each with its colours shifted nine ways. *)
open OUnit2
open Matchers
open Sv_readers
open Floor_underfoot

let grass =
  [
    "grass-in-sun";
    "grass-under-tree-shade";
    "grass-in-shade-subtitles";
    "grass-by-station-subtitles";
    "battle-menu";
  ]

let cave =
  [
    "cave-mouth-subtitles";
    "cave-dark-subtitles";
    "cave-tunnel";
    "cave-chansey-subtitles";
    "cave-party-list";
    "gible-pack-dark-passage";
    "none-boulders";
  ]

(* In the cave, with a lit hut over the top of the picture. *)
let lit_overhead = [ "none-hut-door" ]

(* As blue underfoot as the cave, but with grass in view. *)
let shaded_gravel =
  [
    "none-shaded-gravel-in-grass";
    "none-shaded-path-and-friends";
    "none-shaded-gravel-bank";
    "none-shaded-shore-subtitles";
    "river-bed-in-shade";
    "none-companions-from-above";
    "none-station-door-near";
  ]

(* Grass and gravel at once, sunlit gravel, grass in deep shade, near black, a
   station's floor. *)
let mixed =
  [
    "none-grass-before-cave-mouth";
    "rocky-ramp";
    "girafarig-shade-alert";
    "none-cave-near-black";
    "none-station-hall";
  ]

(* As blue underfoot as the cave, with next to no grass in view, but little
   near black overhead: a river's and a rock's shade in the open, and a prompt over a
   station's floor. *)
let open_shade =
  [
    "none-river";
    "station-doorstep-in-shade";
    "station-counter-prompt";
    "rock-in-shade-by-river";
    "rock-in-shade-beam-and-arven";
    "rock-half-in-shade";
    "rock-in-shade-penny-near";
  ]

(* A pale boulder's face, with dark cracks, fills the ground round the feet. *)
let rock_face =
  [
    "boulder-face";
    "boulder-face-arven-beside";
    "boulder-face-friends-beside";
    "boulder-face-shaded-top";
  ]

(* Pale and dark, as a boulder is: a prompt's box over a station's floor, that
   floor, and the station's metal door from outside. *)
let misread_as_rock =
  [ "station-counter-prompt"; "none-station-hall"; "none-station-door-near" ]

(* As pale as the boulder, but smooth. *)
let river_bed =
  [
    "river-bed-sunlit-bank";
    "river-bed-from-bank";
    "river-bed-open";
    "river-bed-shadow-beside";
    "river-bed-crossing";
    "river-bed-low-bank";
  ]

let expected =
  let all floor = List.map (fun name -> (name, floor)) in
  all (Some Grass) grass @ all (Some Cave_stone) cave
  @ all None
      (lit_overhead @ shaded_gravel @ open_shade @ mixed @ rock_face @ river_bed)

(* On grass, but in deep shade or with other ground beside it. *)
let partly_grass =
  [
    "none-grass-before-cave-mouth";
    "girafarig-shade-alert";
    "rock-in-shade-penny-near";
  ]

(* The shoes are on the last of the grass; gravel or rock ahead fills most of the
   probe's box. *)
let misread_as_bare =
  [
    "station-doorstep-in-shade";
    "rock-in-shade-beam-and-arven";
    "rock-half-in-shade";
  ]

let bare =
  List.map fst expected
  |> List.filter (fun name ->
         not
           (List.mem name
              (grass @ partly_grass @ misread_as_bare @ rock_face
             @ misread_as_rock)))

let on_grass_expected =
  let all answer = List.map (fun name -> (name, answer)) in
  all (Some true) grass
  @ all None (partly_grass @ rock_face @ misread_as_rock)
  @ all (Some false) (bare @ misread_as_bare)

let shifts = 9

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let pictures = fixture "floor-underfoot"
let shifted = fixture "floor-underfoot.shifted"
let name_of path = Filename.remove_extension (Filename.basename path)
let measured probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let name_floor = function
  | Some Grass -> "grass"
  | Some Cave_stone -> "cave stone"
  | None -> "neither"

let floor = equal_to ~printer:name_floor

let test_picture (path, probes) =
  path >:: fun _ ->
  assert_that
    (read (measured probes))
    (floor (List.assoc (name_of path) expected))

let answer =
  equal_to ~printer:(Option.fold ~none:"neither" ~some:string_of_bool)

let test_on_grass (path, probes) =
  path >:: fun _ ->
  assert_that
    (on_grass (measured probes))
    (answer (List.assoc (name_of path) on_grass_expected))

let test_never_answers wrong names (path, probes) =
  path >:: fun _ ->
  if List.mem (name_of path) names then
    assert_that (on_grass (measured probes)) (not_ (answer (Some wrong)))

let test_stays_bare names (path, probes) =
  path >:: fun _ ->
  if List.mem (name_of path) names then
    assert_that (on_grass (measured probes)) (answer (Some false))

(* A shift may leave a floor unread, never take it for the other. *)
let test_never_the_other names other (path, probes) =
  path >:: fun _ ->
  if List.mem (name_of path) names then
    assert_that (read (measured probes)) (not_ (floor (Some other)))

let test_every_picture _ =
  let count = equal_to ~printer:string_of_int in
  let n = List.length expected in
  assert_that (List.length pictures) (count n);
  assert_that (List.length shifted) (count (shifts * n))

let test_missing_probe _ =
  let probes =
    List.assoc_opt "images/floor-underfoot/cave-tunnel.jpg" pictures
  in
  assert_that probes
    (is_some_and
       (all_of
          [
            field (fun p -> read (measured p)) (floor (Some Cave_stone));
            field (fun p -> read (measured (List.tl p))) (floor None);
            field
              (fun p ->
                read
                  (measured (List.remove_assoc "sv.floor_underfoot.overhead" p)))
              (floor None);
            field (fun p -> read (measured [ List.hd p ])) (floor None);
          ]))

let test_on_grass_without_its_probe _ =
  let probes =
    List.assoc_opt "images/floor-underfoot/grass-in-sun.jpg" pictures
  in
  assert_that probes
    (is_some_and
       (all_of
          [
            field (fun p -> on_grass (measured p)) (answer (Some true));
            field (fun p -> on_grass (measured (List.tl p))) (answer None);
          ]))

let print_headroom label pictures =
  let values names value =
    List.filter_map
      (fun (path, probes) ->
        if List.mem (name_of path) names then value (measured probes) else None)
      pictures
  in
  let least = List.fold_left Float.min 1. in
  let most = List.fold_left Float.max (-1.) in
  Printf.printf
    "floor-underfoot, %s: grass leads by %.2f at least on grass (0.40 needed) \
     and by %.2f at most in the cave (-0.40 needed); of the view %.3f is grass \
     at most in the cave (under 0.030 needed) and %.3f at least on shaded \
     gravel; of the top of the picture %.3f is near black at least in the cave \
     (0.450 needed) and %.3f at most in open shade\n\
     %!"
    label
    (least (values grass lead))
    (most (values cave lead))
    (most (values cave grass_in_view))
    (least (values shaded_gravel grass_in_view))
    (least (values cave dark_overhead))
    (most (values open_shade dark_overhead))

let print_rock_headroom label pictures =
  let shares names =
    List.filter_map
      (fun (path, probes) ->
        if List.mem (name_of path) names then pale_and_dark (measured probes)
        else None)
      pictures
  in
  let faces = shares rock_face in
  let least part = List.fold_left (fun a s -> Float.min a (part s)) 1. faces in
  let darkest_if_pale names =
    shares names
    |> List.filter (fun (pale, _) -> pale >= 0.3)
    |> List.fold_left (fun a (_, dark) -> Float.max a dark) 0.
  in
  Printf.printf
    "floor-underfoot, %s: a boulder's face is %.3f pale at least (0.300 \
     needed) and %.3f dark at least (0.060 needed); where as pale, a river's \
     bed is %.3f dark at most and any bare ground %.3f\n\
     %!"
    label (least fst) (least snd)
    (darkest_if_pale river_bed)
    (darkest_if_pale bare)

let () =
  print_headroom "as captured" pictures;
  print_headroom "colours shifted" shifted;
  print_rock_headroom "as captured" pictures;
  print_rock_headroom "colours shifted" shifted;
  run_test_tt_main
    ("sv floor_underfoot"
    >::: [
           "every picture is there" >:: test_every_picture;
           "nothing with a probe missing" >:: test_missing_probe;
           "pictures" >::: List.map test_picture pictures;
           "on grass or not" >::: List.map test_on_grass pictures;
           "neither without its probe" >:: test_on_grass_without_its_probe;
           "shifted grass is not bare"
           >::: List.map (test_never_answers false grass) shifted;
           "shifted bare ground is no grass"
           >::: List.map (test_never_answers true bare) shifted;
           "shifted river bed stays bare"
           >::: List.map (test_stays_bare river_bed) shifted;
           "shifted rock face is no ground"
           >::: List.map (test_never_answers false rock_face) shifted;
           "shifted rock face is no grass"
           >::: List.map (test_never_answers true rock_face) shifted;
           "shifted grass is no cave"
           >::: List.map (test_never_the_other grass Cave_stone) shifted;
           "shifted shade in the open is no cave"
           >::: List.map (test_never_the_other open_shade Cave_stone) shifted;
           "shifted shaded gravel is no cave"
           >::: List.map (test_never_the_other shaded_gravel Cave_stone) shifted;
           "shifted cave is no grass"
           >::: List.map (test_never_the_other cave Grass) shifted;
         ])
