let ( let* ) = Result.bind
let timeout_s = 1.
let chunk_size = 4096

let read_all fd =
  let buffer = Buffer.create chunk_size and chunk = Bytes.create chunk_size in
  let rec read () =
    let n = Unix.read fd chunk 0 chunk_size in
    if n = 0 then Buffer.contents buffer
    else (
      Buffer.add_subbytes buffer chunk 0 n;
      read ())
  in
  read ()

let rec send fd request offset =
  let remaining = String.length request - offset in
  if remaining > 0 then
    let written = Unix.write_substring fd request offset remaining in
    if written > 0 then send fd request (offset + written)

let split response =
  match Strings.Find.substring response "\r\n\r\n" with
  | None -> Error "invalid HTTP response from the watch page"
  | Some pos -> (
      let header = String.sub response 0 pos in
      let start = pos + String.length "\r\n\r\n" in
      let body = String.sub response start (String.length response - start) in
      match String.split_on_char ' ' header with
      | _ :: "200" :: _ -> Ok body
      | _ -> Error (String.trim body))

let exchange fd port head =
  Unix.setsockopt_float fd Unix.SO_RCVTIMEO timeout_s;
  Unix.setsockopt_float fd Unix.SO_SNDTIMEO timeout_s;
  Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
  send fd head 0;
  read_all fd

let request ~port ~method_ path =
  if not Sys.win32 then Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  let head =
    Printf.sprintf
      "%s %s HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n" method_
      path
  in
  let* response =
    Repo_io.File_io.result (fun () ->
        let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
        Fun.protect
          ~finally:(fun () -> Unix.close fd)
          (fun () -> exchange fd port head))
  in
  split response

let get port path = request ~port ~method_:"GET" path

let valid_token key =
  let valid_char = function
    | 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '-' | '_' -> true
    | _ -> false
  in
  key <> "" && String.for_all valid_char key

let page_token page =
  let ( let* ) = Option.bind in
  let prefix = {|name="gamepilot-token" content="|} in
  let* at = Strings.Find.substring page prefix in
  let start = at + String.length prefix in
  let* last = String.index_from_opt page start '"' in
  let key = String.sub page start (last - start) in
  if valid_token key then Some key else None

let token page =
  Option.to_result ~none:"no local control token from the watch page"
    (page_token page)

let keepawake ~port ~enabled =
  let* page = get port "/" in
  let* token = token page in
  let path =
    Printf.sprintf "/keepawake?token=%s&enabled=%d" token (Bool.to_int enabled)
  in
  let* _ = request ~port ~method_:"POST" path in
  Printf.printf "Keep Awake %s\n" (if enabled then "on" else "off");
  Ok 0
