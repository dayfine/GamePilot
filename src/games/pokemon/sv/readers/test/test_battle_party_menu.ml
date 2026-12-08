(* Sv_readers.Battle_party_menu: detects slots 0..5 on the forced-switch party
   overlay when one slot is SV yellow and at least one other slot is solid SV
   dark navy, and rejects non-party screens.

   Fakes: [measurements_of_slots] builds synthetic [Wire.Color_stats] probe
   results standing in for the daemon's six [Box_color] probes. The recorded
   frames are the six probes' values from console A's wire logs of
   2026-12-07: Scarlet's party list after a faint in 05.06 testing-8 (seq 5619,
   7405, 7407, 7408) and the Levincia court under Nemona's Terastallize in
   05.05 testing-19 (seq 6467 to 6472), each also shifted as another capture
   card might show it (brightness times 0.9 and 1.1, one channel plus or
   minus 12, 10% toward mid-grey), except two list frames that sit near the
   shared yellow and lit-row limits. *)

open OUnit2
open Matchers
open Sv_readers

let stats (r, g, b) sd : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = sd; g = sd; b = sd } }

let yellow = stats (245.0, 205.0, 10.0) 5.0
let navy = stats (40.0, 62.0, 82.0) 2.0
let grass = stats (95.0, 170.0, 65.0) 18.0

let recorded ((r, g, b), (sr, sg, sb)) : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = sr; g = sg; b = sb } }

