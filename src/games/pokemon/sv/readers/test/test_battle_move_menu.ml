(* Sv_readers.Battle_move_menu: detects slots 0..3 when one row is SV yellow
   and at least one other row is solid SV dark navy (supporting 2- to 4-move
   sets), or no row is yellow and one PP pill is red (the cursor on a move
   with 0 PP), and rejects non-move screens.

   Fakes: [measurements_of_slots] builds synthetic [Wire.Color_stats] probe
   results standing in for the daemon's four [Box_color] probes. *)

open OUnit2
open Matchers
open Sv_readers

let stats (r, g, b) sd : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = sd; g = sd; b = sd } }

let yellow = stats (245.0, 205.0, 10.0) 5.0
let navy = stats (40.0, 62.0, 82.0) 2.0
let grass = stats (95.0, 170.0, 65.0) 18.0

(* An unselected row over the bright Blueberry court (double battle, console
   A, 2026-12-05): the translucent navy lets the floor through. *)
let court_navy = stats (69.0, 101.0, 119.0) 6.5

(* Katy's Gym floor: as dark as the rows over sand but textured (its least
   textured sample in the menu column, 02.08 testing-34, 2026-12-03). Not a
   row. *)
let gym_grey =
  Wire.Color_stats
    {
      mean = { r = 76.0; g = 68.0; b = 77.0 };
      stddev = { r = 6.3; g = 7.2; b = 8.1 };
    }

(* The rows over Katy's floor as a menu flashes out after A: tinted floor
   under a white-flashing selected row. Not read. *)
let flash_yellow =
  Wire.Color_stats
    {
      mean = { r = 255.0; g = 248.0; b = 46.0 };
      stddev = { r = 0.2; g = 4.6; b = 13.6 };
    }

let floor_row = stats (82.0, 61.0, 63.0) 1.5

(* The move rows over South Province (Area Three)'s orange sand (04.01
   testing-5, Scarlet, 2026-12-07): grey, no blue left. *)
let sand_row = stats (86.4, 75.6, 71.9) 1.0

(* The court's rows at their brightest, as the menu fades in. *)
let court_bright = stats (114.0, 133.0, 143.0) 1.0

let measurements_of_slots rows : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      List.mapi (fun i v -> (Printf.sprintf "sv.battle_move_menu.%d" i, v)) rows;
  }

(* Clive's battle (05.01 testing-3, Scarlet, 2026-12-07): the cursor on a
   move with 0 PP. Its row greyed, not yellow; its PP pill dark red with red
   digits. The other pills dark with white digits. *)
let greyed_row = stats (49.1, 70.6, 65.1) 2.5

let red_pill =
  Wire.Color_stats
    {
      mean = { r = 151.2; g = 69.1; b = 67.3 };
      stddev = { r = 64.8; g = 16.7; b = 14.1 };
    }

let white_pill =
  Wire.Color_stats
    {
      mean = { r = 138.5; g = 154.5; b = 159.2 };
      stddev = { r = 89.7; g = 81.2; b = 78.3 };
    }

let with_pills rows pills : Effects.measurements =
  let m = measurements_of_slots rows in
  {
    m with
    probes =
      m.probes
      @ List.mapi
          (fun i v -> (Printf.sprintf "sv.battle_move_menu.pp.%d" i, v))
          pills;
  }

let test_each_slot _ =
  for expected = 0 to 3 do
    let rows = List.init 4 (fun i -> if i = expected then yellow else navy) in
    assert_that
      (Battle_move_menu.read (measurements_of_slots rows))
      (is_some_and (equal_to ~printer:string_of_int expected))
  done

let test_bright_court _ =
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ yellow; court_navy; court_navy; court_navy ]))
    (is_some_and (equal_to ~printer:string_of_int 0));
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ court_bright; yellow; court_bright; navy ]))
    (is_some_and (equal_to ~printer:string_of_int 1))

let test_gym_grey_rejected _ =
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ yellow; gym_grey; gym_grey; gym_grey ]))
    is_none

let test_flash_over_floor_rejected _ =
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ flash_yellow; floor_row; floor_row; floor_row ]))
    is_none

let test_rows_over_orange_sand _ =
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ yellow; sand_row; sand_row; sand_row ]))
    (is_some_and (equal_to ~printer:string_of_int 0));
  (* Slot 0 lies on the floor above the action menu: a grey slot 0 is not
     taken for a row. *)
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ sand_row; yellow; sand_row; sand_row ]))
    is_none

let test_partial_moveset _ =
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ yellow; navy; grass; grass ]))
    (is_some_and (equal_to ~printer:string_of_int 0))

