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

(* The candidate's score on its own line, matched by probe id. *)
let pick _glyphs i candidates m =
  Line_reading.pick ~max_score (line_of_width i 0) candidates m

let probes glyphs candidates =
  Line_reading.upload_many
    (fun (i, text) ->
      Result.bind (line glyphs i text) (fun l ->
          Line_reading.template_probe glyphs l text))
    (List.concat_map
       (fun i -> List.map (fun text -> (i, text)) candidates)
       (List.init lines Fun.id))

let page glyphs candidates m =
  List.init lines (fun i -> pick glyphs i candidates m)

let read glyphs candidates =
  Result.bind (probes glyphs candidates) (fun ps ->
      Result.map (page glyphs candidates)
        (Line_reading.await_probes ~what:"the message box's probes" ps))
