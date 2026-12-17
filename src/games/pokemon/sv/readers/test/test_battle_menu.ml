(* Sv_readers.Battle_menu: detects slots 0..3 (Battle, Pokémon, Bag, Run) when
   exactly one row has SV yellow and the other three have solid SV dark navy,
   and returns None on non-battle screens (all dark, two yellow, missing probe).

   Fakes: [measurements_of_slots] builds synthetic [Wire.Color_stats] probe
   results from measured console A RGB/stddev values (Violet, 2026-12-01, wild
   Tarountula), standing in for the daemon's four [Box_color] probes. *)

open OUnit2
open Matchers
open Sv_readers

let stats (r, g, b) sd : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = sd; g = sd; b = sd } }

let yellow = stats (251.8, 210.6, 3.5) 5.0
let navy = stats (40.6, 63.3, 81.5) 1.5
let textured_navy = stats (40.7, 59.4, 74.8) 13.5
let grass = stats (90.0, 175.0, 60.0) 15.0

(* The rows over the Asado Desert's sand (02.29, console A, 2026-12-06). *)
let sand_navy = stats (78.1, 86.3, 94.1) 1.2

(* The rows over South Province (Area Three)'s orange sand (99.91, Scarlet,
   console A, 2026-12-06, testing-49's wire log): grey, no blue left. *)
let sand_rows =
  List.map
    (fun (r, g, b) ->
      Wire.Color_stats
        { mean = { r; g; b }; stddev = { r = 1.6; g = 1.9; b = 1.7 } })
    [ (83.9, 82.3, 82.7); (82.6, 78.9, 78.3); (81.6, 75.6, 77.0) ]

(* Katy's Gym floor: as dark and as even in hue as the sand's rows, but
   textured: its least textured sample in the menu column (02.08 testing-34,
   2026-12-03) has stddevs (6.3, 7.2, 8.1). Not a row. *)
let gym_grey =
  Wire.Color_stats
    {
      mean = { r = 76.0; g = 68.0; b = 77.0 };
      stddev = { r = 6.3; g = 7.2; b = 8.1 };
    }

(* The menu flashing out over Katy's floor after A (02.09's recorded battle):
   the selected row flashes white, the rows are tinted floor. Not read. *)
let flash_yellow =
  Wire.Color_stats
    {
      mean = { r = 255.0; g = 248.0; b = 46.0 };
      stddev = { r = 0.2; g = 4.6; b = 13.6 };
    }

let floor_rows =
  List.map
    (fun (r, g, b) ->
      Wire.Color_stats
        { mean = { r; g; b }; stddev = { r = 1.5; g = 1.1; b = 1.4 } })
    [ (82.0, 61.0, 63.0); (77.0, 59.0, 65.0); (73.0, 57.0, 62.0) ]

let measurements_of_slots rows : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      List.mapi (fun i v -> (Printf.sprintf "sv.battle_menu.%d" i, v)) rows;
  }

let test_each_slot _ =
  for expected = 0 to 3 do
    let rows = List.init 4 (fun i -> if i = expected then yellow else navy) in
    assert_that
      (Battle_menu.read (measurements_of_slots rows))
      (is_some_and (equal_to ~printer:string_of_int expected))
  done

let test_non_battle_rejected _ =
  assert_that
    (Battle_menu.read (measurements_of_slots [ navy; navy; navy; navy ]))
    is_none;
  assert_that
    (Battle_menu.read (measurements_of_slots [ yellow; yellow; navy; navy ]))
    is_none;
  assert_that
    (Battle_menu.read (measurements_of_slots [ yellow; grass; navy; navy ]))
    is_none;
  assert_that (Battle_menu.read { seq = 1; t_ms = 0.; probes = [] }) is_none

let test_textured_navy_accepted _ =
  assert_that
    (Battle_menu.read
       (measurements_of_slots [ yellow; textured_navy; navy; navy ]))
    (is_some_and (equal_to ~printer:string_of_int 0))

let test_rows_over_sand _ =
  assert_that
    (Battle_menu.read
       (measurements_of_slots [ yellow; sand_navy; sand_navy; sand_navy ]))
    (is_some_and (equal_to ~printer:string_of_int 0))