let test_non_move_rejected _ =
  assert_that
    (Battle_move_menu.read (measurements_of_slots [ navy; navy; navy; navy ]))
    is_none;
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ yellow; yellow; navy; navy ]))
    is_none;
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ yellow; grass; grass; grass ]))
    is_none;
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ grass; yellow; navy; navy ]))
    is_none;
  assert_that
    (Battle_move_menu.read { seq = 1; t_ms = 0.; probes = [] })
    is_none

let test_zero_pp_cursor _ =
  let clive_pills = [ red_pill; white_pill; white_pill; white_pill ] in
  assert_that
    (Battle_move_menu.read
       (with_pills [ greyed_row; navy; navy; navy ] clive_pills))
    (is_some_and (equal_to ~printer:string_of_int 0));
  assert_that
    (Battle_move_menu.read
       (with_pills
          [ navy; navy; greyed_row; navy ]
          [ white_pill; white_pill; red_pill; white_pill ]))
    (is_some_and (equal_to ~printer:string_of_int 2));
  (* The cursor moved off it: the yellow row is the cursor. *)
  assert_that
    (Battle_move_menu.read
       (with_pills [ greyed_row; yellow; navy; navy ] clive_pills))
    (is_some_and (equal_to ~printer:string_of_int 1))

(* The Elite Four (19.05, Violet, 2026-12-15): two moves at 0 PP with the
   cursor on the first, so no row is yellow and two pills are red. The cursor's
   arrow stands left of its row; its three boxes as measured on the failure
   frames of testing-3 (Azumarill before Larry: Play Rough and Liquidation
   empty) and testing-4 (Skeledirge before Hassel: Torch Song and Heat Wave
   empty), and the same boxes beside the rows with no arrow. *)
let mean (r, g, b) : Wire.probe_result = stats (r, g, b) 20.0

let with_arrows (m : Effects.measurements) arrows : Effects.measurements =
  {
    m with
    probes =
      m.probes
      @ List.concat
          (List.mapi
             (fun slot parts ->
               List.mapi
                 (fun part v ->
                   ( Printf.sprintf "sv.battle_move_menu.arrow.%d.%d" slot part,
                     v ))
                 parts)
             arrows);
  }

let larry_rows =
  [
    stats (78.0, 86.0, 83.0) 0.0;
    stats (69.0, 92.0, 107.0) 0.0;
    stats (92.0, 101.0, 93.0) 0.0;
    stats (68.0, 91.0, 107.0) 0.3;
  ]

let two_red = [ red_pill; white_pill; red_pill; white_pill ]

let arrow_stroke =
  [
    mean (176.0, 204.0, 180.0);
    mean (200.0, 236.0, 45.0);
    mean (158.0, 205.0, 139.0);
  ]

let hassel_stroke =
  [
    mean (160.0, 215.0, 190.0);
    mean (226.0, 254.0, 7.0);
    mean (128.0, 206.0, 152.0);
  ]

let pale_court = List.init 3 (fun _ -> mean (190.0, 215.0, 198.0))
let cyan_wall = List.init 3 (fun _ -> mean (147.0, 229.0, 227.0))

let test_two_zero_pp_cursor_by_arrow _ =
  let read rows arrows =
    Battle_move_menu.read (with_arrows (with_pills rows two_red) arrows)
  in
  assert_that
    (read larry_rows [ arrow_stroke; pale_court; pale_court; pale_court ])
    (is_some_and (equal_to ~printer:string_of_int 0));
  assert_that
    (read larry_rows [ cyan_wall; cyan_wall; hassel_stroke; cyan_wall ])
    (is_some_and (equal_to ~printer:string_of_int 2));
  (* The arrow beside a row with PP left while no row is yellow: a menu
     mid-change, not read. *)
  assert_that
    (read larry_rows [ pale_court; arrow_stroke; pale_court; pale_court ])
    is_none;
  (* Lime beside both empty rows: not an arrow. *)
  assert_that
    (read larry_rows [ arrow_stroke; pale_court; arrow_stroke; pale_court ])
    is_none;
  (* The other rows must still be rows. *)
  assert_that
    (read
       [ List.nth larry_rows 0; grass; List.nth larry_rows 2; grass ]
       [ arrow_stroke; pale_court; pale_court; pale_court ])
    is_none

