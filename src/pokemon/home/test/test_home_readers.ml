(* Pokémon HOME's readers (Home_menus, Home_tile, Box_view) on console B's
   captures (images/, 2026-11-24; and of 2026-11-25: the Switch's HOME after
   PLZA's gifts, boxes 158, 159, 164 and 167 for the digits; the whole frame;
   and console A's boxes 6 and 46 of 2026-12-05, one and two digits, and its
   "?" warning over the boxes; and HOME boxes 296-300 connected to Scarlet,
   2026-12-09, for the no-entry mark: on every Pokémon of box 300, on none of
   296-299, which hold red and pink Pokémon and white ones; and HOME boxes
   61-69 of 2026-12-10, for the purple shield: on four Pokémon of boxes 61 and
   63, beside the mark, a green badge and plain Pokémon, and the game's box 24
   of 2026-12-05 with a '?' badge in the shield's corner),
   redacted to what the readers probe (images/README.md), and on each capture
   with its colors shifted as another capture card might show them
   (fixtures/home.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<image>: each must read as the capture itself does. One case per
   reader and capture; and the message box's arrow test on the loading ball's
   rows, from 640x360 frames. *)

open Pokemon_home
module B = Box_view

let fixtures = Image_probe_fixtures.read_image_probes "home.probes.jsonl"
let shifted = Image_probe_fixtures.read_image_probes "home.shifted.probes.jsonl"
let frame probes : Wire.frame = { seq = 1; t_ms = 0.; probes }
let tile_text (t : Home_menus.tile) = Printf.sprintf "(%d, %d)" t.row t.col

(* Each reader's text for a frame. *)
let main_menu m = if Home_menus.main_menu m then "main menu" else "no main menu"

let banner m =
  match Home_menus.banner m with
  | No_banner -> "no banner"
  | b -> Home_menus.banner_to_string b

let message_box m =
  if Home_menus.message_box m then "a message box" else "no message box"

let game_list m =
  match (Home_menus.cursor_tile m, Home_menus.game_tile m) with
  | None, None -> "no game list"
  | cursor, game ->
      Printf.sprintf "cursor %s, the game's icon %s"
        (Option.fold ~none:"none" ~some:tile_text cursor)
        (Option.fold ~none:"none" ~some:tile_text game)

let home_tile m =
  match Home_tile.tile m with
  | None -> "no HOME tile"
  | Some k ->
      Printf.sprintf "HOME's tile %d%s" k
        (if Home_tile.on_home_tile m then ", the cursor on it" else "")

let slot pane row col : B.slot = { pane; row; col }

let pane_text m pane =
  String.concat "/"
    (List.init B.slot_rows (fun row ->
         String.init B.columns (fun col ->
             if B.empty m (slot pane row col) then '.' else 'x')))

(* x: the no-entry mark, s: the shield. *)
let badge m s =
  match (No_entry_mark.marked m s, No_entry_mark.shielded m s) with
  | true, true -> '!'
  | true, false -> 'x'
  | false, true -> 's'
  | false, false -> if No_entry_mark.no_entry m s then '?' else '.'

let no_entry m =
  let marks =
    String.concat "/"
      (List.init B.slot_rows (fun row ->
           String.init B.columns (fun col -> badge m (slot Home_box row col))))
  in
  if String.exists (fun c -> c <> '.' && c <> '/') marks then "badges " ^ marks
  else "no badges"

let refusal m = if Home_message.refused m then "a refusal" else "no refusal"

let cursors =
  [ slot Home_box 0 0; slot Home_box 3 5; slot Game_box 0 0; slot Game_box 0 1 ]

let boxes m =
  if not (B.shown m) then "no boxes"
  else
    String.concat "; "
      [
        "box " ^ Option.fold ~none:"unread" ~some:string_of_int (B.number m);
        "home " ^ pane_text m Home_box;
        "game row 1 " ^ String.sub (pane_text m Game_box) 0 B.columns;
        "cursor "
        ^ String.concat " "
            (List.map B.slot_to_string (List.filter (B.cursor_at m) cursors));
      ]

let readers =
  [
    ("main menu", main_menu);
    ("banner", banner);
    ("message box", message_box);
    ("game list", game_list);
    ("HOME tile", home_tile);
    ("boxes", boxes);
    ("no-entry marks", no_entry);
    ("refusal", refusal);
  ]

(* What each capture reads; a reader not named reads nothing. *)
type expected = {
  image : string;
  what : string;
  reads : (string * string) list;  (** reader, its text *)
}

let nothing reader =
  match reader with
  | "main menu" -> "no main menu"
  | "banner" -> "no banner"
  | "message box" -> "no message box"
  | "game list" -> "no game list"
  | "HOME tile" -> "no HOME tile"
  | "no-entry marks" -> "no badges"
  | "refusal" -> "no refusal"
  | _ -> "no boxes"

let box_152_after =
  "box 152; home xxxx../xxxxxx/xxxxxx/xxxxxx/xxx...; game row 1 ......; cursor \
   HOME's box row 4 column 6"

let two_lines = ("banner", "a two-line banner")

let refusal_reads =
  [ two_lines; ("message box", "a message box"); ("refusal", "a refusal") ]

let scarlet_box number home =
  ( "boxes",
    Printf.sprintf
      "box %d; home %s; game row 1 ......; cursor HOME's box row 1 column 1"
      number home )

let captures =
  [
    {
      image = "main-menu";
      what = "the main menu";
      reads = [ ("main menu", "main menu") ];
    };
    {
      image = "logging-in";
      what = "logging in";
      reads = [ ("banner", "a two-line banner") ];
    };
    {
      image = "loading-blank-banner";
      what = "the login banner, blank";
      reads = [ ("banner", "a blank banner") ];
    };
    {
      image = "game-select-cursor-on-bdsp";
      what = "the game list, cursor on BDSP, Z-A beside it";
      reads = [ ("game list", "cursor (1, 0), the game's icon (1, 1)") ];
    };
    {
      image = "boxes-152-before-bank-cursor-0-0";
      what = "box 152 before banking, cursor on HOME's first slot";
      reads =
        [
          ( "boxes",
            "box 152; home xxxx../xxxxxx/xxxxxx/xxx.../xxx...; game row 1 \
             xxx...; cursor HOME's box row 1 column 1" );
        ];
    };
    {
      image = "boxes-158-left-paged";
      what = "box 158, paged with R";
      reads =
        [
          ( "boxes",
            "box 158; home ....../....../....../....../......; game row 1 \
             xx....; cursor HOME's box row 1 column 1" );
        ];
    };
    {
      image = "boxes-159-left-paged";
      what = "box 159";
      reads =
        [
          ( "boxes",
            "box 159; home ....../....../....../....../......; game row 1 \
             xx....; cursor HOME's box row 1 column 1" );
        ];
    };
    {
      image = "boxes-164-left-paged";
      what = "box 164";
      reads =
        [
          ( "boxes",
            "box 164; home xx..../xx..../xx..../xx..../x.....; game row 1 \
             xx....; cursor HOME's box row 1 column 1" );
        ];
    };
    {
      image = "boxes-167-left-paged";
      what = "box 167";
      reads =
        [
          ( "boxes",
            "box 167; home xx.xxx/xx.xxx/xx..xx/xx..xx/xx..xx; game row 1 \
             xx....; cursor HOME's box row 1 column 1" );
        ];
    };
    {
      image = "boxes-6-one-digit";
      what = "box 6 on console A: one digit";
      reads =
        [
          ( "boxes",
            "box 6; home ..xxxx/x.x.x./.x...x/xxxxx./.x.xxx; game row 1 \
             ......; cursor HOME's box row 1 column 1" );
        ];
    };
    {
      image = "boxes-46-two-digits";
      what = "box 46 on console A: two digits";
      reads =
        [
          ( "boxes",
            "box 46; home x.xxxx/xxxxxx/..xx.x/.x..../..xxxx; game row 1 \
             ......; cursor HOME's box row 1 column 1" );
        ];
    };
    {
      image = "boxes-152-after-bank";
      what = "box 152 after banking: three more in HOME's, the game's emptied";
      reads = [ ("boxes", box_152_after) ];
    };
    {
      image = "boxes-saving";
      what = "saving: its two lines over the boxes";
      reads = [ ("banner", "a two-line banner"); ("boxes", box_152_after) ];
    };
    {
      image = "boxes-question-mark-warning";
      what = "the \"?\" warning after a drop, the boxes dimmed";
      reads =
        [ ("banner", "a two-line banner"); ("message box", "a message box") ];
    };
    {
      image = "message-refusal-group";
      what = "HOME's refusal of a group (含有無法送到...)";
      reads = refusal_reads;
    };
    {
      image = "message-refusal-one";
      what = "HOME's refusal of one Pokémon (無法將此寶可夢...)";
      reads = refusal_reads;
    };
    {
      image = "message-question-warning-frame-134";
      what = "the \"?\" warning, a 640x360 frame scaled up";
      reads = [ two_lines ];
    };
    {
      image = "message-saved-frame-152";
      what = "HOME's saved message, a 640x360 frame scaled up";
      reads =
        [ ("banner", "a one-line banner"); ("message box", "a message box") ];
    };
    {
      image = "message-saved-start-frame-183";
      what = "the saved message's first characters, scaled up";
      reads = [ ("banner", "a one-line banner") ];
    };
    {
      image = "logging-in-frame-24";
      what = "logging in, a 640x360 frame scaled up";
      reads = [ two_lines ];
    };
    {
      image = "linking-frame-41";
      what = "linking with the game, a 640x360 frame scaled up";
      reads = [ two_lines ];
    };
    {
      image = "saving-spinner";
      what = "saving, the spinner as run 7's false warnings read it";
      reads = [ ("banner", "a two-line banner") ];
    };
    {
      image = "saving-frame-176";
      what = "saving, run 7's frame 176 (640x360, scaled up)";
      reads = [ ("banner", "a two-line banner") ];
    };
    {
      image = "saving-frame-187";
      what = "saving, run 7's frame 187 (640x360, scaled up)";
      reads = [ ("banner", "a two-line banner") ];
    };
    {
      image = "boxes-296-scarlet";
      what = "box 296 connected to Scarlet";
      reads = [ scarlet_box 296 "xx..../xxx.x./.xx.xx/xxx..x/...x.." ];
    };
    {
      image = "boxes-297-scarlet";
      what = "box 297, white Seel and Dewgong in row 4";
      reads = [ scarlet_box 297 "xxxxx./xxxxxx/xxxxxx/xxxxxx/xxxxx." ];
    };
    {
      image = "boxes-298-scarlet";
      what = "box 298, red and orange Pokémon in row 3";
      reads = [ scarlet_box 298 "xxx..x/..x.xx/xxx.x./.x.xx./xx.x.." ];
    };
    {
      image = "boxes-299-scarlet";
      what = "box 299, red Pokémon in rows 1 and 2";
      reads = [ scarlet_box 299 "xx.xxx/..xxxx/xxxxx./.x..../x..xxx" ];
    };
    {
      image = "boxes-300-scarlet";
      what = "box 300, every Pokémon marked";
      reads =
        [
          scarlet_box 300 "xxxxxx/xxxxxx/xxxxxx/xxx.../xxxxx.";
          ("no-entry marks", "badges xxxxxx/xxxxxx/xxxxxx/xxx.../xxxxx.");
        ];
    };
    {
      image = "boxes-61-shields";
      what = "box 61, three shields";
      reads =
        [ ("no-entry marks", "badges ..ss../....../....../....s./......") ];
    };
    {
      image = "boxes-61-shields-cursor";
      what = "box 61, the cursor on a shield";
      reads =
        [ ("no-entry marks", "badges ..ss../....../....../....s./......") ];
    };
    {
      image = "boxes-63-shield-and-mark";
      what = "box 63, a shield and marks";
      reads =
        [ ("no-entry marks", "badges xxx..s/x...../xxx.../..xx../..xx.x") ];
    };
    {
      image = "boxes-65";
      what = "box 65, marks only";
      reads =
        [ ("no-entry marks", "badges ....../x.xxxx/x...xx/....../......") ];
    };
    {
      image = "boxes-67-green-badge";
      what = "box 67, a green badge beside a mark";
      reads =
        [ ("no-entry marks", "badges .....x/x.x.../....../....../......") ];
    };
    { image = "boxes-69"; what = "box 69, no badge"; reads = [] };
    {
      image = "game-24-question-badge";
      what = "the game's box 24, a '?' badge";
      reads = [];
    };
    {
      image = "switch-home-cursor-on-pokemon-home";
      what = "the Switch's HOME, cursor on Pokémon HOME";
      reads = [ ("HOME tile", "HOME's tile 0, the cursor on it") ];
    };
    {
      image = "switch-home-pokemon-home-third";
      what = "the Switch's HOME, Pokémon HOME third";
      reads = [ ("HOME tile", "HOME's tile 2") ];
    };
    {
      image = "switch-home-cursor-on-za-home-fifth-cut";
      what = "the Switch's HOME after PLZA closed: HOME the fifth, cut off";
      reads = [];
    };
  ]

let probes_of image = List.assoc ("./" ^ image ^ ".png") fixtures

let expected_of c reader =
  Option.value ~default:(nothing reader) (List.assoc_opt reader c.reads)

let capture_cases =
  List.concat_map
    (fun c ->
      List.map
        (fun (reader, read) : Table_test.case ->
          {
            name = Printf.sprintf "%s: %s" c.what reader;
            input = (fun () -> read (frame (probes_of c.image)));
            expectation = expected_of c reader;
          })
        readers)
    captures

(* The ▼ of a message on a 640x360 frame scaled up is too soft for the
   arrow's test under some shifts; native frames hold it. *)
let soft_arrow image =
  let name = Filename.basename image in
  if
    String.starts_with ~prefix:"message-" name
    && List.exists
         (fun shift -> String.starts_with ~prefix:("./" ^ shift ^ "/") image)
         [ "bright90"; "gminus12"; "grey10"; "rplus12" ]
    && List.mem "frame" (String.split_on_char '-' name)
  then Some "no message box"
  else None

let shifted_cases =
  List.concat_map
    (fun (reader, read) ->
      Image_probe_fixtures.shifted_cases
        ~prefix:(Printf.sprintf "shifted: %s: " reader)
        ?override:(if reader = "message box" then Some soft_arrow else None)
        ~fixtures ~shifted
        (fun probes -> read (frame probes)))
    readers

(* The loading ball where the arrow shows, logging in and saving (console A,
   2026-12-05-01-dex-sync-testing-4's frames 26, 28 and 166, 640x360): each
   row of its run three times, as on the whole frame, under the white strip
   of the warning's capture. *)
let ball_runs =
  [
    ( "tall, first row 0.75 of the widest",
      [ 0.4; 0.4; 0.47; 0.47; 0.53; 0.53; 0.53; 0.53 ]
      @ [ 0.53; 0.53; 0.53; 0.5; 0.4; 0.4; 0.2; 0.2 ] );
    ("squashed", [ 0.47; 0.47; 0.73; 0.73; 0.4; 0.4 ]);
    ( "rising",
      [ 0.07; 0.13; 0.13; 0.13; 0.43; 0.47; 0.47; 0.5; 0.4; 0.4; 0.37; 0.3 ] );
  ]

let with_arrow_rows_exact rows =
  List.map
    (fun (id, r) ->
      if id = "home.message_arrow" then
        (id, Wire.Line_shares { rows; columns = [] })
      else (id, r))
    (probes_of "boxes-question-mark-warning")

let with_arrow_rows rows =
  let thrice = List.concat_map (fun s -> [ s; s; s ]) rows in
  let pad = List.init 10 (fun _ -> 0.) in
  with_arrow_rows_exact (pad @ thrice @ pad)

let ball_cases =
  List.map
    (fun (what, rows) : Table_test.case ->
      {
        name = "the loading ball, " ^ what ^ ": message box";
        input = (fun () -> message_box (frame (with_arrow_rows rows)));
        expectation = "no message box";
      })
    ball_runs

(* Every distinct result of the arrow's probe on console A's run
   2026-12-05-01-dex-sync-testing-7 under the white banner
   (fixtures/run7.arrow_rows.jsonl, cut from its wire log): logging in
   (25.7-47.6 s) and saving (from 170.2 s) show the loading ball, never the
   arrow; the "?" warning after HOME 284's drop (129.6-129.8 s, until its A)
   shows the arrow. *)
let run7_cases =
  let read line =
    let j = Yojson.Safe.from_string line in
    let open Yojson.Safe.Util in
    ( to_string (member "what" j),
      to_number (member "t_ms" j),
      List.map to_number (to_list (member "rows" j)) )
  in
  In_channel.with_open_text "run7.arrow_rows.jsonl" In_channel.input_lines
  |> List.map (fun line ->
         let what, t_ms, rows = read line in
         ({
            name = Printf.sprintf "run 7, %s at %.1f ms: message box" what t_ms;
            input = (fun () -> message_box (frame (with_arrow_rows_exact rows)));
            expectation =
              (if what = "the ? warning" then "a message box"
               else "no message box");
          }
           : Table_test.case))

(* The shields on the captures (row, column); every other slot of HOME's box,
   and each probe the test spec moved onto the game's box, shows none. *)
let shields =
  let box_61 = [ (0, 2); (0, 3); (3, 4) ] in
  [
    ("boxes-61-shields", box_61);
    ("boxes-61-shields-cursor", box_61);
    ("boxes-63-shield-and-mark", [ (0, 5) ]);
  ]

let shield_scores (image, probes) =
  let name = Filename.remove_extension (Filename.basename image) in
  let on = Option.value ~default:[] (List.assoc_opt name shields) in
  let m = frame probes in
  List.filter_map
    (fun (id, _) ->
      match String.split_on_char '.' id with
      | [ "home"; kind; row; col ]
        when String.starts_with ~prefix:"no_entry_shield" kind ->
          let row = int_of_string row and col = int_of_string col in
          Option.map
            (fun v -> (kind = "no_entry_shield" && List.mem (row, col) on, v))
            (Option.map fst (Frame_box.score m id))
      | _ -> None)
    probes

(* The weakest shield and the strongest other slot, shifts included, printed
   against the limit. *)
let shield_headroom : Table_test.case =
  {
    name = "the shield's headroom";
    input =
      (fun () ->
        let scored = List.concat_map shield_scores (fixtures @ shifted) in
        let worst =
          List.fold_left
            (fun a (s, v) -> if s then Float.max a v else a)
            0. scored
        and best =
          List.fold_left
            (fun a (s, v) -> if s then a else Float.min a v)
            Float.infinity scored
        and shields = List.length (List.filter fst scored) in
        Printf.printf
          "headroom shield (limit %.3f): %d shields, worst %.4f; %d others, \
           best %.4f\n"
          No_entry_mark.max_shield_score shields worst
          (List.length scored - shields)
          best;
        if
          worst <= No_entry_mark.max_shield_score
          && best > No_entry_mark.max_shield_score
        then "within the limit"
        else "past the limit");
    expectation = "within the limit";
  }

(* The weakest refusal and the strongest other text, shifts included, printed
   against the limit. *)
let refusal_headroom : Table_test.case =
  {
    name = "the refusal's headroom";
    input =
      (fun () ->
        let scored =
          List.filter_map
            (fun (image, probes) ->
              Option.map
                (fun (v, _) ->
                  ( String.starts_with ~prefix:"message-refusal"
                      (Filename.basename image),
                    v ))
                (Frame_box.score (frame probes) "home.message_refusal"))
            (fixtures @ shifted)
        in
        let worst =
          List.fold_left
            (fun a (r, v) -> if r then Float.max a v else a)
            0. scored
        and best =
          List.fold_left
            (fun a (r, v) -> if r then a else Float.min a v)
            Float.infinity scored
        in
        Printf.printf
          "headroom refusal (limit %.3f): worst refusal %.4f, best other %.4f\n"
          Home_message.max_refusal_score worst best;
        if
          worst <= Home_message.max_refusal_score
          && best > Home_message.max_refusal_score
        then "within the limit"
        else "past the limit");
    expectation = "within the limit";
  }

let () =
  Table_test.run "home_readers"
    (capture_cases @ shifted_cases @ ball_cases @ run7_cases
    @ [ shield_headroom; refusal_headroom ])
