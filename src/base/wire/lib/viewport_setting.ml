open Json_fields

type json = Yojson.Safe.t
type t = { viewport : Probe.box; game_width : int; game_height : int }

let what = "viewport.set.result"

let result_of_json j =
  let* game_size = field what "game_size" j in
  let* game_width = int_field (what ^ ".game_size") "width" game_size in
  let* game_height = int_field (what ^ ".game_size") "height" game_size in
  let* viewport = field what "viewport" j in
  let+ viewport = Probe.box_of_json viewport in
  { viewport; game_width; game_height }

let json_of_result { viewport; game_width; game_height } =
  `Assoc
    [
      ("viewport", Probe.json_of_box viewport);
      ( "game_size",
        `Assoc [ ("width", `Int game_width); ("height", `Int game_height) ] );
    ]