let test_rows_over_orange_sand _ =
  assert_that
    (Battle_menu.read (measurements_of_slots (yellow :: sand_rows)))
    (is_some_and (equal_to ~printer:string_of_int 0))

let test_flash_over_floor_rejected _ =
  assert_that
    (Battle_menu.read (measurements_of_slots (flash_yellow :: floor_rows)))
    is_none

(* The Run row by Klawf's road (03.03 testing-3, Violet, 2026-12-07) over the
   Pokémon's outline: dim but textured. Read under a steady yellow row, not
   under a fading one, and never when the row is bright (grass). *)
let outline_row = stats (78.4, 82.7, 101.6) 10.2

let test_unread_row _ =
  assert_that
    (Battle_menu.read
       (measurements_of_slots [ yellow; navy; navy; outline_row ]))
    (is_some_and (equal_to ~printer:string_of_int 0));
  assert_that
    (Battle_menu.read
       (measurements_of_slots [ flash_yellow; navy; navy; outline_row ]))
    is_none;
  assert_that
    (Battle_menu.read
       (measurements_of_slots [ yellow; navy; outline_row; outline_row ]))
    is_none;
  assert_that
    (Battle_menu.read (measurements_of_slots [ yellow; navy; navy; grass ]))
    is_none

(* A steady menu over a dark forest by the Poison base (05.20 testing-4's
   wire log): the yellow row's stddevs sum past a steady yellow's 29.5 and two
   rows read tinted, but the Run row reads navy, which no floor does. Read. *)
let forest_rows =
  [
    stats (86.0, 58.0, 73.0) 1.9;
    stats (82.0, 55.0, 70.0) 1.7;
    stats (40.0, 61.0, 69.0) 4.4;
  ]

(* Its stddevs sum to 32.8. *)
let forest_yellow = stats (254.0, 220.0, 6.0) 10.9

let test_steady_over_forest _ =
  assert_that
    (Battle_menu.read (measurements_of_slots (forest_yellow :: forest_rows)))
    (is_some_and (equal_to ~printer:string_of_int 0))

let test_gym_floor_rejected _ =
  assert_that
    (Battle_menu.read
       (measurements_of_slots [ yellow; gym_grey; gym_grey; gym_grey ]))
    is_none

(* The rows over Area Zero's overworld (20.03 testing-2's failure frame, Scarlet,
   console A, 2026-12-14): green just over blue. Bare grass is still no row. *)
let overworld_rows =
  List.map
    (fun (r, g, b) -> stats (r, g, b) 3.0)
    [ (55.3, 96.6, 89.7); (54.3, 95.6, 89.6); (54.2, 94.1, 88.8) ]

let test_rows_over_overworld _ =
  assert_that
    (Battle_menu.read (measurements_of_slots (overworld_rows @ [ yellow ])))
    (is_some_and (equal_to 3));
  assert_that
    (Battle_menu.read (measurements_of_slots (yellow :: overworld_rows)))
    (is_some_and (equal_to 0));
  assert_that
    (Battle_menu.read (measurements_of_slots [ yellow; grass; grass; grass ]))
    is_none

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

(* Each frame's action menu and move menu. *)
let expected =
  [
    ("scarlet-sand-wild-a", Some 0);
    ("scarlet-sand-wild-b", Some 0);
    ("scarlet-arena-menu", Some 0);
    ("scarlet-rain-menu", Some 0);
    ("violet-gym-menu", Some 0);
    ("violet-field-menu", Some 0);
    ("violet-katy-floor", None);
    ("scarlet-sand-overworld", None);
    ("scarlet-sand-moves", None);
    ("violet-klawf-road-menu", Some 0);
    ("scarlet-clive-zero-pp", None);
    ("scarlet-overworld-run", Some 3);
    ("scarlet-overworld-fight", Some 0);
  ]

(* The move menu over orange sand (04.01 testing-5's failure frame, Scarlet,
   2026-12-07): rows (86, 76, 72), grey as the action menu's there. And the
   move menu in Clive's battle (05.01 testing-3's failure frame, Scarlet,
   2026-12-07), the cursor on a move with 0 PP: no yellow row, slot 0 greyed
   and its PP pill red. *)
