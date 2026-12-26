(* Sv_readers.Player_pack over Standout_pokemon's frames of our own console
   runs: the player running away from the camera, near and far, and none of the
   pack in view, a companion's red clothes or a red Pokémon among them. Each
   also with its colours shifted nine ways. *)
open OUnit2
open Matchers

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let width probes = Sv_readers.Player_pack.width { seq = 1; t_ms = 0.; probes }
let most_off want = 0.35 *. want

(* The pack across, in pixels of the 1920x1080 frame. *)
let expected =
  [
    ("girafarig-by-waterfall", Some 66.);
    ("corviknight-and-girafarig", Some 68.);
    ("girafarig-shade-far", Some 63.);
    ("none-penny-far-sun", Some 57.);
    ("girafarig-charging", Some 42.);
    ("none-companions-from-above", Some 33.);
    ("none-companions-running", None);
    ("talonflame-by-nemona", None);
    ("none-nemona-far-sun", None);
    ("none-river", None);
    ("none-tree-close", None);
    ("venomoth-and-arven-leaping", None);
  ]

let compared (path, _) = List.mem_assoc (frame_name path) expected
let frames = List.filter compared (fixture "standout-pokemon")
let want path = List.assoc (frame_name path) expected

let reads (path, probes) =
  assert_that (width probes)
    (match want path with
    | None -> is_none
    | Some want -> is_some_and (float_equal ~epsilon:(most_off want) want))

let every_frame_is_there _ = assert_that frames (size_is (List.length expected))

let right (path, probes) =
  match (want path, width probes) with
  | None, None -> true
  | Some want, Some got -> Float.abs (got -. want) <= most_off want
  | Some _, None | None, Some _ -> false

(* With more green the pack by the waterfall is read in part, and with redder
   colours a companion's clothes far off stand where a pack would. *)
let shifted_wrong =
  [
    "gminus12/none-nemona-far-sun.jpg";
    "gplus12/girafarig-by-waterfall.jpg";
    "rplus12/none-nemona-far-sun.jpg";
  ]

let shifted_colours _ =
  let shifted = List.filter compared (fixture "standout-pokemon.shifted") in
  let wrong = List.filter (fun frame -> not (right frame)) shifted in
  assert_that shifted (not_ is_empty);
  assert_that (List.map fst wrong)
    (equal_to ~printer:(String.concat ", ") shifted_wrong)

let () =
  let case ((path, _) as frame) = frame_name path >:: fun _ -> reads frame in
  run_test_tt_main
    ("Sv_readers.Player_pack"
    >::: ("every frame is there" >:: every_frame_is_there)
         :: ("shifted colours" >:: shifted_colours)
         :: List.map case frames)
