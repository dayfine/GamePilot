(* Under the title bars' darkest other colour, (0, 24, 99) on Seafloor and
   (82, 90, 99) on City, over the Switch's outline, which its scaling rings up
   to about 100 inside a stroke (mGBA draws it (57, 57, 57)). *)
let shadow_max = 98

let ink : Wire.color_range =
  { min = (0, 0, 0); max = (shadow_max, shadow_max, shadow_max) }

let max_score = 0.006

(* A sprite pair at x [176 - width / 2] (centre 16 in), y 28 (pokefirered
   pokemon_storage_system_graphics.c, [InitBoxTitle], [GetBoxTitleBaseX]),
   the text at its top left: centred on x 160, glyph cells from y 22. *)
let centre = 160
let glyph_top = 22

(* Blank pixels either side, so a short name (A) does not match inside a
   longer one that holds it. *)
let margin = 10

(* The template starts on an even game x and y: the Switch draws game pixel k
   of the GBA picture from frame pixel 180 + 6.5k across (5 + 6.5k down), a
   whole frame pixel only for an even k, and the daemon places a template on
   whole frame pixels. From an odd one, every edge of the drawing would sit
   half a frame pixel off the capture's. A name of odd left gets one more
   blank column on its left. *)
let parity x = x land 1

let line_of_width width : Text_lines.t =
  let left = centre - (width / 2) in
  let indent = margin + parity (left - margin) in
  {
    id = "pc_box_title";
    left;
    indent;
    glyph_top;
    width = width + indent + margin;
  }

let line glyphs text =
  Result.map line_of_width (Text_drawing.text_width glyphs text)

(* Glyph rows 0-11 (y 22-33): from row 0, an even y (see [line_of_width]);
   not row 12, since the title bar's dark frame runs along y 34 on some
   wallpapers (Desert), where it would put blank template pixels over it. *)
let rows_top = 0
let rows = 12
let slack = 2

let box (l : Text_lines.t) : Wire.box =
  Frlg_readers.Game_pixels.box
    {
      x = float (l.left - l.indent - slack);
      y = float (l.glyph_top + rows_top - slack);
      w = float (l.width + (2 * slack));
      h = float (rows + (2 * slack));
    }

let template glyphs text =
  Result.bind (line glyphs text) (fun l ->
      Text_drawing.draw_mask ~layer:Shadow glyphs ~width:l.width
        ~indent:l.indent ~top:rows_top ~height:rows text
      |> fun image ->
      Result.bind image Text_drawing.png |> Result.map (fun png -> (l, png)))

let probe_of (l : Text_lines.t) text ~template =
  (* The Switch's 6.5x scale: compare the template's whole pixels only. *)
  Wire.template_match_probe ~ink ~skip_seams:true
    ~id:(Line_reading.probe_id l text)
    ~box:(box l) ~delivery:Latest ~template ()

let title_line = line_of_width 0

let pick _glyphs candidates m =
  Line_reading.pick ~max_score title_line candidates m

let probes glyphs candidates =
  Line_reading.upload_many
    (fun text ->
      Result.map (fun (l, png) -> (png, probe_of l text)) (template glyphs text))
    candidates

let read glyphs candidates =
  Result.bind (probes glyphs candidates) (fun ps ->
      Result.map (pick glyphs candidates)
        (Line_reading.await_probes ~what:"the box title's probes" ps))
