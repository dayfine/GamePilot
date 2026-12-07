(* Party_health reader tests on real mGBA and Switch party screen frames, their
   9 colour shifts (dev/reader_fixtures/shift_frame.py), and synthetic status
   badges (PSN, PAR, BRN, SLP, FNT from pret pokefirered's sStatusIconColors
   mixed with 25% white letters, shifted the same way). Fixtures are generated
   by regen_fixtures.sh party_health. *)

open OUnit2
open Matchers
open Frlg_readers

type status = Party_health.status = Healthy | Statused [@@deriving show]

let mgba_real =
  Image_probe_fixtures.read_image_probes
    "fixtures/party_health.mgba.probes.jsonl"

let mgba_shifted =
  Image_probe_fixtures.read_image_probes
    "fixtures/party_health.mgba.shifted.probes.jsonl"

let switch_real =
  Image_probe_fixtures.read_image_probes
    "fixtures/party_health.switch.probes.jsonl"

let switch_shifted =
  Image_probe_fixtures.read_image_probes
    "fixtures/party_health.switch.shifted.probes.jsonl"

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }
let is_status s = equal_to ~printer:show_status s
let is_float f = equal_to ~printer:string_of_float f

let find_frame name frames =
  List.find (fun (img, _) -> Filename.basename img = name) frames
  |> snd |> measurements

let test_mgba_mg05_hp_and_status _ =
  let m = find_frame "mg05-party.png" mgba_real in
  let all = Party_health.read_all m in
  assert_that all (size_is 6);
  let expected_hp = [ 12; 6; 9; 12; 12; 12 ] in
  List.iter2
    (fun (h : Party_health.member_health) segs ->
      assert_that h.hp_ratio (is_some_and (is_float (float_of_int segs /. 12.)));
      assert_that h.status (is_some_and (is_status Healthy)))
    all expected_hp

let test_switch_single_member _ =
  List.iter
    (fun (_, probes) ->
      let m = measurements probes in
      let all = Party_health.read_all m in
      assert_that all (size_is 1);
      assert_that (List.hd all).hp_ratio (is_some_and (is_float 1.0));
      assert_that (List.hd all).status (is_some_and (is_status Healthy));
      assert_that (Party_health.hp_ratio m 2) is_none;
      assert_that (Party_health.status m 2) is_none)
    switch_real

let healthy_slots_of img count =
  match Filename.basename img with
  | "party-statuses-and-hp.png" -> [ 1 ]
  | "party-lead-psn.png" -> [ 2; 3; 4; 5; 6 ]
  | _ -> List.init count (fun i -> i + 1)

let healthy_margins frames =
  List.concat_map
    (fun (img, probes) ->
      let m = measurements probes in
      if not (Party_menu.party_menu m) then []
      else
        let slots = healthy_slots_of img (Party_menu.members m) in
        List.filter_map (Party_health.status_margins m) slots)
    frames

let test_all_healthy_frames_and_shifts _ =
  let all_frames = mgba_real @ mgba_shifted @ switch_real @ switch_shifted in
  let margins = healthy_margins all_frames in
  assert_that (List.length margins) (ge (module Int_ord) 200);
  let max_red =
    List.fold_left
      (fun acc (mg : Party_health.status_margins) -> Float.max acc mg.red_share)
      0. margins
  in
  let min_blue =
    List.fold_left
      (fun acc (mg : Party_health.status_margins) ->
        Float.min acc mg.blue_share)
      1. margins
  in
  assert_that max_red (le (module Float_ord) Party_health.healthy_max_red_share);
  assert_that min_blue
    (ge (module Float_ord) Party_health.healthy_min_blue_share)

(* Synthetic status badges: pret sStatusIconColors mixed with 25% white letters,
   plus all 9 shift_frame.py perturbations, substituted into slot 2 of a real
   party frame. *)
let clamp v = Float.max 0. (Float.min 255. v)

