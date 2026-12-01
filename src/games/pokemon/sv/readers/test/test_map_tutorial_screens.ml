(* 002-map-tutorial's readers (Dialog_box, Overworld, White_a_button,
   Map_screen, with Main_menu and Yes_no for its save) on console A's frames of
   the checkpoint's screens (English, 2026-11-30, images/map-tutorial): walking
   the house, Mom's and Clavell's grey boxes finished and printing, the Rotom
   Phone's card, the overworld, the map's tutorial, its rotating and fixed
   views and a place's menu. Each frame reads as everything it shows, in one
   line; and each frame with its colors shifted as another capture card might
   show it (fixtures/map-tutorial.shifted.probes.jsonl, regen_fixture.sh),
   named <shift>/<frame>, reads as the frame itself. *)

open Sv_readers

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let dialog = function
  | Dialog_box.No_dialog -> None
  | Printing -> Some "dialog printing"
  | Finished -> Some "dialog finished"

let map = function
  | Map_screen.Not_shown -> None
  | Tutorial -> Some "map tutorial"
  | Rotating -> Some "map rotating"
  | Fixed -> Some "map fixed"

let reading (probes : (string * Wire.probe_result) list) =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  let flag b s = if b then Some s else None in
  let parts =
    [
      Option.map (Printf.sprintf "menu row %d") (Main_menu.cursor m);
      Option.map (fun y -> if y then "yes" else "no") (Yes_no.yes_highlighted m);
      map (Map_screen.read m);
      dialog (Dialog_box.read m);
      flag (Overworld.shown m) "overworld";
      flag (White_a_button.shown m) "white A";
    ]
  in
  String.concat ", " (List.filter_map Fun.id parts)

let frame_name path = Filename.remove_extension (Filename.basename path)

let expected =
  [
    ("bedroom-dressed", "");
    ("clavell-outside-printing", "dialog printing");
    ("map-fixed", "map fixed");
    ("map-place-menu", "");
    ("map-rotating", "map rotating");
    ("map-tutorial-page-1", "map tutorial");
    ("map-tutorial-page-4", "map tutorial");
    ("mom-finished", "dialog finished");
    ("outside-finished", "dialog finished");
    ("overworld-mailbox", "overworld");
    ("overworld-path", "overworld");
    ("rotom-phone-card", "white A");
    ("stairs-walking", "");
    ("upstairs-walking", "");
  ]

let check () =
  let frames = fixture "map-tutorial" in
  List.iter
    (fun (name, want) ->
      match List.find_opt (fun (p, _) -> frame_name p = name) frames with
      | None -> failwith ("no frame " ^ name)
      | Some (_, probes) ->
          let got = reading probes in
          if got <> want then
            failwith
              (Printf.sprintf "%s: read \"%s\", expected \"%s\"" name got want))
    expected;
  if List.length frames <> List.length expected then
    failwith "a frame without an expectation"

let check_shifted () =
  let originals = fixture "map-tutorial" in
  let shifted = fixture "map-tutorial.shifted" in
  List.iter
    (fun (path, probes) ->
      let name = frame_name path in
      match List.find_opt (fun (p, _) -> frame_name p = name) originals with
      | None -> failwith ("no original for " ^ path)
      | Some (_, original) ->
          let got = reading probes and want = reading original in
          if got <> want then
            failwith
              (Printf.sprintf "%s: read \"%s\", unshifted \"%s\"" path got want))
    shifted;
  if List.length shifted <> 9 * List.length originals then
    failwith "not every frame shifted 9 ways"

let () =
  if Array.length Sys.argv > 1 then
    List.iter
      (fun (p, probes) ->
        Printf.printf "    (%S, %S);\n" (frame_name p) (reading probes))
      (fixture Sys.argv.(1))
  else (
    check_shifted ();
    check ();
    print_endline "OK map tutorial screens")
