(* Binary PGM (P5): magic, width, height, maxval (255), single whitespace
   byte, then width * height raw 8-bit pixels. *)

type t = { width : int; height : int; pixels : string }

let is_ws = function ' ' | '\t' | '\r' | '\n' -> true | _ -> false

let rec skip_ws_and_comments s len i =
  if i >= len then i
  else if is_ws s.[i] then skip_ws_and_comments s len (i + 1)
  else if s.[i] = '#' then
    let rec to_eol j =
      if j >= len then len else if s.[j] = '\n' then j + 1 else to_eol (j + 1)
    in
    skip_ws_and_comments s len (to_eol (i + 1))
  else i

let read_token s len i =
  let start = skip_ws_and_comments s len i in
  let rec stop j =
    if j >= len || is_ws s.[j] || s.[j] = '#' then j else stop (j + 1)
  in
  let end_ = stop start in
  if end_ = start then None else Some (String.sub s start (end_ - start), end_)

let ( let* ) = Result.bind

let read_int_token s len i label =
  match read_token s len i with
  | None -> Error ("PGM missing " ^ label)
  | Some (tok, next) -> (
      match int_of_string_opt tok with
      | Some n when n > 0 -> Ok (n, next)
      | _ -> Error ("PGM invalid " ^ label ^ ": " ^ tok))

let pgm_maxval = 255

let decode bytes =
  let len = String.length bytes in
  let* magic, i1 =
    match read_token bytes len 0 with
    | Some ("P5", next) -> Ok ("P5", next)
    | _ -> Error "PGM header must start with P5"
  in
  ignore magic;
  let* width, i2 = read_int_token bytes len i1 "width" in
  let* height, i3 = read_int_token bytes len i2 "height" in
  let* maxval, i4 = read_int_token bytes len i3 "maxval" in
  if maxval <> pgm_maxval then Error "PGM maxval must be 255"
  else if i4 >= len || not (is_ws bytes.[i4]) then
    Error "PGM missing separator before pixel data"
  else
    let data_start = i4 + 1 in
    let expected = width * height in
    if len - data_start <> expected then
      Error
        (Printf.sprintf "PGM pixel length %d does not match %dx%d"
           (len - data_start) width height)
    else Ok { width; height; pixels = String.sub bytes data_start expected }
