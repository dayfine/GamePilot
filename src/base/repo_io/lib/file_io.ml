let result ?(json_error = Fun.id) body =
  match body () with
  | value -> Ok value
  | exception Sys_error e -> Error e
  | exception Unix.Unix_error (e, fn, _) ->
      Error (fn ^ ": " ^ Unix.error_message e)
  | exception Yojson.Json_error e -> Error (json_error e)

let lock_held fd =
  match Unix.lockf fd Unix.F_TEST 1 with
  | () -> false
  | exception Unix.Unix_error ((Unix.EAGAIN | Unix.EACCES), _, _) -> true
  | exception Unix.Unix_error _ -> false
