(* Icon_match on HOME boxes connected to Scarlet (captures of 2026-12-09,
   redacted to the box counter, the slots' empty test and the icon windows;
   images/README.md). The templates are harvested from the living dex's boxes
   1, 3, 5, 7 and 9 (National Dex 1-150). Box 261 is the dex-sync layout's
   first box: another copy of each species, with Alolan forms, a Charizard in
   Charmeleon's slot and empty slots. Box 277 holds species past 150 as well,
   which have no template here. Boxes 297 and 300 are spare boxes, each slot
   checked by eye (slot 1 by its name label: Victreebel, Beedrill). Box 261
   again with its colours shifted as another capture card might show them
   (icons.shifted.probes.jsonl): each slot must read the same species. *)

open Pokemon_home

let fixtures = Image_probe_fixtures.read_image_probes "icons.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes "icons.shifted.probes.jsonl"

let frame probes : Wire.frame = { seq = 1; t_ms = 0.; probes }
let image_frame name = frame (List.assoc ("./" ^ name) fixtures)
let living_boxes = [ 1; 3; 5; 7; 9 ]

let living =
  List.concat_map
    (fun box ->
      Icon_templates.harvest ~box
        ~species:(fun slot -> Icon_templates.living_dex_species ~box ~slot)
        (image_frame (Printf.sprintf "icons-box-%d.png" box)))
    living_boxes

let matcher = Icon_match.prepare living

(* A slot's reading, short: its species, "?" when unknown, "." when empty. *)
let short = function
  | Icon_match.Empty -> "."
  | Species g -> string_of_int g.national_dex
  | Unknown _ -> "?"

let readings m =
  String.concat " / "
    (List.init Box_view.slot_rows (fun row ->
         String.concat " "
           (List.init Box_view.columns (fun col ->
                short (Icon_match.read matcher m { pane = Home_box; row; col })))))

let box_case name expectation : Table_test.case =
  {
    name = "readings: " ^ name;
    input = (fun () -> readings (image_frame name));
    expectation;
  }

(* Box 261 in the layout: 4 5 6 25 26 35 / 36 37 38 43 44 45 / 50 51 52 53 58
   59 / 90 91 92 93 94 106 / 107 109 110 111 112 129. Slot 2 holds a
   Charizard, slots 5, 8 and 16 Alolan Raichu, Vulpix and Persian (unknown).
   Box 277: 219 228 229 234 261 262 / 283 284 299 313 314 325 / 326 358 396 1
   2 3 / 7 8 9 48 49 72 / 73 79 80 81 82 84; past 150 unknown, slot 27 a
   Galarian Slowbro. Box 297's slot 10 is an Alolan Geodude, 300's slot 26 a
   Ninjask (291). *)
let cases =
  [
    box_case "icons-box-261.png"
      "4 6 . . ? 35 / 36 ? 38 43 44 45 / . 51 52 ? 58 59 / . 91 92 93 94 106 / \
       107 . 110 111 112 129";
    box_case "icons-box-277.png"
      "? . ? ? ? ? / ? ? ? ? ? . / ? . ? 1 2 3 / 7 . 9 . 49 72 / 73 79 ? 81 82 \
       84";
    box_case "icons-box-297.png"
      "71 26 53 113 3 . / 72 73 36 ? 39 84 / 92 38 112 9 85 28 / 60 62 103 94 \
       86 87 / 96 79 123 76 79 .";
    box_case "icons-box-300.png"
      "15 105 13 10 65 83 / 42 78 104 121 20 98 / 114 98 99 68 115 12 / 141 \
       142 108 . . . / 142 ? 31 124 119 .";
  ]

let misplaced_cases : Table_test.case list =
  let m = image_frame "icons-box-261.png" in
  let layout = function 1 -> Some 4 | 2 -> Some 5 | _ -> None in
  let kept slot =
    match Icon_match.unless_misplaced matcher m layout slot with
    | Some n -> Printf.sprintf "kept as %d" n
    | None -> "dropped"
  in
  [
    {
      name = "layout template: Charmander in its slot";
      input = (fun () -> kept 1);
      expectation = "kept as 4";
    };
    {
      name = "layout template: Charizard in Charmeleon's slot";
      input = (fun () -> kept 2);
      expectation = "dropped";
    };
  ]

let harvest_cases : Table_test.case list =
  [
    {
      name = "harvest: the living dex's filled slots";
      input = (fun () -> string_of_int (List.length living));
      expectation = "150";
    };
    {
      name = "templates: JSON lines round trip";
      input =
        (fun () ->
          match Icon_templates.of_lines (Icon_templates.to_lines living) with
          | Ok back when back = living -> "same"
          | Ok _ -> "differ"
          | Error e -> e);
      expectation = "same";
    };
    {
      name = "templates: a wrong size is refused";
      input =
        (fun () ->
          match
            Icon_templates.of_lines
              {|{"national_dex":1,"box":1,"slot":1,"width":2,"height":1,"icon":"AAA="}|}
          with
          | Ok _ -> "read"
          | Error e -> e);
      expectation =
        "line 1: icon template: icon is not 72x47 base64 gray bytes.";
    };
  ]

let shifted_cases =
  Image_probe_fixtures.shifted_cases ~fixtures ~shifted (fun probes ->
      readings (frame probes))

let () =
  Table_test.run "icon_match"
    (cases @ misplaced_cases @ harvest_cases @ shifted_cases)
