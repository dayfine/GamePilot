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

(* The first response line: a notification (a broadcast [stop]) may come
   before it. *)
let rec read_reply input =
  match In_channel.input_line input with
  | None -> Error "daemon: closed the connection with no reply"
  | Some line when Strings.Contains.substring line "\"id\"" -> Ok line
  | Some _ -> read_reply input

let set ~port setting =
  let* fd =
    Repo_io.File_io.result (fun () ->
        Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0)
  in
  let reply =
    Repo_io.File_io.result (fun () ->
        Unix.setsockopt_float fd Unix.SO_RCVTIMEO reply_timeout_s;
        Unix.setsockopt_float fd Unix.SO_SNDTIMEO reply_timeout_s;
        Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
        let line = request_line setting in
        ignore (Unix.write_substring fd line 0 (String.length line) : int);
        read_reply (Unix.in_channel_of_descr fd))
  in
  ignore (Repo_io.File_io.result (fun () -> Unix.close fd));
  let* reply = Result.join reply in
  setting_of_reply reply
