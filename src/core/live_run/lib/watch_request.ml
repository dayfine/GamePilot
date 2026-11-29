let ( let* ) = Result.bind
let timeout_s = 1.
let chunk_size = 4096
let header_end = "\r\n\r\n"

let read_all fd =
  let buffer = Buffer.create chunk_size and chunk = Bytes.create chunk_size in
  let rec read () =
    let n = Unix.read fd chunk 0 chunk_size in
    if n > 0 then (
      Buffer.add_subbytes buffer chunk 0 n;
      read ())
  in
  read ();
  Buffer.contents buffer

let rec send fd request offset =
  let remaining = String.length request - offset in
  if remaining > 0 then
    let written = Unix.write_substring fd request offset remaining in
    if written > 0 then send fd request (offset + written)

(* The body of a 200 response, else the error the page gave. *)
let body_of response =
  match Strings.Find.substring response header_end with
  | None -> Error "invalid HTTP response from the watch page"
  | Some pos -> (
      let start = pos + String.length header_end in
      let body = String.sub response start (String.length response - start) in
      match String.split_on_char ' ' (String.sub response 0 pos) with
      | _ :: "200" :: _ -> Ok body
      | _ -> Error ("the watch page refused: " ^ String.trim body))

let exchange port head fd =
  Unix.setsockopt_float fd Unix.SO_RCVTIMEO timeout_s;
  Unix.setsockopt_float fd Unix.SO_SNDTIMEO timeout_s;
  Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
  send fd head 0;
  read_all fd

let post ~port path =
  if not Sys.win32 then Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  let head =
    Printf.sprintf
      "POST %s HTTP/1.1\r\n\
       Host: 127.0.0.1\r\n\
       Content-Length: 0\r\n\
       Connection: close\r\n\
       \r\n"
      path
  in
  let* response =
    Repo_io.File_io.result (fun () ->
        let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
        Fun.protect
          ~finally:(fun () -> Unix.close fd)
          (fun () -> exchange port head fd))
  in
  body_of response

let post_stop ~port ~token =
  let* body = post ~port ("/stop?token=" ^ token) in
  Ok (Strings.Contains.substring body {|"stopped":true|})
