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

let test_gym_floor_rejected _ =
  assert_that
    (Battle_menu.read
       (measurements_of_slots [ yellow; gym_grey; gym_grey; gym_grey ]))
    is_none

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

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
  ]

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
  if move_menu then assert_that (Battle_move_menu.read m) is_none

(* The unselected rows of the sand frames, raw and shifted, against the dark,
   even rows' limits: the brightest channel (limit 125), the channels' spread
   (limit 32) and the stddevs' sum (limit 15); and their selected row against
   a steady yellow's (blue at most 30, stddevs at most 29.5). *)
let headroom _ =
  let rows =
    List.concat_map
      (fun (path, probes) ->
        if String.starts_with ~prefix:"scarlet-sand-wild" (frame_name path) then
          List.filter_map
            (fun slot ->
              Switch.Solid_color.stats (measurements probes)
                (Printf.sprintf "sv.battle_menu.%d" slot))
            [ 1; 2; 3 ]
        else [])
      (frames @ shifted)
  in
  let most f =
    List.fold_left
      (fun a (s : Switch.Solid_color.stats) -> Float.max a (f s))
      0. rows
  in
  let hi (c : Wire.rgb) = Float.max c.r (Float.max c.g c.b)
  and lo (c : Wire.rgb) = Float.min c.r (Float.min c.g c.b) in
  let selected =
    List.filter_map
      (fun (path, probes) ->
        if String.starts_with ~prefix:"scarlet-sand-wild" (frame_name path) then
          Switch.Solid_color.stats (measurements probes) "sv.battle_menu.0"
        else None)
      (frames @ shifted)
  in
  let most_selected f =
    List.fold_left
      (fun a (s : Switch.Solid_color.stats) -> Float.max a (f s))
      0. selected
  in
  Printf.printf
    "battle menu over sand: selected blue <= %.1f (limit 30), selected stddev \
     sum <= %.1f (limit 29.5)\n"
    (most_selected (fun s -> s.mean.b))
    (most_selected (fun s -> Switch.Solid_color.sum s.stddev));
  Printf.printf
    "battle menu over sand: brightest channel <= %.1f (limit 125), spread <= \
     %.1f (limit 32), stddev sum <= %.1f (limit 15)\n"
    (most (fun s -> hi s.mean))
    (most (fun s -> hi s.mean -. lo s.mean))
    (most (fun s -> Switch.Solid_color.sum s.stddev));
  assert_that (List.length rows) (equal_to ~printer:string_of_int (3 * 2 * 10))

let () =
  run_test_tt_main
    ("Sv_readers.Battle_menu"
    >::: [
           "detects slots 0 to 3" >:: test_each_slot;
           "rows over the desert's sand" >:: test_rows_over_sand;
           "grey rows over the orange sand" >:: test_rows_over_orange_sand;
           "Katy's Gym floor is no row" >:: test_gym_floor_rejected;
           "a menu flashing out over Katy's floor is not read"
           >:: test_flash_over_floor_rejected;
           "accepts semi-transparent navy over bright background"
           >:: test_textured_navy_accepted;
           "rejects non-battle combinations" >:: test_non_battle_rejected;
           "every frame has an expectation" >:: every_frame_expected;
           "headroom" >:: headroom;
         ]
         @ List.map (frame_case ~move_menu:true) frames
         @ List.map (frame_case ~move_menu:false) shifted)