let shifts (r, g, b) =
  [
    (r, g, b);
    (clamp (r *. 0.9), clamp (g *. 0.9), clamp (b *. 0.9));
    (clamp (r *. 1.1), clamp (g *. 1.1), clamp (b *. 1.1));
    (clamp (r +. 12.), g, b);
    (clamp (r -. 12.), g, b);
    (r, clamp (g +. 12.), b);
    (r, clamp (g -. 12.), b);
    (r, g, clamp (b +. 12.));
    (r, g, clamp (b -. 12.));
    ((r *. 0.9) +. 12.75, (g *. 0.9) +. 12.75, (b *. 0.9) +. 12.75);
  ]

let badge_rgb (r, g, b) =
  ( (0.75 *. r) +. (0.25 *. 255.),
    (0.75 *. g) +. (0.25 *. 255.),
    (0.75 *. b) +. (0.25 *. 255.) )

let with_slot_status probes slot (r, g, b) =
  let id = Printf.sprintf "party.status.%d" slot in
  let stat =
    Wire.Color_stats
      { mean = { Wire.r; g; b }; stddev = { Wire.r = 25.; g = 25.; b = 25. } }
  in
  (id, stat) :: List.filter (fun (k, _) -> k <> id) probes

let test_status_badges_shifted _ =
  let base_probes =
    List.find
      (fun (img, _) -> Filename.basename img = "mg05-party.png")
      mgba_real
    |> snd
  in
  let badges =
    [
      (198., 99., 198.);
      (190., 190., 24.);
      (231., 115., 82.);
      (165., 165., 140.);
      (224., 80., 80.);
    ]
  in
  List.iter
    (fun rgb ->
      List.iter
        (fun shifted_rgb ->
          let m = measurements (with_slot_status base_probes 2 shifted_rgb) in
          assert_that (Party_health.status m 2)
            (is_some_and (is_status Statused)))
        (shifts (badge_rgb rgb)))
    badges

let check_real_frame name expected_hp expected_st =
  let real_m = find_frame name mgba_real in
  let all = Party_health.read_all real_m in
  assert_that all (size_is 6);
  List.iter2
    (fun (h : Party_health.member_health) (segs, st) ->
      assert_that h.hp_ratio (is_some_and (is_float (float_of_int segs /. 12.)));
      assert_that h.status (is_some_and (is_status st)))
    all
    (List.combine expected_hp expected_st);
  let shifted_frames =
    List.filter (fun (img, _) -> Filename.basename img = name) mgba_shifted
  in
  assert_that shifted_frames (size_is 9);
  List.iter
    (fun (_, probes) ->
      let m = measurements probes in
      if Party_menu.party_menu m then
        List.iteri
          (fun i st ->
            assert_that
              (Party_health.status m (i + 1))
              (is_some_and (is_status st)))
          expected_st)
    shifted_frames

let test_mgba_real_statuses_and_shifts _ =
  check_real_frame "party-statuses-and-hp.png" [ 12; 5; 9; 2; 12; 0 ]
    Party_health.[ Healthy; Statused; Statused; Statused; Statused; Statused ];
  check_real_frame "party-lead-psn.png" [ 4; 12; 12; 12; 12; 12 ]
    Party_health.[ Statused; Healthy; Healthy; Healthy; Healthy; Healthy ]

let () =
  run_test_tt_main
    ("party health readers"
    >::: [
           "mgba mg05-party HP bars and healthy status"
           >:: test_mgba_mg05_hp_and_status;
           "mgba real PSN/PAR/BRN/SLP/FNT badges and damaged HP across shifts"
           >:: test_mgba_real_statuses_and_shifts;
           "switch single member and empty slots" >:: test_switch_single_member;
           "all real and shifted healthy frames headroom"
           >:: test_all_healthy_frames_and_shifts;
           "synthetic status badges across all 10 shifts"
           >:: test_status_badges_shifted;
         ])
