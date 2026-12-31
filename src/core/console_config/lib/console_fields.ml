let default_mgba_port = 47810
let max_port = 65535
let fourcc_length = 4

let is_id_char = function
  | 'a' .. 'z' | '0' .. '9' | '-' | '_' -> true
  | _ -> false

let valid_id s = s <> "" && String.for_all is_id_char s
let is_fourcc_char c = c >= ' ' && c <= '~'

let valid_capture_fourcc s =
  String.length s = fourcc_length
  && s.[0] <> ' '
  && String.for_all is_fourcc_char s

let req_string ~where key fields =
  match List.assoc_opt key fields with
  | Some (`String s) when String.trim s <> "" -> Ok (String.trim s)
  | Some (`String _) -> Error (where ^ key ^ " is empty")
  | Some _ -> Error (where ^ key ^ " is not a string")
  | None -> Error (where ^ "missing " ^ key)

let opt_string ~where key fields =
  match List.assoc_opt key fields with
  | None | Some `Null -> Ok None
  | Some (`String s) when String.trim s = "" -> Ok None
  | Some (`String s) -> Ok (Some (String.trim s))
  | Some _ -> Error (where ^ key ^ " is not a string")

let opt_port_field ~where key fields =
  match List.assoc_opt key fields with
  | None | Some `Null -> Ok None
  | Some (`Int p) when p > 0 && p <= max_port -> Ok (Some p)
  | Some (`Int p) ->
      Error (Printf.sprintf "%s%s is %d, not 1..%d" where key p max_port)
  | Some _ -> Error (where ^ key ^ " is not an integer")

let bad_fourcc ~where s =
  Printf.sprintf
    "%scapture_fourcc %S must be a 4-character ASCII code (e.g. YUYV, MJPG)"
    where s

let opt_capture_fourcc ~where fields =
  match List.assoc_opt "capture_fourcc" fields with
  | None | Some `Null -> Ok None
  | Some (`String s) when valid_capture_fourcc s -> Ok (Some s)
  | Some (`String s) -> Error (bad_fourcc ~where s)
  | Some _ -> Error (where ^ "capture_fourcc is not a string")
