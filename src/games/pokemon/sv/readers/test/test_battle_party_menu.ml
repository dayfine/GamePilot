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
   shared yellow and lit-row limits. Violet's list in Atticus's battle, whose
   selected row carries the Pokémon's name, from 2026-12-09's 05.21 testing-16
   (seq 17837) and 99.81 testing-12 (seq 13518, 13535) and -13 (seq 17776);
   and Scarlet's Flamethrower close-ups on Montenevera's night stage that are
   no list, from 2026-12-10's 10.02 testing-3 (seq 4661, 4665), -4 (seq 3482,
   4843, 8278, 8296) and -5 (seq 4757, 6128, 6133, 8311). Violet's list after
   the partner fainted in a double, the cursor on Skeledirge, its icon in slot
   0's box, from 2026-12-10's 10.03 testing-3 (seq 10779, 11857, 12845, 13001)
   and 10.02 testing-8 (seq 14135, 15110). *)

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

(* Violet's list in Atticus's battle, the probe on the selected Pokémon's
   name: dark text on yellow, its green's stddev 0.73 to 1.10 times red's.
   Slot 0, 1, 0, 0. *)
let named_party_lists =
  [
    [
      ((234.37, 182.48, 1.67), (44.16, 44.57, 8.65));
      ((40.84, 61.25, 85.54), (39.45, 36.71, 32.41));
      ((34.34, 56.18, 78.24), (2.25, 2.49, 3.13));
      ((60.12, 76.24, 97.41), (2.92, 3.14, 5.73));
      ((64.81, 78.13, 105.04), (1.73, 2.06, 10.63));
      ((90.82, 96.67, 112.96), (1.45, 1.0, 1.3));
    ];
    [
      ((36.4, 52.27, 72.57), (13.72, 7.17, 15.04));
      ((240.19, 190.13, 1.99), (40.09, 29.5, 10.72));
      ((34.16, 56.07, 77.61), (2.35, 2.65, 3.49));
      ((58.57, 75.22, 96.17), (3.36, 3.4, 6.42));
      ((55.58, 72.33, 102.51), (2.29, 3.33, 13.16));
      ((90.7, 96.09, 112.26), (1.57, 1.32, 1.25));
    ];
    [
      ((207.73, 166.14, 1.77), (30.46, 33.58, 7.55));
      ((43.46, 63.24, 86.68), (35.27, 33.43, 29.79));
      ((39.63, 60.48, 81.21), (5.02, 4.77, 5.15));
      ((61.15, 76.41, 95.68), (6.91, 6.9, 7.09));
      ((61.67, 76.61, 104.51), (7.62, 6.7, 11.66));
      ((65.04, 81.34, 105.95), (3.52, 1.97, 1.58));
    ];
    [
      ((207.78, 166.07, 1.84), (30.49, 33.55, 7.52));
      ((43.22, 63.43, 86.78), (35.41, 33.32, 29.93));
      ((36.91, 58.24, 80.44), (1.66, 2.06, 3.91));
      ((61.69, 77.08, 98.39), (6.13, 5.81, 6.7));
      ((55.41, 71.95, 102.45), (3.31, 3.6, 13.58));
      ((91.03, 96.37, 113.33), (6.21, 4.42, 2.83));
    ];
  ]

let named_party_slots = [ 0; 1; 0; 0 ]

