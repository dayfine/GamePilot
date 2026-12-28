open Json_fields

type json = Yojson.Safe.t

let upload_template_result_of_json j =
  string_field "probe.upload_template.result" "template" j

let json_of_upload_template_result hash = `Assoc [ ("template", `String hash) ]

let upload_point_map_result_of_json j =
  string_field "probe.upload_point_map.result" "map" j

let json_of_upload_point_map_result hash = `Assoc [ ("map", `String hash) ]

let subscribe_result_of_json j =
  string_list_field "subscribe.result" "subscribed" j

let json_of_subscribe_result ids =
  `Assoc [ ("subscribed", json_of_strings ids) ]

let unsubscribe_result_of_json j =
  string_list_field "unsubscribe.result" "unsubscribed" j

let json_of_unsubscribe_result ids =
  `Assoc [ ("unsubscribed", json_of_strings ids) ]
