(* Tm_case_lines on the mGBA TM case frames of the text fixtures: each row
   read on both lines at once, as the teach action reads it, from the
   tm_case and hm_case probes of the same image. *)

open Frlg_text

let moves =
  match Repo_io.Repo_files.locate Data_files.tm_hm_moves_eng with
  | Some path -> Tm_moves.load path
  | None -> failwith "TM moves not found"

let frames =
  List.concat_map
    (fun screen ->
      Image_probe_fixtures.read_image_probes
        ("fixtures/" ^ screen ^ ".probes.jsonl"))
    [ "tm_case"; "hm_case" ]

let frame image : Effects.measurements =
  let probes =
    List.concat_map (fun (i, p) -> if i = image then p else []) frames
  in
  { seq = 0; t_ms = 0.; probes }

let rows image =
  let m = frame ("mgba/tm-case/" ^ image ^ ".png") in
  List.init 5 (fun row ->
      Option.value ~default:"-" (Tm_case_lines.pick moves row m))
  |> String.concat ", "

(* What each frame's five rows show: an HM's move, a TM's, "-" for CLOSE or
   no row. *)
let reads =
  [
    ("01-top-hms", "CUT, FLY, SURF, STRENGTH, CALM MIND");
    ("02-hm-menu", "CUT, FLY, SURF, STRENGTH, CALM MIND");
    ("03-hms-and-tms", "SURF, STRENGTH, CALM MIND, TOXIC, GIGA DRAIN");
    ("04-tms", "TOXIC, GIGA DRAIN, EARTHQUAKE, SHOCK WAVE, FIRE BLAST");
    ("05-close", "EARTHQUAKE, SHOCK WAVE, FIRE BLAST, ROCK TOMB, -");
    ("07-bag-key-items", "-, -, -, -, -");
    ("08-bag-items", "-, -, -, -, -");
  ]

let line_text ((line : Text_lines.t), names) =
  Printf.sprintf "%s x %d, %d names" line.id line.left (List.length names)

let () =
  Table_test.run "tm_case_lines"
    ({
       Table_test.name = "row 2's lines: the TMs', then the HMs' 13 px right";
       input =
         (fun () ->
           String.concat "; " (List.map line_text (Tm_case_lines.lines moves 2)));
       expectation = "tm_case.2 x 112, 50 names; hm_case.2 x 125, 8 names";
     }
    :: List.map
         (fun (image, expected) ->
           {
             Table_test.name = image;
             input = (fun () -> rows image);
             expectation = expected;
           })
         reads)
