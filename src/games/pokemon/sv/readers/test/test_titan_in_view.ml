(* Titan_in_view on console A's frames of the rides at Great Tusk and a
   look-around on foot (images/titan, 640 wide): Great Tusk on a ridge at
   noon, far off by rocks, beside a wild Donphan, near at the right edge, and
   at dusk at the left, each with the place of its middle as seen in the
   frame; and with no Titan a boulder under a cliff, the ride turned sideways
   with its crest high, cliffs at dusk, rocks at noon and a wild Pokémon on
   the sand as a fled battle ends. One frame is a stated limit: Great Tusk
   inside the dust it raises has no colour left and reads as nothing.

   Each frame with its colours shifted as another capture card might show it
   (fixtures/titan.shifted.probes.jsonl, regen_fixture.sh) reads the same,
   but for [shifted_misreads]: the fled battle's pink wild Pokémon, close to
   the camera, passes for a far Titan on some shifted copies. The reader is
   for the overworld, where no frame here misreads; the test fails when a
   read leaves or joins the list.

   The headroom lines print the fewest pixels of a Titan read and the most of
   a frame with none, against the limit, with and without the fled battle. *)

open OUnit2
open Matchers
module T = Sv_readers.Titan_in_view

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

(* The Titan's middle, across the screen from its centre, by eye. *)
let expected =
  [
    ("tusk-ridge-riding", Some 0.01);
    ("tusk-far-by-rocks-on-foot", Some (-0.05));
    ("tusk-by-donphan-riding", Some 0.17);
    ("tusk-near-right-riding", Some 0.39);
    ("tusk-dusk-left-riding", Some (-0.34));
    ("tusk-in-dust-riding", None);
    ("no-titan-boulder-riding", None);
    ("no-titan-ride-sideways", None);
    ("no-titan-dusk-cliffs-on-foot", None);
    ("no-titan-rocks-on-foot", None);
    ("no-titan-wild-pokemon-fled", None);
  ]

let frames = fixture "fixtures/titan.probes.jsonl"
let shifted = fixture "fixtures/titan.shifted.probes.jsonl"
let shifts = 9
let off_by = 0.06

let at x =
  field
    (fun (s : T.sighting) -> s.x_offset)
    (is_between (module Float_ord) ~low:(x -. off_by) ~high:(x +. off_by))

(* Shifted copies of no-titan-wild-pokemon-fled that read as a Titan. *)
let shifted_misreads =
  List.map
    (fun shift -> shift ^ "/no-titan-wild-pokemon-fled.jpg")
    [ "bplus12"; "bright110"; "gminus12"; "rplus12" ]

let assert_read path probes =
  let read = T.read (measurements probes) in
  match List.assoc (frame_name path) expected with
  | Some x -> assert_that read (is_some_and (at x))
  | None when List.mem path shifted_misreads ->
      assert_that read (is_some_and __)
  | None -> assert_that read is_none

let case (path, probes) = path >:: fun _ -> assert_read path probes

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let missing_probe _ = assert_that (T.shown (measurements [])) (equal_to false)
let fled = "no-titan-wild-pokemon-fled"

let strengths ?(but = "") ~titan set =
  List.filter_map
    (fun (path, probes) ->
      let name = frame_name path in
      if name <> but && Option.is_some (List.assoc name expected) = titan then
        Some
          (match T.candidate (measurements probes) with
          | Some s -> s.strength
          | None -> 0.)
      else None)
    set

let least = List.fold_left Float.min Float.infinity
let most = List.fold_left Float.max 0.

let headroom _ =
  let all = frames @ shifted in
  let weakest_yes = least (strengths ~titan:true all)
  and strongest_no = most (strengths ~but:fled ~titan:false all) in
  Printf.printf
    "titan in view: weakest yes %.0f px, strongest no %.0f px (shifts \
     included: %.0f, %.0f; with the fled battle's frame %.0f, %.0f), limit %.0f\n"
    (least (strengths ~titan:true frames))
    (most (strengths ~but:fled ~titan:false frames))
    weakest_yes strongest_no
    (most (strengths ~titan:false frames))
    (most (strengths ~titan:false all))
    T.min_strength;
  assert_that
    (weakest_yes > T.min_strength && T.min_strength > strongest_no)
    (equal_to ~printer:string_of_bool
       ~msg:"the limit lies between every Titan and every overworld frame" true)

let () =
  run_test_tt_main
    ("SV Titan in view"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "no probe, no Titan" >:: missing_probe;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted)
