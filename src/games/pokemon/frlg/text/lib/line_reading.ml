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

let holds_black (range : Wire.color_range) =
  let r, g, b = range.min in
  r = darkest && g = darkest && b = darkest

(* The daemon masks the template with the probe's ink too, so the drawing's
   text must be in the ink: white on black for a light ink. *)
let inverted (image : Text_drawing.image) =
  {
    image with
    pixels =
      Bytes.map (fun c -> Char.chr (brightest - Char.code c)) image.pixels;
  }

let template ?(ink = ink) glyphs (line : Text_lines.t) text =
  Text_drawing.draw_mask glyphs ~width:line.width ~indent:line.indent
    ~top:Text_lines.template_top ~height:Text_lines.template_height text
  |> Result.map (fun image -> if holds_black ink then image else inverted image)
  |> fun image -> Result.bind image Text_drawing.png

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

let upload ?ink glyphs line text =
  Result.map
    (fun png -> probe ?ink line text ~template:(Effects.upload_template png))
    (template ?ink glyphs line text)

let probes ?ink glyphs line candidates =
  let rec go acc = function
    | [] -> Ok (List.rev acc)
    | text :: rest -> (
        match upload ?ink glyphs line text with
        | Ok p -> go (p :: acc) rest
        | Error _ as err -> err)
  in
  go [] candidates

let await_probes line probes =
  let ids = List.map (fun (p : Wire.probe_spec) -> p.id) probes in
  let all_there m = List.for_all (fun id -> Effects.probe m id <> None) ids in
  match
    Effects.with_probes probes (fun () ->
        Effects.await ~timeout_ms:frame_timeout_ms all_there)
  with
  | Holds m -> Ok m
  | Timeout -> Error ("no frame with the probes of " ^ line.Text_lines.id)

let read_preferring ?max_score ?ink glyphs line candidates ~fallback =
  Result.bind
    (probes ?ink glyphs line (candidates @ fallback))
    (fun ps ->
      Result.map
        (pick_preferring ?max_score line candidates ~fallback)
        (await_probes line ps))

let read ?max_score ?ink glyphs line candidates =
  read_preferring ?max_score ?ink glyphs line candidates ~fallback:[]
