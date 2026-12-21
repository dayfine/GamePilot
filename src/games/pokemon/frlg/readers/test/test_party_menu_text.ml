(* Party_menu_text on the lab Switch's party menus (console runs' frames,
   images/party/switch/party-menu-text-20261209/): the same party on several runs
   (same-*/), the same frames in shift_frame.py's nine colour shifts, and pairs
   where the party changed: HP (hp/), a level or the HP numbers with it
   (level/), the order (order/), a member (species/) and a status badge
   (status/). Each test prints its headroom: how far the same party's pixels
   moved against pixel_tolerance, and how many pixels a change moved. Fixtures
   by regen_fixtures.sh party_menu_text. *)

open OUnit2
open Matchers
open Frlg_readers

let real =
  Image_probe_fixtures.read_image_probes
    "fixtures/party_menu_text.switch.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes
    "fixtures/party_menu_text.switch.shifted.probes.jsonl"

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }
let group img = Filename.basename (Filename.dirname img)

let starts_with prefix s =
  String.length s >= String.length prefix
  && String.sub s 0 (String.length prefix) = prefix

let look_of probes =
  match Party_menu_text.read (measurements probes) with
  | Some t -> t
  | None -> assert_failure "no look"

(* The frame of this run and frame number, in any group. *)
let look name =
  match List.find_opt (fun (img, _) -> Filename.basename img = name) real with
  | Some (_, probes) -> look_of probes
  | None -> assert_failure ("no frame " ^ name)

let in_groups prefix =
  List.filter (fun (img, _) -> starts_with prefix (group img)) real

let test_reads_party_frames_only _ =
  List.iter
    (fun (img, probes) ->
      let read = Party_menu_text.read (measurements probes) in
      if group img = "not-party" then assert_that read is_none
      else assert_that read (is_some_and __))
    real;
  assert_that (in_groups "not-party") (size_is 2)

(* Every pair of frames in one same-* group. *)
let same_pairs () =
  let frames = in_groups "same-" in
  List.concat_map
    (fun (a, pa) ->
      List.filter_map
        (fun (b, pb) ->
          if group a = group b && a < b then Some (look_of pa, look_of pb)
          else None)
        frames)
    frames

let test_same_party_on_other_runs _ =
  let pairs = same_pairs () in
  assert_that (List.length pairs) (ge (module Int_ord) 5);
  let largest =
    List.fold_left
      (fun acc (a, b) ->
        assert_that (Party_menu_text.differing_pixels a b) (equal_to 0);
        assert_that (Party_menu_text.same a b) (equal_to true);
        max acc (Party_menu_text.largest_move a b))
      0 pairs
  in
  Printf.printf "same party, %d pairs: largest move %d of %d\n"
    (List.length pairs) largest Party_menu_text.pixel_tolerance;
  assert_that largest (lt (module Int_ord) Party_menu_text.pixel_tolerance)

let test_groups_differ _ =
  let by_group = List.map (fun (img, probes) -> (group img, probes)) real in
  let firsts =
    List.sort_uniq compare (List.map fst by_group)
    |> List.filter (starts_with "same-")
    |> List.map (fun g -> look_of (List.assoc g by_group))
  in
  List.iteri
    (fun i a ->
      List.iteri
        (fun j b ->
          if i < j then assert_that (Party_menu_text.same a b) (equal_to false))
        firsts)
    firsts

(* Each shifted frame against the frame it was made from. *)
let test_shifted_frames_same _ =
  assert_that (List.length shifted) (ge (module Int_ord) 60);
  let largest =
    List.fold_left
      (fun acc (img, probes) ->
        let original = look (Filename.basename img) in
        let t = look_of probes in
        assert_that (Party_menu_text.differing_pixels original t) (equal_to 0);
        max acc (Party_menu_text.largest_move original t))
      0 shifted
  in
  Printf.printf "nine colour shifts, %d frames: largest move %d of %d\n"
    (List.length shifted) largest Party_menu_text.pixel_tolerance

let slots_text slots = String.concat ", " (List.map string_of_int slots)

(* A changed party: the slots that differ, and the fewest pixels any of these
   pairs moved. *)
let changed what pairs =
  let fewest =
    List.fold_left
      (fun acc (a, b, slots) ->
        let ta = look a and tb = look b in
        assert_that (Party_menu_text.same ta tb) (equal_to false);
        assert_that
          (Party_menu_text.differing_slots ta tb)
          (equal_to ~printer:slots_text slots);
        min acc (Party_menu_text.differing_pixels ta tb))
      max_int pairs
  in
  Printf.printf "%s, %d pairs: at least %d pixels differ\n" what
    (List.length pairs) fewest

let test_hp_changed _ =
  changed "HP changed"
    [
      ( "11-30-15-switch-drowzee-testing-1-000651.jpg",
        "11-30-15-switch-drowzee-testing-1-000780.jpg",
        [ 6 ] );
    ]

let test_level_changed _ =
  changed "a level changed"
    [
      ( "12-09-73-mt-ember-moltres-front-preflight-1-000028.jpg",
        "12-09-90-candy-blastoise-preflight-1-000028.jpg",
        [ 4 ] );
      ( "11-30-31b-level-parasect-testing-2-000516.jpg",
        "11-30-31b-level-parasect-testing-2-000541.jpg",
        [ 1 ] );
    ]

let test_order_changed _ =
  changed "the order changed"
    [
      ( "11-24-mg-04b-testing-11-000023.jpg",
        "11-24-tt-01-preflight-1-000028.jpg",
        [ 1; 2; 3; 6 ] );
    ]

let test_member_or_status_changed _ =
  changed "a member or a status changed"
    [
      ( "11-27-01-deposit-eevee-testing-1-000024.jpg",
        "11-27-01-train-scyther-and-deposit-testing-1-000026.jpg",
        [ 6 ] );
      ( "11-29-04-pc-rare-candies-testing-1-000029.jpg",
        "11-30-09-shiny-shellder-testing-1-000029.jpg",
        [ 1 ] );
    ]

let test_json_round_trip _ =
  let t = look "12-09-07-celio-asks-for-ruby-preflight-1-000025.jpg" in
  match Party_menu_text.of_json ~where:"" (Party_menu_text.to_json t) with
  | Ok back ->
      assert_that (Party_menu_text.differing_pixels t back) (equal_to 0)
  | Error e -> assert_failure e

let test_json_rejects_wrong_boxes _ =
  assert_that (Party_menu_text.of_json ~where:"x: " (`List [])) is_error;
  assert_that
    (Party_menu_text.of_json ~where:"x: "
       (`List
          (List.init 18 (fun _ ->
               `Assoc
                 [
                   ("width", `Int 2);
                   ("height", `Int 2);
                   ("pixels", `String "AAA=");
                 ]))))
    is_error

let () =
  run_test_tt_main
    ("party menu text"
    >::: [
           "reads party frames only" >:: test_reads_party_frames_only;
           "same party on other runs" >:: test_same_party_on_other_runs;
           "different parties differ" >:: test_groups_differ;
           "shifted frames are the same" >:: test_shifted_frames_same;
           "HP changed" >:: test_hp_changed;
           "a level changed" >:: test_level_changed;
           "the order changed" >:: test_order_changed;
           "a member or a status changed" >:: test_member_or_status_changed;
           "JSON round trip" >:: test_json_round_trip;
           "JSON rejects wrong boxes" >:: test_json_rejects_wrong_boxes;
         ])