let expected_move =
  [ ("scarlet-sand-moves", Some 0); ("scarlet-clive-zero-pp", Some 0) ]

let frames = fixture "battle-menu"
let shifted = fixture "battle-menu.shifted"
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }
let slot_printer = function Some s -> string_of_int s | None -> "none"

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected));
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

let frame_case ~move_menu (path, probes) =
  path >:: fun _ ->
  let m = measurements probes in
  assert_that
    (List.assoc_opt (frame_name path) expected)
    (is_some_and (equal_to ~printer:slot_printer (Battle_menu.read m)));
  if move_menu || List.mem_assoc (frame_name path) expected_move then
    assert_that
      (Option.join (List.assoc_opt (frame_name path) expected_move))
      (equal_to ~printer:slot_printer (Battle_move_menu.read m))

(* The probes [id_prefix.slot] for [slots] of every frame, raw and shifted,
   whose name starts with [frame]. *)
let rows_of frame id_prefix slots =
  List.concat_map
    (fun (path, probes) ->
      if String.starts_with ~prefix:frame (frame_name path) then
        List.filter_map
          (fun slot ->
            Switch.Solid_color.stats (measurements probes)
              (Printf.sprintf "%s.%d" id_prefix slot))
          slots
      else [])
    (frames @ shifted)

let most f rows =
  List.fold_left
    (fun a (s : Switch.Solid_color.stats) -> Float.max a (f s))
    0. rows

let hi (c : Wire.rgb) = Float.max c.r (Float.max c.g c.b)
let lo (c : Wire.rgb) = Float.min c.r (Float.min c.g c.b)
let stddev_sum (s : Switch.Solid_color.stats) = Switch.Solid_color.sum s.stddev

(* Dark, even rows against their limits: the brightest channel (limit 125),
   the channels' spread (limit 32) and the stddevs' sum (limit 15). *)
let print_dark_rows label rows =
  Printf.printf
    "%s: brightest channel <= %.1f (limit 125), spread <= %.1f (limit 32), \
     stddev sum <= %.1f (limit 15)\n"
    label
    (most (fun s -> hi s.mean) rows)
    (most (fun s -> hi s.mean -. lo s.mean) rows)
    (most stddev_sum rows)

(* A selected row against a steady yellow's limits (blue at most 30, stddevs
   at most 29.5). *)
let print_steady label rows =
  Printf.printf
    "%s: selected blue <= %.1f (limit 30), selected stddev sum <= %.1f (limit \
     29.5)\n"
    label
    (most (fun s -> s.mean.b) rows)
    (most stddev_sum rows)

(* Area Zero's overworld rows against {!Battle_slot_menu}'s overworld limits: green
   and blue over red (at least 18 and 14) and green over blue (at most 25). *)
let print_overworld_rows label rows =
  let least f =
    List.fold_left
      (fun a (s : Switch.Solid_color.stats) -> Float.min a (f s.mean))
      Float.infinity rows
  in
  Printf.printf
    "%s: green over red >= %.1f (limit 18), blue over red >= %.1f (limit 14), \
     green over blue <= %.1f (limit 25)\n"
    label
    (least (fun c -> c.g -. c.r))
    (least (fun c -> c.b -. c.r))
    (most (fun s -> s.mean.g -. s.mean.b) rows)

(* The overworld frames' unselected rows, raw and shifted (ten each of two
   frames, three rows). *)
let overworld_headroom _ =
  let rows =
    rows_of "scarlet-overworld-run" "sv.battle_menu" [ 0; 1; 2 ]
    @ rows_of "scarlet-overworld-fight" "sv.battle_menu" [ 1; 2; 3 ]
  in
  print_overworld_rows "battle menu over Area Zero's overworld" rows;
  assert_that (List.length rows) (equal_to ~printer:string_of_int (3 * 2 * 10))

