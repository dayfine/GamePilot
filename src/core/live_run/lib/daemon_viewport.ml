let ( let* ) = Result.bind

let request_line viewport =
  Wire.string_of_message (Request { id = 1; call = Viewport_set { viewport } })
  ^ "\n"

let setting_of_reply line =
  Daemon_call.decode_reply Wire.Viewport_setting.result_of_json line

let reply_timeout_s = 3.

let set ~port viewport =
  let* reply =
    Daemon_call.request ~port ~timeout_s:reply_timeout_s (request_line viewport)
  in
  setting_of_reply reply
