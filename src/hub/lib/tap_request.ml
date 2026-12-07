let of_body body =
  let named =
    match Repo_io.Json_file.of_string body with
    | Ok (`Assoc fields) -> (
        match List.assoc_opt "button" fields with
        | Some (`String b) -> Wire.button_of_string b
        | _ -> None)
    | Ok _ | Error _ -> None
  in
  Option.to_result named ~none:"expected {\"button\": NAME}, a protocol button"

let done_json ~console button (d : Wire.batch_done) =
  `Assoc
    [
      ("console", `String console);
      ("button", `String (Wire.string_of_button button));
      ("batch_id", `String d.batch_id);
      ("seq", `Int d.seq);
      ("t_ms", `Float d.t_ms);
    ]
