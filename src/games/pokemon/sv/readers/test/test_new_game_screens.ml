(* SV's new-game readers (Violet_home_tile, Language_list, New_game_screens,
   and the name keyboard's cursor as Switch.Keyboard_typing reads it) on
   console A's frames of Violet's new game (2026-11-30, images/new-game): the
   language list highlighted on its first row (the console's Traditional
   Chinese) and on English, the look picker as it opens and lit on looks 8, 3
   and 1, the empty name keyboard, the ready screen on Ready!, the opening's
   Enrollment Application after it, and HOME (redacted to its title row) with
   the cursor on Violet's tile and on Scarlet's. Each frame reads as everything
   it shows, in one line, once with English's label searched and once with
   Traditional Chinese's: a label reads only on a row that is not
   highlighted. *)

open Sv_readers

let fixture tag =
  Image_probe_fixtures.read_image_probes
    (Printf.sprintf "fixtures/new-game.%s.probes.jsonl" tag)

let opt name = Option.map (Printf.sprintf "%s %d" name)

let reading (probes : (string * Wire.probe_result) list) =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  let parts =
    [
      (if Violet_home_tile.on_violet_tile m then Some "violet tile" else None);
      opt "language row" (Language_list.highlighted_row m);
      opt "label row" (Language_list.label_row m);
      (if New_game_screens.look_picker_shown m then Some "look picker" else None);
      opt "look" (New_game_screens.highlighted_look m);
      Option.map
        (fun (k : Switch.Code_keyboard.key) ->
          Printf.sprintf "cursor (%d, %d)" k.row k.col)
        (Switch.Code_keyboard.cursor m);
      opt "ready row" (New_game_screens.ready_row m);
    ]
  in
  String.concat ", " (List.filter_map Fun.id parts)

(* Frame, then its reading with English's label and with Traditional
   Chinese's. *)
let expected =
  [
    ("home-cursor-on-violet", "violet tile", "violet tile");
    ("home-cursor-on-scarlet", "", "");
    ("language-list-on-zh-hant", "language row 0, label row 1", "language row 0");
    ("language-list-on-english", "language row 1", "language row 1, label row 0");
    ("look-picker-opens-unlit", "look picker", "look picker");
    ("look-picker-on-8", "look picker, look 8", "look picker, look 8");
    ("look-picker-on-3", "look picker, look 3", "look picker, look 3");
    ("look-picker-on-1", "look picker, look 1", "look picker, look 1");
    ("name-keyboard-empty", "cursor (0, 0)", "cursor (0, 0)");
    ("ready-on-ready", "ready row 0", "ready row 0");
    ("opening-enrollment", "", "");
  ]

let frame_name path = Filename.remove_extension (Filename.basename path)

let check tag pick =
  let frames = fixture tag in
  List.iter
    (fun (name, en, zh) ->
      match List.find_opt (fun (p, _) -> frame_name p = name) frames with
      | None -> failwith (tag ^ ": no frame " ^ name)
      | Some (_, probes) ->
          let got = reading probes and want = pick (en, zh) in
          if got <> want then
            failwith
              (Printf.sprintf "%s %s: read \"%s\", expected \"%s\"" tag name got
                 want))
    expected;
  if List.length frames <> List.length expected then
    failwith (tag ^ ": a frame without an expectation")

let () =
  check "en" fst;
  check "zh-Hant" snd;
  print_endline "OK new-game screens"
