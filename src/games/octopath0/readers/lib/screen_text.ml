let probe ~picture ~id box =
  match (Switch.Native_box.probe_box ~picture box, Wire.Ocr.params ()) with
  | Some box, Ok params -> [ Wire.ocr_probe ~id ~box ~delivery:Latest params ]
  | _ -> []

let line m id =
  match Effects.probe m id with
  | Some (Wire.Ocr { text; _ }) when String.trim text <> "" ->
      Some (String.trim text)
  | _ -> None

let find words m id = Option.bind (line m id) (Expected_words.find words)