let test_zero_pp_rejected _ =
  (* Two moves with 0 PP and no arrow measured: the cursor could be on
     either. *)
  assert_that
    (Battle_move_menu.read
       (with_pills
          [ greyed_row; navy; navy; navy ]
          [ red_pill; red_pill; white_pill; white_pill ]))
    is_none;
  (* No pill red: no menu without a yellow row. *)
  assert_that
    (Battle_move_menu.read
       (with_pills
          [ greyed_row; navy; navy; navy ]
          [ white_pill; white_pill; white_pill; white_pill ]))
    is_none;
  (* A red patch where a pill would be, over rows that are not rows. *)
  assert_that
    (Battle_move_menu.read
       (with_pills
          [ navy; grass; grass; grass ]
          [ red_pill; white_pill; white_pill; white_pill ]))
    is_none;
  (* An orange icon (a summary page's, 02.33 testing-1): green and blue
     apart. *)
  assert_that
    (Battle_move_menu.read
       (with_pills [ navy; navy; navy; navy ]
          [
            white_pill;
            white_pill;
            white_pill;
            Wire.Color_stats
              {
                mean = { r = 187.0; g = 88.0; b = 25.0 };
                stddev = { r = 40.0; g = 9.0; b = 20.0 };
              };
          ]))
    is_none

(* 09.04 testing-1 (Scarlet, 2026-12-10): fixtures/move-menu-zero-pp.wire.jsonl,
   the move menu's probes on every frame the walk's wild battles read them,
   cut from the run's wire log, each frame whole. Over a light dirt road with
   the cursor on Torch Song at 0 PP (265.9 to 286 s) the greyed slot 0 reads
   about (85, 87, 76): neither navy nor in navy's hue order, so the menu went
   unread and the battle fled. Then the Run screen (289 s), and over grass
   (325.8 s on) the same move refused, the cursor on slot 1 and the move's
   animation. *)
let zero_pp_log = "fixtures/move-menu-zero-pp.wire.jsonl"

let frame_of_line line =
  let j = Yojson.Safe.from_string line in
  match Wire.message_of_json (Yojson.Safe.Util.member "msg" j) with
  | Ok (Notification (Frame { frame; _ })) ->
      (Yojson.Safe.Util.(member "t_ms" j |> to_number), frame)
  | _ -> assert_failure ("not a frame: " ^ line)

let frames_of log =
  In_channel.with_open_text log In_channel.input_all
  |> String.split_on_char '\n'
  |> List.filter (fun l -> String.trim l <> "")
  |> List.map frame_of_line

(* What the cursor was on, from the run's presses and frames. *)
let expected_at t =
  if t < 287_000. then Some 0
  else if t < 325_000. then None
  else if t < 329_380. then Some 0
  else if t < 330_550. then Some 1
  else None

let measurements (f : Wire.frame) : Effects.measurements =
  { seq = f.seq; t_ms = f.t_ms; probes = f.probes }

let check_frames ~name shift =
  List.iter
    (fun (t, (f : Wire.frame)) ->
      let m = measurements f in
      let m =
        { m with probes = List.map (fun (id, r) -> (id, shift r)) m.probes }
      in
      assert_equal
        ~msg:(Printf.sprintf "%s, t_ms %.0f" name t)
        ~printer:(function None -> "none" | Some s -> string_of_int s)
        (expected_at t) (Battle_move_menu.read m))
    (frames_of zero_pp_log)

(* Colours as another capture card might show them: brighter or darker by
   10%, one channel 12 up or down. *)
let shifted ~scale ~(add : Wire.rgb) = function
  | Wire.Color_stats { mean; stddev } ->
      let ch v d = Float.min 255. (Float.max 0. ((v *. scale) +. d)) in
      Wire.Color_stats
        {
          mean =
            { r = ch mean.r add.r; g = ch mean.g add.g; b = ch mean.b add.b };
          stddev =
            {
              r = stddev.r *. scale;
              g = stddev.g *. scale;
              b = stddev.b *. scale;
            };
        }
  | r -> r

let none = { Wire.r = 0.; g = 0.; b = 0. }

let shifts =
  [
    ("as captured", 1.0, none);
    ("x0.9", 0.9, none);
    ("x1.1", 1.1, none);
    ("red +12", 1.0, { none with r = 12. });
    ("red -12", 1.0, { none with r = -12. });
    ("green +12", 1.0, { none with g = 12. });
    ("green -12", 1.0, { none with g = -12. });
    ("blue +12", 1.0, { none with b = 12. });
    ("blue -12", 1.0, { none with b = -12. });
  ]

let test_zero_pp_over_dirt _ =
  List.iter
    (fun (name, scale, add) -> check_frames ~name (shifted ~scale ~add))
    shifts

(* Greyed rows only the dim rule reads, cut from their runs' wire logs as
   above: 07.04 testing-12 (Scarlet, 2026-12-09, 98.1 s), Torch Song greyed at
   slot 0 as a flame crosses its row, the cursor moving to slot 2; and 09.05
   testing-2 (Scarlet, 2026-12-10, 441 to 461 s), the cursor on Torch Song at
   0 PP with Skeledirge's flames behind its row. *)
let greyed_busy_log = "fixtures/move-menu-greyed-busy.wire.jsonl"

(* Scenes behind a red patch that a rule without the brightness and stddev
   limits read as the menu: Brassius's cutscenes (04.05 testing-2 to 4,
   2026-12-07) and the Team Star battle intro at the fire base's gate (05.02
   gate-grunt testing-7). *)
let red_patch_log = "fixtures/move-menu-red-patch.wire.jsonl"
let read_frame (f : Wire.frame) = Battle_move_menu.read (measurements f)

let test_greyed_busy_rows _ =
  List.iter
    (fun (t, f) ->
      assert_equal
        ~msg:(Printf.sprintf "07.04 / 09.05, t_ms %.0f" t)
        ~printer:(function None -> "none" | Some s -> string_of_int s)
        (Some (if t < 200_000. then 2 else 0))
        (read_frame f))
    (frames_of greyed_busy_log)

let test_red_patch_rejected _ =
  List.iter
    (fun (t, f) ->
      assert_equal
        ~msg:(Printf.sprintf "red patch, t_ms %.0f" t)
        ~printer:(function None -> "none" | Some s -> string_of_int s)
        None (read_frame f))
    (frames_of red_patch_log)

let color_stats (f : Wire.frame) id =
  match List.assoc_opt id f.probes with
  | Some (Wire.Color_stats { mean; stddev }) -> Some (mean, stddev)
  | _ -> None

(* The row under the reddest PP pill: its brightest channel and its stddevs'
   sum. *)
let greyed_row_of (f : Wire.frame) =
  let redness slot =
    match color_stats f (Printf.sprintf "sv.battle_move_menu.pp.%d" slot) with
    | Some ((c : Wire.rgb), _) -> c.r -. Float.max c.g c.b
    | None -> Float.neg_infinity
  in
  let slot =
    List.fold_left
      (fun best s -> if redness s > redness best then s else best)
      0 [ 1; 2; 3 ]
  in
  match color_stats f (Printf.sprintf "sv.battle_move_menu.%d" slot) with
  | Some ((c : Wire.rgb), (sd : Wire.rgb)) ->
      (Float.max c.r (Float.max c.g c.b), sd.r +. sd.g +. sd.b)
  | None -> assert_failure "no greyed row"

let rows_of log = List.map (fun (_, f) -> greyed_row_of f) (frames_of log)
let most = List.fold_left Float.max Float.neg_infinity
let least = List.fold_left Float.min Float.infinity

(* The brightest and busiest greyed row the dim rule reads, against the red
   patches: the dimmest of those no busier than that row, and the least busy
   of those no brighter. Every red patch is brighter or busier. *)
let test_greyed_headroom _ =
  let yes = rows_of greyed_busy_log and no = rows_of red_patch_log in
  let brightest = most (List.map fst yes)
  and busiest = most (List.map snd yes) in
  let dimmest_no =
    least
      (List.filter_map
         (fun (c, sd) -> if sd <= busiest then Some c else None)
         no)
  and least_busy_no =
    least
      (List.filter_map
         (fun (c, sd) -> if c <= brightest then Some sd else None)
         no)
  in
  Printf.printf
    "move menu greyed rows: brightest %.1f (red patches no busier: from %.1f), \
     busiest stddevs %.1f (red patches no brighter: from %.1f)\n"
    brightest dimmest_no busiest least_busy_no;
  List.iter
    (fun (c, sd) ->
      assert_bool
        (Printf.sprintf "red patch (%.1f, %.1f) within the greyed rows" c sd)
        (c > brightest || sd > busiest))
    no

let () =
  run_test_tt_main
    ("Sv_readers.Battle_move_menu"
    >::: [
           "detects slots 0 to 3" >:: test_each_slot;
           "reads translucent rows over the bright court" >:: test_bright_court;
           "rejects the Gym's grey-red floor as rows" >:: test_gym_grey_rejected;
           "a menu flashing out over Katy's floor is not read"
           >:: test_flash_over_floor_rejected;
           "grey rows over the orange sand" >:: test_rows_over_orange_sand;
           "accepts 2-move partial list" >:: test_partial_moveset;
           "rejects non-move combinations" >:: test_non_move_rejected;
           "the cursor on a move with 0 PP" >:: test_zero_pp_cursor;
           "two moves with 0 PP: the cursor by its arrow"
           >:: test_two_zero_pp_cursor_by_arrow;
           "red pills that are no 0-PP cursor" >:: test_zero_pp_rejected;
           "the 0-PP cursor over a dirt road (09.04)" >:: test_zero_pp_over_dirt;
           "busy greyed rows (07.04, 09.05)" >:: test_greyed_busy_rows;
           "scenes behind a red patch are no menu" >:: test_red_patch_rejected;
           "greyed rows against red patches: headroom" >:: test_greyed_headroom;
         ])
