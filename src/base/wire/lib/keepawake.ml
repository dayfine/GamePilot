open Json_fields

type json = Yojson.Safe.t
type setting = { seconds : int; key : string }

let result_of_json j =
  let* seconds = int_field "keepawake.set" "seconds" j in
  let+ key = string_field "keepawake.set" "key" j in
  { seconds; key }

let json_of_result { seconds; key } =
  `Assoc [ ("seconds", `Int seconds); ("key", `String key) ]
