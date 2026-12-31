let blank = String.make 7 '_'
let unknown_word = "???"
let gap = 17
let first_left = 41
let field_one = Text_lines.mail_field_one ~width:0

let line glyphs text =
  Result.map
    (fun width -> Text_lines.mail_field_one ~width:(width + gap))
    (Text_drawing.text_width glyphs text)

let field_line glyphs ~row ~left text =
  Result.map
    (fun width -> Text_lines.mail_field ~row ~left ~width:(width + gap))
    (Text_drawing.text_width glyphs text)

let pick _glyphs candidates m = Line_reading.pick field_one candidates m

let probes_on line_of glyphs candidates =
  Line_reading.upload_many
    (fun text ->
      Result.bind (line_of glyphs text) (fun l ->
          Line_reading.template_probe glyphs l text))
    candidates

let read_on line_of probe_line glyphs candidates =
  Result.bind (probes_on line_of glyphs candidates) (fun ps ->
      Result.map
        (Line_reading.pick probe_line candidates)
        (Line_reading.await_probes ~what:"the mail field's probes" ps))

let read glyphs candidates = read_on line field_one glyphs candidates

let nothing : Line_reading.reading =
  No_match { best = None; score = Float.infinity }

let is_read candidates all_there m =
  all_there m
  &&
  match Line_reading.pick field_one candidates m with
  | Read _ -> true
  | No_match _ -> false

let await_with candidates ~timeout_ms probes =
  let all_there = Line_reading.all_present probes in
  let await () = Effects.await ~timeout_ms (is_read candidates all_there) in
  match Effects.with_probes probes await with
  | Holds m -> Line_reading.pick field_one candidates m
  | Timeout -> (
      match Effects.read () with
      | Some m when all_there m -> Line_reading.pick field_one candidates m
      | _ -> nothing)

let await_read glyphs candidates ~timeout_ms =
  Result.map
    (await_with candidates ~timeout_ms)
    (probes_on line glyphs candidates)

let next_left glyphs ~left text =
  Result.map (fun w -> left + w + gap) (Text_drawing.text_width glyphs text)

let read_field glyphs ~row ~left candidates =
  read_on (field_line ~row ~left)
    (Text_lines.mail_field ~row ~left ~width:0)
    glyphs candidates
