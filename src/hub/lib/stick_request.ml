type t = {
  side : Daemon_tap.side;
  x : float;
  y : float;
  tilt : Wire.stick;
  hold_ms : int;
}

let min_hold_ms = 20
let max_hold_ms = 1000

let number = function
  | Some (`Float f) -> Some f
  | Some (`Int n) -> Some (float_of_int n)
  | _ -> None

let side_of = function
  | Some (`String s) -> Daemon_tap.side_of_string s
  | _ -> None

let expected =
  Printf.sprintf
    "expected {\"stick\": \"left\"|\"right\", \"x\": X, \"y\": Y, \"hold_ms\": \
     N}, x and y in -1..1, N in %d..%d"
    min_hold_ms max_hold_ms

let ( let* ) = Result.bind

let hold_of = function
  | Some (`Int n) when n >= min_hold_ms && n <= max_hold_ms -> Some n
  | _ -> None

let of_fields fields =
  let field k = List.assoc_opt k fields in
  let need o = Option.to_result ~none:expected o in
  let* side = need (side_of (field "stick")) in
  let* x = need (number (field "x")) in
  let* y = need (number (field "y")) in
  let* hold_ms = need (hold_of (field "hold_ms")) in
  let* tilt = Wire.stick x y in
  Ok { side; x; y; tilt; hold_ms }

let of_body body =
  match Repo_io.Json_file.of_string body with
  | Ok (`Assoc fields) -> of_fields fields
  | Ok _ | Error _ -> Error expected

let done_json ~console r (d : Wire.batch_done) =
  `Assoc
    [
      ("console", `String console);
      ("stick", `String (Daemon_tap.string_of_side r.side));
      ("x", `Float r.x);
      ("y", `Float r.y);
      ("hold_ms", `Int r.hold_ms);
      ("batch_id", `String d.batch_id);
      ("seq", `Int d.seq);
      ("t_ms", `Float d.t_ms);
    ]
