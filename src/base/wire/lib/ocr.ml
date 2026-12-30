open Json_fields

type json = Yojson.Safe.t
type params = { invert : bool; min_dt_ms : float }
type t = { seq : int; t_ms : float; text : string; confidence : float }

let kind = "core.ocr@1"

let params ?(invert = false) ?(min_dt_ms = 0.) () =
  if Float.is_finite min_dt_ms && min_dt_ms >= 0. then Ok { invert; min_dt_ms }
  else error "%s: min_dt_ms must be finite and >= 0" kind

let params_of_json what j =
  let* invert = optional_field to_bool what "invert" j in
  let* min_dt_ms = optional_field to_float what "min_dt_ms" j in
  params ?invert ?min_dt_ms ()

let params_fields p =
  [ ("invert", `Bool p.invert); ("min_dt_ms", `Float p.min_dt_ms) ]

let of_json what j =
  let* seq = int_field what "seq" j in
  let* t_ms = float_field what "t_ms" j in
  let* text = string_field what "text" j in
  let+ confidence = float_field what "confidence" j in
  { seq; t_ms; text; confidence }

let to_json t =
  `Assoc
    [
      ("kind", `String kind);
      ("seq", `Int t.seq);
      ("t_ms", `Float t.t_ms);
      ("text", `String t.text);
      ("confidence", `Float t.confidence);
    ]