(* Console A's party list after a faint, cursor on slot 0, steady. *)
let party_lists =
  [
    [
      ((251.1, 201.87, 0.07), (1.97, 1.35, 1.66));
      ((49.34, 65.52, 88.62), (8.41, 6.44, 11.45));
      ((47.48, 66.81, 91.34), (1.84, 1.37, 1.83));
      ((112.27, 118.77, 144.22), (6.22, 5.44, 5.86));
      ((99.3, 106.55, 133.06), (12.53, 11.81, 11.61));
      ((91.18, 104.96, 130.19), (7.63, 17.37, 17.69));
    ];
    [
      ((249.91, 200.04, 0.07), (1.89, 1.32, 1.64));
      ((43.88, 60.97, 84.48), (9.09, 5.9, 10.67));
      ((41.47, 62.05, 86.58), (1.6, 1.11, 0.49));
      ((96.97, 105.6, 130.95), (4.43, 3.68, 3.68));
      ((87.68, 97.72, 123.33), (8.97, 8.11, 8.15));
      ((82.97, 95.62, 122.44), (5.02, 11.19, 12.78));
    ];
  ]

(* The same list as it fades in (yellow's green 180) and with a lit row of red
   71 and green 84: within 12 of the shared yellow and lit-row tests'
   limits, so read only as captured. *)
let edge_party_lists =
  [
    [
      ((222.82, 180.03, 6.29), (26.43, 27.05, 7.35));
      ((51.5, 72.25, 96.51), (1.51, 0.99, 1.45));
      ((50.86, 71.86, 95.57), (0.42, 0.42, 0.74));
      ((73.89, 85.89, 111.69), (1.08, 1.08, 1.09));
      ((80.92, 101.09, 128.55), (1.13, 1.0, 3.98));
      ((82.0, 102.0, 132.71), (0.0, 0.0, 0.91));
    ];
    [
      ((234.42, 194.28, 14.35), (2.25, 1.46, 2.24));
      ((71.46, 84.26, 108.24), (6.01, 7.78, 12.52));
      ((70.9, 85.94, 111.22), (3.82, 3.4, 3.68));
      ((144.72, 144.76, 172.79), (10.06, 8.58, 9.8));
      ((122.94, 124.78, 153.42), (21.44, 19.22, 20.49));
      ((109.71, 121.52, 149.18), (14.24, 28.07, 30.6));
    ];
  ]

(* The Levincia court's yellow floor behind slot 4 or 5 and a lit, even row
   beside it, as Nemona's Pokemon terastallizes: no party list. *)
let tera_court =
  [
    [
      ((116.94, 120.63, 140.06), (27.25, 27.56, 24.37));
      ((89.16, 131.25, 129.11), (3.33, 17.04, 2.47));
      ((100.81, 130.18, 157.8), (2.72, 3.32, 2.92));
      ((130.56, 161.47, 170.27), (16.24, 11.88, 18.29));
      ((206.9, 189.05, 56.78), (3.17, 2.05, 3.9));
      ((169.32, 195.09, 149.83), (61.5, 34.45, 57.12));
    ];
    [
      ((115.61, 123.75, 144.88), (64.46, 60.16, 50.3));
      ((87.37, 125.06, 128.84), (4.11, 14.99, 2.75));
      ((93.45, 121.83, 150.86), (3.86, 4.76, 3.6));
      ((121.69, 154.2, 172.79), (2.47, 4.91, 2.08));
      ((201.49, 180.17, 59.65), (8.7, 16.57, 10.94));
      ((81.86, 151.47, 236.7), (35.22, 17.14, 39.05));
    ];
    [
      ((149.67, 155.48, 180.09), (53.04, 46.9, 25.9));
      ((93.7, 103.63, 125.07), (49.69, 50.48, 48.77));
      ((93.33, 102.39, 90.62), (29.38, 31.91, 34.53));
      ((115.64, 145.91, 166.04), (2.56, 4.06, 1.98));
      ((130.02, 102.48, 89.22), (70.9, 37.37, 19.84));
      ((210.86, 190.06, 59.26), (10.52, 3.8, 14.96));
    ];
    [
      ((194.24, 200.02, 218.61), (52.78, 43.82, 23.25));
      ((123.28, 141.52, 172.79), (24.72, 21.73, 18.75));
      ((80.56, 95.61, 111.46), (7.78, 17.22, 25.69));
      ((111.1, 142.03, 164.34), (2.56, 4.27, 1.83));
      ((98.54, 106.03, 73.37), (69.93, 65.03, 22.73));
      ((211.14, 188.88, 57.07), (1.47, 1.59, 1.27));
    ];
    [
      ((167.11, 191.39, 217.75), (48.13, 33.86, 21.09));
      ((121.99, 166.55, 204.71), (24.0, 21.84, 21.87));
      ((84.08, 105.83, 127.47), (2.23, 2.63, 1.42));
      ((105.45, 136.99, 160.46), (3.19, 4.59, 2.48));
      ((125.57, 142.17, 121.33), (47.53, 48.22, 53.29));
      ((208.84, 186.97, 56.02), (1.71, 1.02, 1.08));
    ];
  ]

let clamp v = Float.min 255. (Float.max 0. v)

(* The capture-card shifts of dev/reader_fixtures/shift_frame.py, applied to a
   probe's mean. *)
let shifts =
  let each f (r, g, b) = (clamp (f r), clamp (f g), clamp (f b)) in
  let grey v = v +. (0.1 *. (128. -. v)) in
  [
    ("as captured", Fun.id);
    ("x0.9", each (fun v -> v *. 0.9));
    ("x1.1", each (fun v -> v *. 1.1));
    ("r+12", fun (r, g, b) -> (clamp (r +. 12.), g, b));
    ("r-12", fun (r, g, b) -> (clamp (r -. 12.), g, b));
    ("g+12", fun (r, g, b) -> (r, clamp (g +. 12.), b));
    ("g-12", fun (r, g, b) -> (r, clamp (g -. 12.), b));
    ("b+12", fun (r, g, b) -> (r, g, clamp (b +. 12.)));
    ("b-12", fun (r, g, b) -> (r, g, clamp (b -. 12.)));
    ("grey 10%", each grey);
  ]

let measurements_of_slots rows : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      List.mapi
        (fun i v -> (Printf.sprintf "sv.battle_party_menu.%d" i, v))
        rows;
  }

let test_each_slot _ =
  for expected = 0 to 5 do
    let rows = List.init 6 (fun i -> if i = expected then yellow else navy) in
    assert_that
      (Battle_party_menu.read (measurements_of_slots rows))
      (is_some_and (equal_to ~printer:string_of_int expected))
  done

let test_small_party _ =
  assert_that
    (Battle_party_menu.read
       (measurements_of_slots [ navy; yellow; grass; grass; grass; grass ]))
    (is_some_and (equal_to ~printer:string_of_int 1))

let test_non_party_rejected _ =
  assert_that
    (Battle_party_menu.read
       (measurements_of_slots (List.init 6 (fun _ -> navy))))
    is_none;
  assert_that
    (Battle_party_menu.read
       (measurements_of_slots [ yellow; yellow; navy; navy; navy; navy ]))
    is_none;
  assert_that
    (Battle_party_menu.read { seq = 1; t_ms = 0.; probes = [] })
    is_none

let shifted shift frame =
  measurements_of_slots
    (List.map (fun (mean, sd) -> recorded (shift mean, sd)) frame)

let test_recorded_party_lists _ =
  List.iter
    (fun (name, shift) ->
      List.iter
        (fun frame ->
          assert_that
            (name, Battle_party_menu.read (shifted shift frame))
            (pair (equal_to name)
               (is_some_and (equal_to ~printer:string_of_int 0))))
        party_lists)
    shifts;
  List.iter
    (fun frame ->
      assert_that
        (Battle_party_menu.read
           (measurements_of_slots (List.map recorded frame)))
        (is_some_and (equal_to ~printer:string_of_int 0)))
    edge_party_lists

let test_tera_court_rejected _ =
  List.iter
    (fun (name, shift) ->
      List.iter
        (fun frame ->
          assert_that
            (name, Battle_party_menu.read (shifted shift frame))
            (pair (equal_to name) is_none))
        tera_court)
    shifts

let () =
  run_test_tt_main
    ("Sv_readers.Battle_party_menu"
    >::: [
           "detects slots 0 to 5" >:: test_each_slot;
           "accepts 2-Pokemon party" >:: test_small_party;
           "rejects non-party combinations" >:: test_non_party_rejected;
           "reads console party lists, shifted too"
           >:: test_recorded_party_lists;
           "rejects a yellow court under Terastallize, shifted too"
           >:: test_tera_court_rejected;
         ])
