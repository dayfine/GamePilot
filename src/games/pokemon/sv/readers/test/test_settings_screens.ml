(* 001-settings' readers (Main_menu, Options_menu, Yes_no, Dialog_box) on
   console A's frames of the checkpoint's screens (English, 2026-11-30,
   images/settings): the bedroom, the main menu on Options and on Save, the
   save's Yes/No, saving and saved messages, the Options list with Text Speed
   (Normal, Fast), Skip Cutscenes (Off, On) and Show Nicknames (Don't show)
   highlighted, and the settings' prompts: printing, finished, on Yes, the
   two-line warning and notice before "skip cutscenes?", and "Your settings
   have been saved.". Each frame reads as everything it shows, in one line,
   with each of three rows searched for the value 001-settings sets on it;
   and each frame with its colors shifted as another capture card might show
   it (fixtures/settings.<row>.shifted.probes.jsonl, regen_fixture.sh:
   brightness times 0.9 and 1.1, one channel plus or minus 12, 10% toward
   mid-grey), named <shift>/<frame>, reads as the frame itself. *)

open Sv_readers

let fixture row =
  Image_probe_fixtures.read_image_probes
    (Printf.sprintf "fixtures/settings.%s.probes.jsonl" row)

let dialog = function
  | Dialog_box.No_dialog -> None
  | Printing -> Some "dialog printing"
  | Finished -> Some "dialog finished"

let reading (probes : (string * Wire.probe_result) list) =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  let flag b s = if b then Some s else None in
  let parts =
    [
      Option.map (Printf.sprintf "menu row %d") (Main_menu.cursor m);
      flag (Options_menu.shown m) "options";
      flag (Options_menu.on_row m) "on row";
      flag (Options_menu.value_set m) "value set";
      Option.map (fun y -> if y then "yes" else "no") (Yes_no.yes_highlighted m);
      dialog (Dialog_box.read m);
    ]
  in
  String.concat ", " (List.filter_map Fun.id parts)

let frame_name path = Filename.remove_extension (Filename.basename path)

(* Frame, then its reading with Text Speed searched for Fast, Skip Cutscenes
   for On and Show Nicknames for Don't show. *)
let expected =
  [
    ("bedroom", "", "", "");
    ("main-menu-on-options", "menu row 0", "menu row 0", "menu row 0");
    ("main-menu-on-save", "menu row 1", "menu row 1", "menu row 1");
    ( "options-prompt-finished",
      "options, on row, dialog finished",
      "options, dialog finished",
      "options, dialog finished" );
    ( "options-prompt-on-yes",
      "options, on row, yes, dialog printing",
      "options, yes, dialog printing",
      "options, yes, dialog printing" );
    ( "options-prompt-printing",
      "options, on row, dialog printing",
      "options, dialog printing",
      "options, dialog printing" );
    ( "options-settings-saved",
      "options, on row, value set, dialog finished",
      "options, dialog finished",
      "options, dialog finished" );
    ( "options-show-nicknames-dont-show",
      "options",
      "options",
      "options, on row, value set" );
    ("options-skip-cutscenes-off", "options", "options, on row", "options");
    ( "options-skip-cutscenes-on",
      "options",
      "options, on row, value set",
      "options" );
    ( "options-skip-cutscenes-sure-on-yes",
      "options, on row, value set, yes, dialog printing",
      "options, yes, dialog printing",
      "options, yes, dialog printing" );
    ( "options-skip-warning-two-lines",
      "options, on row, value set, dialog finished",
      "options, dialog finished",
      "options, dialog finished" );
    ( "options-text-speed-fast",
      "options, on row, value set",
      "options",
      "options" );
    ("options-text-speed-normal", "options, on row", "options", "options");
    ( "options-warning-two-lines",
      "options, on row, value set, dialog finished",
      "options, dialog finished",
      "options, dialog finished" );
    ( "save-prompt-on-yes",
      "menu row 1, yes, dialog printing",
      "menu row 1, yes, dialog printing",
      "menu row 1, yes, dialog printing" );
    ( "saved-message",
      "menu row 1, dialog finished",
      "menu row 1, dialog finished",
      "menu row 1, dialog finished" );
    ( "saving",
      "menu row 1, dialog printing",
      "menu row 1, dialog printing",
      "menu row 1, dialog printing" );
  ]

let check row pick =
  let frames = fixture row in
  List.iter
    (fun ((name, _, _, _) as e) ->
      match List.find_opt (fun (p, _) -> frame_name p = name) frames with
      | None -> failwith (row ^ ": no frame " ^ name)
      | Some (_, probes) ->
          let got = reading probes and want = pick e in
          if got <> want then
            failwith
              (Printf.sprintf "%s %s: read \"%s\", expected \"%s\"" row name got
                 want))
    expected;
  if List.length frames <> List.length expected then
    failwith (row ^ ": a frame without an expectation")

let check_shifted row =
  let originals = fixture row in
  let shifted =
    Image_probe_fixtures.read_image_probes
      (Printf.sprintf "fixtures/settings.%s.shifted.probes.jsonl" row)
  in
  List.iter
    (fun (path, probes) ->
      let name = frame_name path in
      match List.find_opt (fun (p, _) -> frame_name p = name) originals with
      | None -> failwith (row ^ ": no original for " ^ path)
      | Some (_, original) ->
          let got = reading probes and want = reading original in
          if got <> want then
            failwith
              (Printf.sprintf "%s %s: read \"%s\", unshifted \"%s\"" row path
                 got want))
    shifted;
  if List.length shifted <> 9 * List.length originals then
    failwith (row ^ ": not every frame shifted 9 ways")

let () =
  List.iter check_shifted [ "text-speed"; "skip-cutscenes"; "show-nicknames" ];
  check "text-speed" (fun (_, t, _, _) -> t);
  check "skip-cutscenes" (fun (_, _, s, _) -> s);
  check "show-nicknames" (fun (_, _, _, n) -> n);
  print_endline "OK settings screens"
