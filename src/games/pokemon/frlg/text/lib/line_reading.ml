type reading =
  | Read of { text : string; score : float }
  | No_match of { best : string option; score : float }

let max_score = 0.024
let frame_timeout_ms = 1000
let darkest = 0
let text_red_green_max = 144
let any_blue = 255

let ink : Wire.color_range =
  {
    min = (darkest, darkest, darkest);
    max = (text_red_green_max, text_red_green_max, any_blue);
  }

let light_min = 200
let brightest = 255

let light_ink : Wire.color_range =
  {
    min = (light_min, light_min, light_min);
    max = (brightest, brightest, brightest);
  }

(* The values' peach, (224, 165, 100) on a grey row and (255, 189, 115) on
   the cursor's white one. The range holds the greys 100..140
   too, which a template can be drawn in; it leaves out the red shadow (green
   under 10), both backgrounds (blue 223 and up) and the item names' dark grey
   left of the values. *)
let option_red_min = 100
let option_green_min = 100
let option_green_max = 210
let option_blue_min = 80
let option_blue_max = 140

let option_value_ink : Wire.color_range =
  {
    min = (option_red_min, option_green_min, option_blue_min);
    max = (brightest, option_green_max, option_blue_max);
  }

let holds_black (range : Wire.color_range) =
  let r, g, b = range.min in
  r = darkest && g = darkest && b = darkest

(* The daemon masks the template with the probe's ink too, so the drawing's
   text must be in the ink: black on white for a dark ink; otherwise the
   brightest grey the ink holds (white for a light ink) on black. *)
let ink_grey (range : Wire.color_range) =
  let r0, g0, b0 = range.min and r1, g1, b1 = range.max in
  let lo = max r0 (max g0 b0) and hi = min r1 (min g1 b1) in
  if lo <= hi && lo > darkest then Ok hi
  else Error "the ink holds no grey a template can be drawn in"

let half = 128

let tinted grey (image : Text_drawing.image) =
  {
    image with
    pixels =
      Bytes.map
        (fun c -> Char.chr (if Char.code c < half then grey else darkest))
        image.pixels;
  }

let template ?(ink = ink) glyphs (line : Text_lines.t) text =
  let drawn =
    Text_drawing.draw_mask glyphs ~width:line.width ~indent:line.indent
      ~top:Text_lines.template_top ~height:Text_lines.template_height text
  in
  let image =
    if holds_black ink then drawn
    else Result.bind (ink_grey ink) (fun grey -> Result.map (tinted grey) drawn)
  in
  Result.bind image Text_drawing.png

let probe_id (line : Text_lines.t) text = line.id ^ "/" ^ text

let probe ?(ink = ink) line text ~template =
  Wire.template_match_probe ~ink ~id:(probe_id line text)
    ~box:(Text_lines.box line) ~delivery:Latest ~template ()

let score line m text =
  match Effects.probe m (probe_id line text) with
  | Some (Wire.Template_match { score; _ }) -> Some (text, score)
  | _ -> None

let pick ?(max_score = max_score) line candidates m =
  let scored = List.filter_map (score line m) candidates in
  match List.sort (fun (_, a) (_, b) -> Float.compare a b) scored with
  | (text, score) :: _ when score <= max_score -> Read { text; score }
  | (text, score) :: _ -> No_match { best = Some text; score }
  | [] -> No_match { best = None; score = Float.infinity }

let pick_preferring ?max_score line candidates ~fallback m =
  match pick ?max_score line candidates m with
  | Read _ as r -> r
  | No_match _ -> pick ?max_score line fallback m

let template_probe ?ink glyphs line text =
  Result.map
    (fun png -> (png, probe ?ink line text))
    (template ?ink glyphs line text)

let collect_ok f items =
  let rec go acc = function
    | [] -> Ok (List.rev acc)
    | x :: rest -> (
        match f x with Ok v -> go (v :: acc) rest | Error _ as err -> err)
  in
  go [] items

let upload_many make items =
  Result.map
    (List.map (fun (png, to_probe) ->
         to_probe ~template:(Effects.upload_template png)))
    (collect_ok make items)

let probes ?ink glyphs line candidates =
  upload_many (template_probe ?ink glyphs line) candidates

let all_present probes =
  let ids = List.map (fun (p : Wire.probe_spec) -> p.id) probes in
  fun m -> List.for_all (fun id -> Effects.probe m id <> None) ids

let await_probes ?(timeout_ms = frame_timeout_ms) ~what probes =
  let ready = all_present probes in
  match
    Effects.with_probes probes (fun () -> Effects.await ~timeout_ms ready)
  with
  | Holds m -> Ok m
  | Timeout -> Error ("no frame with " ^ what)

let read_preferring ?max_score ?ink glyphs line candidates ~fallback =
  Result.bind
    (probes ?ink glyphs line (candidates @ fallback))
    (fun ps ->
      Result.map
        (pick_preferring ?max_score line candidates ~fallback)
        (await_probes ~what:("the probes of " ^ line.Text_lines.id) ps))

let read ?max_score ?ink glyphs line candidates =
  read_preferring ?max_score ?ink glyphs line candidates ~fallback:[]
