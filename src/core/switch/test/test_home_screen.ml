(* The HOME reader, the close-game popup, the online check, the system error
   and the launch's black on console B's captures (images/, 2026-11-24 and 25, 2026-12-18), and
   on each capture with its colors shifted as another capture card might show
   them (fixtures/switch.shifted.probes.jsonl, regen_fixture.sh: brightness
   times 0.9 and 1.1, one channel plus or minus 12, 10% toward mid-grey),
   named <shift>/<image>: each must read as the capture itself does, but for
   the two eShop pages ([shop_pages]). *)

open Switch

let fixtures = Image_probe_fixtures.read_image_probes "switch.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes "switch.shifted.probes.jsonl"

(* Behind the online check, HOME reads lit on the capture and not HOME on
   some brighter copies: a dialog is read instead. *)
let text probes =
  let m : Wire.frame = { seq = 1; t_ms = 0.; probes } in
  String.concat ""
    [
      (if Check_online.shown m then "the online check over HOME"
       else if System_error_dialog.shown m then "a system error over HOME"
       else Home_screen.to_string (Home_screen.read m));
      (if Home_screen.black m then ", black" else "");
      (if Close_game_popup.shown m then ", the close-game popup" else "");
      (if Black_screen.shown m then ", the launch's black" else "");
    ]

let probes_of name = List.assoc ("./" ^ name ^ ".png") fixtures
let read name () = text (probes_of name)

(* The HOME reader alone, on a capture. *)
let home_read name () =
  let m : Wire.frame = { seq = 1; t_ms = 0.; probes = probes_of name } in
  Home_screen.to_string (Home_screen.read m)

(* The HOME reader misreads these two: some shifts of the product page pass for
   HOME, and the closing question for a dimmed one. No shift shows a cursor on
   a tile, so a resume presses no A on either; on the question it presses B, as
   on a dimmed HOME (Console_park.resume). Game_entry.start_game does not look
   at the cursor: it presses A on what reads as HOME, and on the question that
   is the highlighted Close. *)
let shop_pages = [ "eshop-product-page.png"; "eshop-close-question.png" ]
let is_shop_page (name, _) = List.mem (Filename.basename name) shop_pages

let shifted_cases =
  let others = List.filter (fun f -> not (is_shop_page f)) in
  Image_probe_fixtures.shifted_cases ~fixtures:(others fixtures)
    ~shifted:(others shifted) text

let cursor_shown probes =
  let m : Wire.frame = { seq = 1; t_ms = 0.; probes } in
  match Home_screen.read m with
  | Home { cursor = Some _; _ } -> "a cursor on a tile"
  | Home _ | Home_dimmed | User_select | Elsewhere -> "no cursor"

let shop_cases : Table_test.case list =
  List.map
    (fun (name, probes) : Table_test.case ->
      {
        name = "the eShop, no cursor on a tile: " ^ name;
        input = (fun () -> cursor_shown probes);
        expectation = "no cursor";
      })
    (List.filter is_shop_page (fixtures @ shifted))

let case name input expectation : Table_test.case =
  { name; input = read input; expectation }

