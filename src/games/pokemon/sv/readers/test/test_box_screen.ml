(* Box_screen on console A's team move of 2026-12-13 (images/box-screen,
   regen_fixture.sh): Violet in English and Scarlet in Traditional Chinese,
   the box screen with its cursor on party cards and box slots, carrying a
   Pokémon (Y), a Pokémon's action menu open, a name's tooltip over the row
   above the cursor, boxes 1 and 32, a team scattered over Scarlet's box 1
   (the hand move in HOME of 2026-12-13) withdrawn card by card, and six screens that are not it (the
   main menu, the close-software dialog, Pokémon HOME's menu and boxes,
   Scarlet's title), and box_deposit's failure of 2026-12-13 (Skeledirge
   carried over Annihilape in box 31's cell 0,0: the carried Pokémon hides the
   slot's top corners, the one in it the bottom ones; only the sides show).
   Each read is checked: shown, the cursor, holding, the
   menu, the box number and each slot's fill where nothing lies over it ('?'
   where something does). Each frame again with its colours shifted 9 ways
   (fixtures/box-screen.shifted.probes.jsonl) reads the same.
   The headroom of every threshold is printed. *)

open OUnit2
open Matchers
open Sv_readers

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }
let frames = fixture "fixtures/box-screen.probes.jsonl"
let shifted = fixture "fixtures/box-screen.shifted.probes.jsonl"
let shifts = 9

type read = {
  shown : bool;
  cursor : string;
  holding : bool;
  menu : bool;
  number : int option;
}

let show_read r =
  Printf.sprintf "shown %b cursor %s holding %b menu %b box %s" r.shown r.cursor
    r.holding r.menu
    (Option.fold ~none:"-" ~some:string_of_int r.number)

let none =
  { shown = false; cursor = "-"; holding = false; menu = false; number = None }

let at ?(holding = false) ?(menu = false) ?(number = 1) cursor =
  { shown = true; cursor; holding; menu; number = Some number }

let unread = "??????"
let unread_grid = "??????/??????/??????/??????/??????"

