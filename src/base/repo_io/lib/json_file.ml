let read path =
  let json_error e = Filename.basename path ^ ": " ^ e in
  File_io.result ~json_error (fun () -> Yojson.Safe.from_file path)

let of_string text =
  File_io.result ~json_error:(( ^ ) "invalid JSON: ") (fun () ->
      Yojson.Safe.from_string text)

let write path json = File_io.result (fun () -> Yojson.Safe.to_file path json)
