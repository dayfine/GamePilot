(* The window at tile (2, 15), 26 tiles wide; its text from x 16, glyph tops
   at y 121 and 136, as mGBA frames and Switch captures show it. On the full
   width of the box a short candidate would match a blank line, and a line
   still printing would match its whole text: each candidate is matched on its
   own width plus the gap. *)
let lines = 2
let left = 16
let first_glyph_top = 121
let pitch = 15
let gap = 8

(* On the reader test's frames a line read right scores 0.054 at most (a
   Switch capture, 640x360 JPEG, its colours brightened; mGBA frames 0.008),
   and a candidate the line does not show 0.067 at least (an mGBA "zone." on a
   line showing "rose!"). *)
let max_score = 0.06

let line_of_width i width =
  {
    Text_lines.id = Printf.sprintf "dialog.%d" i;
    left;
    indent = 0;
    glyph_top = first_glyph_top + (pitch * i);
    width = width + gap;
  }

let line glyphs i text =
  Result.map (line_of_width i) (Text_drawing.text_width glyphs text)

(* The candidate's score on its own line, whatever it is. *)
let score glyphs i m text =
  match line glyphs i text with
  | Error _ -> None
  | Ok l -> (
      match Line_reading.pick ~max_score:Float.infinity l [ text ] m with
      | Read { score; _ } -> Some (text, score)
      | No_match _ -> None)

let pick glyphs i candidates m : Line_reading.reading =
  let scored = List.filter_map (score glyphs i m) candidates in
  match List.sort (fun (_, a) (_, b) -> Float.compare a b) scored with
  | (text, score) :: _ when score <= max_score -> Read { text; score }
  | (text, score) :: _ -> No_match { best = Some text; score }
  | [] -> No_match { best = None; score = Float.infinity }

let upload_on glyphs text l =
  let make png =
    Line_reading.probe l text ~template:(Effects.upload_template png)
  in
  Result.map make (Line_reading.template glyphs l text)

let upload glyphs i text =
  Result.bind (line glyphs i text) (upload_on glyphs text)

let collect_ok f items =
  let rec go acc = function
    | [] -> Ok (List.rev acc)
    | x :: rest -> (
        match f x with Ok v -> go (v :: acc) rest | Error _ as err -> err)
  in
  go [] items

let probes glyphs candidates =
  collect_ok
    (fun (i, text) -> upload glyphs i text)
    (List.concat_map
       (fun i -> List.map (fun text -> (i, text)) candidates)
       (List.init lines Fun.id))

let page glyphs candidates m =
  List.init lines (fun i -> pick glyphs i candidates m)

let frame_timeout_ms = 1000

let all_there probes m =
  List.for_all
    (fun (p : Wire.probe_spec) -> Effects.probe m p.id <> None)
    probes

let read_with glyphs candidates probes =
  let await () =
    Effects.await ~timeout_ms:frame_timeout_ms (all_there probes)
  in
  match Effects.with_probes probes await with
  | Holds m -> Ok (page glyphs candidates m)
  | Timeout -> Error "no frame with the message box's probes"

let read glyphs candidates =
  Result.bind (probes glyphs candidates) (read_with glyphs candidates)