(* The sand frames' action menus, raw and shifted (ten each). *)
let headroom _ =
  let rows = rows_of "scarlet-sand-wild" "sv.battle_menu" [ 1; 2; 3 ] in
  print_steady "battle menu over sand"
    (rows_of "scarlet-sand-wild" "sv.battle_menu" [ 0 ]);
  print_dark_rows "battle menu over sand" rows;
  assert_that (List.length rows) (equal_to ~printer:string_of_int (3 * 2 * 10))

(* The move menu over orange sand, and the action menu by Klawf's road whose
   Run row lies over the Pokémon's outline (unread: it must stay dim, no
   channel over 125, under a steady yellow row). *)
let headroom_moves_and_unread_row _ =
  let moves = rows_of "scarlet-sand-moves" "sv.battle_move_menu" [ 1; 2; 3 ] in
  print_dark_rows "move menu over sand" moves;
  print_dark_rows "battle menu by Klawf's road"
    (rows_of "violet-klawf-road-menu" "sv.battle_menu" [ 1; 2 ]);
  print_steady "battle menu by Klawf's road"
    (rows_of "violet-klawf-road-menu" "sv.battle_menu" [ 0 ]);
  Printf.printf
    "battle menu by Klawf's road: unread row's brightest channel <= %.1f \
     (limit 125)\n"
    (most
       (fun s -> hi s.mean)
       (rows_of "violet-klawf-road-menu" "sv.battle_menu" [ 3 ]));
  assert_that (List.length moves) (equal_to ~printer:string_of_int (3 * 10))

(* The 0-PP pill in Clive's battle, raw and shifted, against the red pill's
   limits: red over green and blue (at least 45), green and blue apart (at
   most 20), red's stddev (at least 25), green's and blue's (at most 30). *)
let headroom_zero_pp_pill _ =
  let pills = rows_of "scarlet-clive-zero-pp" "sv.battle_move_menu.pp" [ 0 ] in
  let least f = List.fold_left (fun a s -> Float.min a (f s)) Float.infinity in
  Printf.printf
    "0-PP pill: red over green and blue >= %.1f (limit 45), green and blue \
     apart <= %.1f (limit 20), red stddev >= %.1f (limit 25), green and blue \
     stddev <= %.1f (limit 30)\n"
    (least
       (fun (s : Switch.Solid_color.stats) ->
         s.mean.r -. Float.max s.mean.g s.mean.b)
       pills)
    (most
       (fun (s : Switch.Solid_color.stats) -> Float.abs (s.mean.g -. s.mean.b))
       pills)
    (least (fun (s : Switch.Solid_color.stats) -> s.stddev.r) pills)
    (most
       (fun (s : Switch.Solid_color.stats) -> Float.max s.stddev.g s.stddev.b)
       pills);
  assert_that (List.length pills) (equal_to ~printer:string_of_int 10)

let () =
  run_test_tt_main
    ("Sv_readers.Battle_menu"
    >::: [
           "detects slots 0 to 3" >:: test_each_slot;
           "rows over the desert's sand" >:: test_rows_over_sand;
           "grey rows over the orange sand" >:: test_rows_over_orange_sand;
           "Katy's Gym floor is no row" >:: test_gym_floor_rejected;
           "a steady menu over a dark forest with a navy row is read"
           >:: test_steady_over_forest;
           "a menu flashing out over Katy's floor is not read"
           >:: test_flash_over_floor_rejected;
           "accepts semi-transparent navy over bright background"
           >:: test_textured_navy_accepted;
           "rejects non-battle combinations" >:: test_non_battle_rejected;
           "every frame has an expectation" >:: every_frame_expected;
           "headroom" >:: headroom;
           "rows over Area Zero's overworld" >:: test_rows_over_overworld;
           "headroom over the overworld" >:: overworld_headroom;
           "headroom of the move menu and an unread row"
           >:: headroom_moves_and_unread_row;
           "one dim unread row under a steady yellow" >:: test_unread_row;
           "headroom of the 0-PP pill" >:: headroom_zero_pp_pill;
         ]
         @ List.map (frame_case ~move_menu:true) frames
         @ List.map (frame_case ~move_menu:false) shifted)
