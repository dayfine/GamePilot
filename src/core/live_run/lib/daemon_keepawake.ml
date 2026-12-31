let ( let* ) = Result.bind

let request_line (s : Wire.Keepawake.setting) =
  Wire.string_of_message
    (Request
       { id = 1; call = Keepawake_set { seconds = s.seconds; key = s.key } })
  ^ "\n"

let setting_of_reply line =
  Daemon_call.decode_reply Wire.Keepawake.result_of_json line

let reply_timeout_s = 3.

let set ~port setting =
  let* reply =
    Daemon_call.request ~port ~timeout_s:reply_timeout_s (request_line setting)
  in
  setting_of_reply reply