(* Each frame's read, then its party's fill and its grid's, row by row. *)
let expected =
  [
    ("scarlet-box32-cell00", at ~number:32 "cell 0,0", "#.....", "?##.../....../....../....../......");
    ("scarlet-cell10", at "cell 1,0", "##....", "??..../?...../....../.##.../.#....");
    ("scarlet-holding-party1", at ~holding:true "party 1", "#?....", "....../#...../....../.##.../.#....");
    ("scarlet-holding-party2", at ~holding:true "party 2", "##?...", "....../....../....../.##.../.#....");
    ("scarlet-holding-party4", at ~holding:true "party 4", "####?.", "....../....../....../....../.#....");
    ("scarlet-holding-over-cell00", at ~holding:true ~number:31 "cell 0,0", "#.###.", "?...../....../....../....../......");
    ("scarlet-menu-cell41", at ~menu:true "cell 4,1", "#####.", unread_grid);
    ("violet-box1-cell00", at "cell 0,0", "######", "?#..../.#..../....../....../......");
    ("violet-holding-cell01", at ~holding:true "cell 0,1", ".#####", ".?..../.#..../....../....../......");
    ("violet-holding-cell21", at ~holding:true "cell 2,1", "##.###", ".#..../.?..../.?..../....../......");
    ("violet-menu-party0", at ~menu:true "party 0", "?#####", unread_grid);
    ("violet-tooltip-cell11", at "cell 1,1", "######", "???.../.?..../....../....../......");
  ]
  [@@ocamlformat "disable"]

let others =
  [
    "none-close-software";
    "none-home-boxes";
    "none-home-menu";
    "none-scarlet-title";
    "none-violet-main-menu";
    "none-violet-main-menu-boxes";
  ]

let expectation path =
  let name = frame_name path in
  match List.find_opt (fun (n, _, _, _) -> n = name) expected with
  | Some (_, read, party, grid) -> (read, party, grid)
  | None -> (none, unread, unread_grid)

let read m =
  {
    shown = Box_screen.shown m;
    cursor =
      Option.fold ~none:"-" ~some:Box_screen.place_to_string
        (Box_screen.cursor m);
    holding = Box_screen.holding m;
    menu = Box_screen.action_menu_open m;
    number = Box_screen.box_number m;
  }

let party_places =
  List.init Box_screen.party_slots (fun k -> Box_screen.Party k)

let row_places row =
  List.init Box_screen.columns (fun col -> Box_screen.Cell { row; col })

(* The places a fill string names, in its order, '/' skipped. *)
let grid_places = List.concat_map row_places (List.init Box_screen.rows Fun.id)

let fill_chars s =
  List.filter (fun c -> c <> '/') (List.of_seq (String.to_seq s))

let checked_fills m places s =
  List.filter_map
    (fun (place, c) ->
      match c with
      | '#' -> Some (place, true, Box_screen.occupied m place)
      | '.' -> Some (place, false, Box_screen.occupied m place)
      | _ -> None)
    (List.combine places (fill_chars s))

let case (path, probes) =
  path >:: fun _ ->
  let m = measurements probes in
  let want, party, grid = expectation path in
  assert_that (read m) (equal_to ~printer:show_read want);
  List.iter
    (fun (place, want, got) ->
      assert_that got
        (equal_to
           ~msg:(Box_screen.place_to_string place)
           ~printer:[%show: bool option] (Some want)))
    (checked_fills m party_places party @ checked_fills m grid_places grid)

let counts _ =
  assert_that
    (List.length frames, List.length shifted)
    (equal_to
       ~printer:(fun (a, b) -> Printf.sprintf "%d frames, %d shifted" a b)
       (List.length expected + List.length others, shifts * List.length frames))

let every_frame_named _ =
  List.iter
    (fun (path, _) ->
      let name = frame_name path in
      assert_bool name
        (List.exists (fun (n, _, _, _) -> n = name) expected
        || List.mem name others))
    frames

let missing_probes _ =
  assert_that (read (measurements [])) (equal_to ~printer:show_read none);
  assert_that
    (Box_screen.occupied (measurements []) (Party 0))
    (equal_to ~printer:[%show: bool option] None)

(* Headroom, shifts included: each threshold against the nearest frame on
   its wrong side. *)
let stats probes id = Switch.Solid_color.stats (measurements probes) id
let spread (s : Switch.Solid_color.stats) = Switch.Solid_color.sum s.stddev

let brightest (s : Switch.Solid_color.stats) =
  Float.max s.mean.r (Float.max s.mean.g s.mean.b)

let pick want id f =
  List.filter_map
    (fun (path, probes) ->
      if want (expectation path) then Option.map f (stats probes id) else None)
    (frames @ shifted)

let most = List.fold_left Float.max Float.neg_infinity
let least = List.fold_left Float.min Float.infinity
let is_shown (r, _, _) = r.shown
let not_shown e = not (is_shown e)

let worse_bar probes =
  let gap id =
    Option.fold ~none:infinity
      ~some:(fun s -> Float.max (brightest s -. 140.) (spread s -. 12.))
      (stats probes id)
  in
  Float.max (gap "sv.box_screen_top_bar") (gap "sv.box_screen_bottom_bar")

let bars () =
  let yes id f = most (pick is_shown id f) in
  Printf.printf
    "headroom: bars on the box screen: brightest %.0f, %.0f (limit 140), \
     spread %.1f, %.1f (limit 12); other screens: the nearer bar of the \
     nearest misses by %.1f\n"
    (yes "sv.box_screen_top_bar" brightest)
    (yes "sv.box_screen_bottom_bar" brightest)
    (yes "sv.box_screen_top_bar" spread)
    (yes "sv.box_screen_bottom_bar" spread)
    (least
       (List.filter_map
          (fun (path, probes) ->
            if not_shown (expectation path) then Some (worse_bar probes)
            else None)
          (frames @ shifted)))

let flat_dark name id ~holds ~limit =
  let yes = pick holds id Fun.id
  and no = pick (fun e -> is_shown e && not (holds e)) id Fun.id in
  Printf.printf
    "headroom: %s: yes brightest %.0f, spread %.1f at most (limits %.0f, \
     %.0f); shown no: brightest %.0f, spread %.1f at least\n"
    name
    (most (List.map brightest yes))
    (most (List.map spread yes))
    (fst limit) (snd limit)
    (least (List.map brightest no))
    (least (List.map spread no))

(* A place's corners and, for a slot, its sides. *)
let lit_corners probes place =
  List.length
    (List.filter
       (fun part ->
         Option.fold ~none:false
           ~some:(fun s -> Menu_colors.yellow s && spread s <= 25.)
           (stats probes
              (Printf.sprintf "sv.box_screen_%s_%s"
                 (match place with
                 | Box_screen.Party k -> Printf.sprintf "party%d" k
                 | Cell { row; col } -> Printf.sprintf "cell%d%d" row col)
                 part)))
       [ "corner0"; "corner1"; "corner2"; "corner3"; "side0"; "side1" ])

let corners () =
  let on, off =
    List.fold_left
      (fun (on, off) (path, probes) ->
        let r, _, _ = expectation path in
        if not r.shown then (on, off)
        else
          List.fold_left
            (fun (on, off) place ->
              let n = lit_corners probes place in
              if Box_screen.place_to_string place = r.cursor then (min on n, off)
              else (on, max off n))
            (on, off)
            (party_places @ grid_places))
      (4, 0) (frames @ shifted)
  in
  Printf.printf
    "headroom: corners lit on the box screen: %d at least on the cursor's \
     place, %d at most on any other (lit from 2)\n"
    on off

let fills () =
  let spreads want =
    List.concat_map
      (fun (path, probes) ->
        let _, party, grid = expectation path in
        List.filter_map
          (fun (place, full, _) ->
            if full = want then
              Option.map spread
                (stats probes
                   (Printf.sprintf "sv.box_screen_%s_body"
                      (match place with
                      | Box_screen.Party k -> Printf.sprintf "party%d" k
                      | Cell { row; col } -> Printf.sprintf "cell%d%d" row col)))
            else None)
          (checked_fills (measurements probes) party_places party
          @ checked_fills (measurements probes) grid_places grid))
      (frames @ shifted)
  in
  Printf.printf
    "headroom: slot bodies: %d full spread %.1f at least, %d empty %.1f at \
     most (limit 20)\n"
    (List.length (spreads true))
    (least (spreads true))
    (List.length (spreads false))
    (most (spreads false))

let () =
  bars ();
  flat_dark "hints gone (holding)" "sv.box_screen_hints"
    ~holds:(fun (r, _, _) -> r.holding)
    ~limit:(140., 12.);
  flat_dark "action menu's dialog" "sv.box_screen_dialog"
    ~holds:(fun (r, _, _) -> r.menu)
    ~limit:(70., 10.);
  corners ();
  fills ();
  run_test_tt_main
    ("SV box screen"
    >::: [
           "every frame counted" >:: counts;
           "every frame named" >:: every_frame_named;
           "no probes, no screen" >:: missing_probes;
         ]
         @ List.map case frames @ List.map case shifted)