(* A Flamethrower's close-up beside Skeledirge on Montenevera's night stage,
   no list: a lit row in a yellow-to-orange gradient, its green's stddev 1.77
   to 10.6 times red's. *)
let flamethrower_flashes =
  [
    [
      ((30.2, 52.9, 80.09), (6.31, 7.89, 13.56));
      ((93.28, 74.26, 87.87), (55.97, 29.92, 16.62));
      ((236.43, 207.88, 13.96), (36.76, 75.58, 23.33));
      ((97.05, 83.93, 105.78), (36.89, 29.25, 27.69));
      ((137.05, 160.73, 193.43), (52.16, 62.58, 61.33));
      ((149.03, 176.85, 197.93), (49.04, 41.27, 32.73));
    ];
    [
      ((30.04, 52.68, 80.08), (6.28, 7.63, 13.39));
      ((84.62, 69.61, 88.63), (47.16, 23.53, 14.09));
      ((246.24, 225.62, 11.59), (23.27, 60.6, 20.77));
      ((116.36, 93.45, 100.62), (54.72, 38.57, 37.77));
      ((141.25, 166.36, 199.3), (50.24, 60.92, 59.8));
      ((148.23, 176.28, 197.56), (49.3, 41.43, 32.97));
    ];
    [
      ((29.57, 52.56, 79.86), (6.24, 7.56, 13.49));
      ((86.11, 85.1, 109.02), (47.6, 36.86, 32.81));
      ((241.86, 210.21, 22.86), (25.64, 73.84, 28.77));
      ((110.45, 89.78, 104.8), (48.57, 31.87, 34.54));
      ((142.91, 166.06, 196.57), (42.0, 53.69, 55.97));
      ((147.92, 175.69, 197.39), (49.44, 41.59, 32.96));
    ];
    [
      ((39.55, 63.35, 95.6), (10.84, 9.85, 9.16));
      ((240.45, 177.48, 24.26), (27.19, 70.96, 33.56));
      ((188.66, 191.68, 222.65), (13.6, 15.73, 17.91));
      ((186.81, 140.3, 186.34), (35.37, 63.45, 64.09));
      ((150.76, 135.47, 151.35), (36.65, 56.9, 67.04));
      ((166.95, 194.31, 202.32), (40.15, 32.0, 28.8));
    ];
    [
      ((32.98, 62.27, 98.23), (3.18, 4.82, 8.43));
      ((99.37, 53.67, 29.87), (65.84, 49.49, 19.13));
      ((230.66, 199.98, 19.6), (41.96, 80.63, 26.73));
      ((91.38, 80.73, 104.15), (30.11, 24.68, 24.74));
      ((141.48, 166.41, 195.85), (49.42, 60.79, 58.63));
      ((161.01, 187.83, 202.29), (43.27, 35.17, 29.38));
    ];
    [
      ((32.89, 67.02, 108.49), (2.57, 4.69, 6.46));
      ((63.83, 56.89, 85.05), (5.96, 3.57, 5.29));
      ((164.14, 54.63, 52.19), (33.79, 10.4, 29.47));
      ((254.5, 211.46, 27.63), (4.08, 43.25, 18.2));
      ((203.92, 131.6, 109.66), (47.65, 34.36, 71.34));
      ((154.46, 142.67, 169.21), (24.04, 24.31, 21.47));
    ];
    [
      ((87.16, 98.01, 108.13), (4.79, 4.18, 7.32));
      ((115.98, 102.99, 109.45), (36.66, 16.14, 14.06));
      ((244.52, 225.27, 11.25), (27.08, 61.28, 20.3));
      ((113.37, 89.69, 98.61), (53.45, 35.87, 34.67));
      ((141.71, 166.62, 198.98), (47.99, 58.38, 58.1));
      ((147.65, 175.36, 197.14), (49.72, 41.83, 33.23));
    ];
    [
      ((100.6, 110.74, 125.14), (2.46, 2.53, 4.01));
      ((243.02, 184.82, 33.84), (23.27, 59.09, 39.99));
      ((147.08, 152.4, 198.3), (10.57, 11.64, 15.77));
      ((142.1, 111.3, 166.15), (28.56, 49.95, 57.29));
      ((125.18, 121.49, 143.26), (31.18, 47.81, 61.86));
      ((165.51, 192.67, 201.82), (40.87, 32.83, 29.23));
    ];
    [
      ((74.13, 89.29, 108.77), (1.88, 2.05, 2.98));
      ((122.36, 93.16, 73.65), (56.4, 37.21, 25.52));
      ((228.07, 198.89, 15.8), (46.02, 81.29, 25.05));
      ((84.96, 75.11, 101.18), (28.81, 22.49, 23.01));
      ((135.05, 160.42, 191.61), (52.18, 63.33, 60.45));
      ((158.21, 185.42, 202.2), (44.53, 36.24, 29.79));
    ];
    [
      ((43.11, 60.94, 83.24), (6.62, 7.61, 12.36));
      ((113.13, 95.41, 100.88), (48.3, 23.47, 16.86));
      ((234.08, 206.51, 13.75), (39.67, 77.02, 22.44));
      ((93.19, 80.84, 104.48), (31.65, 24.21, 24.07));
      ((139.51, 163.31, 195.27), (47.48, 58.5, 58.68));
      ((148.39, 176.17, 197.6), (49.52, 41.43, 32.98));
    ];
  ]

(* Violet's send-in list after the partner fainted in Ryme's and MC Sledge's
   doubles: Skeledirge (slot 0, in battle) under the cursor, its icon in the
   box: green's stddev 1.70 to 2.20 times red's, as a fire's gradient, but
   blue's 9.4 to 13.4. Slot 1 the fainted partner, slot 2 Gardevoir. *)
let skeledirge_party_lists =
  [
    [
      ((245.73, 186.55, 2.06), (21.53, 36.62, 9.43));
      ((35.57, 56.42, 80.76), (26.32, 24.72, 22.07));
      ((32.18, 53.23, 78.51), (0.42, 0.61, 1.45));
      ((104.03, 99.93, 120.1), (9.57, 12.63, 18.91));
      ((100.86, 102.09, 119.99), (13.25, 9.47, 8.83));
      ((62.34, 75.55, 101.69), (7.4, 5.14, 3.6));
    ];
    [
      ((251.8, 218.6, 12.69), (16.36, 35.85, 13.38));
      ((35.57, 56.42, 80.76), (26.31, 24.71, 22.06));
      ((32.18, 53.23, 78.51), (0.42, 0.61, 1.45));
      ((103.78, 99.78, 119.7), (9.42, 12.58, 18.72));
      ((100.84, 102.09, 119.98), (13.26, 9.47, 8.84));
      ((62.32, 75.53, 101.67), (7.4, 5.14, 3.61));
    ];
    [
      ((245.72, 186.6, 2.03), (21.46, 36.57, 9.38));
      ((35.83, 56.76, 80.83), (26.23, 24.64, 21.97));
      ((36.21, 57.88, 81.99), (4.72, 4.67, 4.15));
      ((97.24, 94.66, 117.13), (10.92, 11.58, 15.3));
      ((101.87, 104.42, 121.62), (12.01, 9.12, 8.21));
      ((65.01, 77.09, 103.25), (7.29, 5.43, 3.92));
    ];
    [
      ((251.81, 219.45, 13.48), (16.44, 36.14, 13.23));
      ((36.41, 57.75, 81.32), (26.4, 24.54, 22.04));
      ((32.48, 53.78, 78.79), (0.69, 1.02, 1.41));
      ((104.83, 101.99, 120.12), (8.58, 11.82, 18.48));
      ((103.47, 106.89, 123.54), (11.08, 8.32, 7.67));
      ((68.59, 80.64, 105.26), (6.89, 5.07, 4.07));
    ];
    [
      ((245.39, 186.3, 2.03), (21.51, 36.53, 9.37));
      ((41.49, 63.35, 92.78), (39.42, 36.43, 31.37));
      ((43.2, 62.29, 91.35), (4.9, 5.12, 6.93));
      ((75.06, 109.4, 153.4), (0.87, 0.75, 1.18));
      ((66.22, 99.24, 145.03), (1.01, 1.42, 1.59));
      ((55.38, 81.9, 122.29), (7.06, 7.86, 8.51));
    ];
    [
      ((251.76, 218.55, 12.69), (16.42, 35.86, 13.22));
      ((42.32, 63.32, 90.67), (39.25, 36.42, 31.65));
      ((39.56, 60.41, 88.84), (2.36, 2.3, 3.68));
      ((72.81, 99.68, 136.47), (0.92, 1.19, 1.41));
      ((66.83, 91.95, 132.64), (0.54, 0.67, 1.32));
      ((59.3, 80.89, 115.66), (4.57, 5.35, 5.57));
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

(* As captured only: their yellow (red 208 to 240, green 166 to 190) lies
   within 12 of the shared yellow test's limits (200, 165), as the edge lists'.
   The texture test reads stddevs, which the shifts leave as they are. *)
let test_named_party_lists _ =
  List.iter2
    (fun frame slot ->
      assert_that
        (Battle_party_menu.read
           (measurements_of_slots (List.map recorded frame)))
        (is_some_and (equal_to ~printer:string_of_int slot)))
    named_party_lists named_party_slots

let test_skeledirge_party_lists _ =
  List.iter
    (fun (name, shift) ->
      List.iter
        (fun frame ->
          assert_that
            (name, Battle_party_menu.read (shifted shift frame))
            (pair (equal_to name)
               (is_some_and (equal_to ~printer:string_of_int 0))))
        skeledirge_party_lists)
    shifts

let test_flamethrower_rejected _ =
  List.iter
    (fun (name, shift) ->
      List.iter
        (fun frame ->
          assert_that
            (name, Battle_party_menu.read (shifted shift frame))
            (pair (equal_to name) is_none))
        flamethrower_flashes)
    shifts

(* The lit row of each frame: the one bright row, red and green over 200 and
   165. *)
let lit_row frame =
  List.find_opt (fun ((r, g, _), _) -> r >= 200. && g >= 165.) frame
  |> Option.map (fun (_, (sr, sg, sb)) -> (sr, sg, sb))

let g_over_r rows =
  List.filter_map lit_row rows |> List.map (fun (sr, sg, _) -> sg /. sr)

(* The shifts move means only, so the stddevs are as captured. *)
let headroom _ =
  let yes = g_over_r named_party_lists and no = g_over_r flamethrower_flashes in
  let sum_of (sr, sg, sb) = sr +. sg +. sb in
  let solid = List.filter_map lit_row party_lists |> List.map sum_of in
  Printf.printf
    "party list: named row green/red stddev <= %.2f, flamethrower >= %.2f \
     (limit 1.4); steady solid row stddev sum <= %.1f, flamethrower >= %.1f \
     (limit 30; the fading list passes on its stddev ratio)\n"
    (List.fold_left Float.max 0. yes)
    (List.fold_left Float.min Float.infinity no)
    (List.fold_left Float.max 0. solid)
    (List.fold_left Float.min Float.infinity
       (List.filter_map lit_row flamethrower_flashes |> List.map sum_of));
  let blue rows =
    List.filter_map lit_row rows |> List.map (fun (_, _, sb) -> sb)
  in
  Printf.printf
    "party list: icon row blue stddev <= %.2f, flamethrower >= %.2f (limit 15.5)\n"
    (List.fold_left Float.max 0. (blue skeledirge_party_lists))
    (List.fold_left Float.min Float.infinity (blue flamethrower_flashes));
  assert_that (List.length no)
    (equal_to ~printer:string_of_int (List.length flamethrower_flashes))

let () =
  run_test_tt_main
    ("Sv_readers.Battle_party_menu"
    >::: [
           "detects slots 0 to 5" >:: test_each_slot;
           "accepts 2-Pokemon party" >:: test_small_party;
           "rejects non-party combinations" >:: test_non_party_rejected;
           "reads console party lists, shifted too"
           >:: test_recorded_party_lists;
           "reads the list with Skeledirge's icon under the cursor, shifted too"
           >:: test_skeledirge_party_lists;
           "rejects a yellow court under Terastallize, shifted too"
           >:: test_tera_court_rejected;
           "reads lists with the Pokemon's name on the row"
           >:: test_named_party_lists;
           "rejects a Flamethrower close-up at night, shifted too"
           >:: test_flamethrower_rejected;
           "headroom" >:: headroom;
         ])
