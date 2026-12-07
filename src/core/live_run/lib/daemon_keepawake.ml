let ( let* ) = Result.bind

let request_line (s : Wire.Keepawake.setting) =
  Wire.string_of_message
    (Request
       { id = 1; call = Keepawake_set { seconds = s.seconds; key = s.key } })
  ^ "\n"

let setting_of_reply line =
  match Wire.message_of_string line with
  | Ok (Response { outcome = Ok result; _ }) ->
      Result.map_error
        (fun e -> "daemon: " ^ e)
        (Wire.Keepawake.result_of_json result)
  | Ok (Response { outcome = Error e; _ }) -> Error ("daemon: " ^ e.message)
  | Ok _ -> Error "daemon: unexpected reply"
  | Error e -> Error ("daemon: " ^ e)

let reply_timeout_s = 3.

let set ~port setting =
  let* reply =
    Daemon_call.request ~port ~timeout_s:reply_timeout_s (request_line setting)
  in
  setting_of_reply reply