(* A probe's box on a viewport, or "none" when it is not probed. *)
let box_on picture id () =
  match
    List.find_opt
      (fun (p : Wire.probe_spec) -> p.id = id)
      (Home_screen.probes ~picture Fire_red.tile)
  with
  | None -> "none"
  | Some p -> Printf.sprintf "%g %g %g %g" p.box.x p.box.y p.box.w p.box.h

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

(* A probe's left edge to the last bit, against the nearest float to [x]: wire
   logs recorded on one CPU must replay on another. *)
let exact_x id x () =
  match
    List.find_opt
      (fun (p : Wire.probe_spec) -> p.id = id)
      (Home_screen.probes ~picture:native Fire_red.tile)
  with
  | None -> "none"
  | Some p when p.box.x = x -> "exact"
  | Some p -> Printf.sprintf "%h, not %h" p.box.x x

let viewport_cases : Table_test.case list =
  [
    {
      name = "native viewport: the fork's box, unchanged";
      input = box_on native "home.top";
      expectation = "0.510223 0.019835 0.44145 0.034711";
    };
    {
      name =
        "native viewport: tile 1's cursor at the nearest float to 0.3105, \
         fused multiply-add or not";
      input = exact_x "home.cursor1" 0.3105;
      expectation = "exact";
    };
    {
      name = "native viewport: tile 3's cursor at the nearest float to 0.7355";
      input = exact_x "home.cursor3" 0.7355;
      expectation = "exact";
    };
    {
      name = "native viewport: the user icons read";
      input = box_on native "home.user_icons";
      expectation = "0.05 0.05 0.2 0.08";
    };
    {
      name = "GBA viewport: a box partly outside the picture, clipped";
      input = box_on Fire_red.nso_gba_picture "home.game_slot";
      expectation = "0 0.254808 0.106154 0.394615";
    };
    {
      name = "GBA viewport: the user icons, cut by the picture, left out";
      input = box_on Fire_red.nso_gba_picture "home.user_icons";
      expectation = "none";
    };
  ]

let () =
  Table_test.run "home_screen"
    ([
       case "HOME, BDSP played last and the cursor on it"
         "home-cursor-on-last-played"
         "HOME (cursor on tile 0, the game's tile 1)";
       case "HOME, the cursor moved onto FireRed" "home-cursor-on-firered"
         "HOME (cursor on tile 1, the game's tile 1)";
       case "HOME scrolled, a part tile at the left, the cursor on FireRed"
         "home-scrolled-part-tile-left-cursor-on-firered"
         "HOME (cursor on tile 0, the game's tile 0)";
       case "HOME scrolled, the cursor on Legends Z-A, FireRed out of view"
         "home-scrolled-cursor-on-legends-za-firered-out-of-view"
         "HOME (cursor on tile 1, the game's tile none)";
       case "the cursor at its pulse's brightest (red lost it before)"
         "home-scrolled-cursor-pulse-brightest"
         "HOME (cursor on tile 1, the game's tile none)";
       case "the cursor on the fourth tile in view"
         "home-scrolled-cursor-on-fourth-tile"
         "HOME (cursor on tile 3, the game's tile none)";
       case "the cursor on the eShop button, off the row"
         "home-cursor-on-eshop-button"
         "HOME (cursor on tile none, the game's tile none)";
       case "HOME dimmed after a while untouched" "home-dimmed"
         "HOME, dimmed (tiles not read)";
       case "the user select over a dimmed HOME" "user-select" "the user select";
       case
         "the capture card's black between two game screens, inside the dimmed \
          band: its flat boxes are not a dimmed HOME"
         "black-between-game-screens" "not HOME, black, the launch's black";
       case "the Game Freak intro after a launch" "launch-game-freak-intro"
         "not HOME";
       case "FireRed's load menu" "firered-load-menu" "not HOME";
       case "X on FireRed's tile: the close-software popup"
         "home-close-software-popup" "not HOME, the close-game popup";
       case "A on a closed game's tile while another is open: the same popup"
         "home-close-other-game-question" "not HOME, the close-game popup";
       case "a game's options page (PLUS on HOME)" "software-options-page"
         "not HOME";
       case "the eShop, loading" "eshop-loading" "not HOME";
       case "a game's eShop page" "eshop-product-page" "not HOME";
       case "the eShop asking to close: its dimmed page passes for HOME's"
         "eshop-close-question" "HOME, dimmed (tiles not read)";
       case "FireRed running, back on HOME: its Playing badge"
         "home-firered-playing" "HOME (cursor on tile 0, the game's tile 0)";
       case "a launch's online license check: its dialog over a dimmed HOME"
         "home-online-license-check" "the online check over HOME";
       case "the online license check, its spinner turned"
         "home-online-license-check-spinner-on" "the online check over HOME";
       case "a server communication error (2137-8028), Close highlighted"
         "home-system-error-2137-8028" "a system error over HOME";
       {
         name =
           "the HOME reader alone behind the online check: HOME, its cursor \
            hidden (an A there hits the dialog's Cancel)";
         input = home_read "home-online-license-check";
         expectation = "HOME (cursor on tile none, the game's tile none)";
       };
     ]
    @ shifted_cases @ shop_cases @ viewport_cases)
