open Json_fields

type json = Yojson.Safe.t

type backend = {
  kind : string;
  game_code : string;
  frame_rate : float;
  width : int;
  height : int;
  viewport : Probe.box;
  game_width : int;
  game_height : int;
}

(* Each decoder reads the last field first, as the record expression it
   replaces did, so the first error is the same. *)
let backend_of_json j =
  let what = "hello.result.backend" in
  let* game_size = field what "game_size" j in
  let* game_height = int_field (what ^ ".game_size") "height" game_size in
  let* game_width = int_field (what ^ ".game_size") "width" game_size in
  let* viewport = field what "viewport" j in
  let* viewport = Probe.box_of_json viewport in
  let* height = int_field what "height" j in
  let* width = int_field what "width" j in
  let* frame_rate = float_field what "frame_rate" j in
  let* game_code = string_field what "game_code" j in
  let+ kind = string_field what "kind" j in
  {
    kind;
    game_code;
    frame_rate;
    width;
    height;
    viewport;
    game_width;
    game_height;
  }

let json_of_backend
    {
      kind;
      game_code;
      frame_rate;
      width;
      height;
      viewport;
      game_width;
      game_height;
    } =
  `Assoc
    [
      ("kind", `String kind);
      ("game_code", `String game_code);
      ("frame_rate", `Float frame_rate);
      ("width", `Int width);
      ("height", `Int height);
      ("viewport", Probe.json_of_box viewport);
      ( "game_size",
        `Assoc [ ("width", `Int game_width); ("height", `Int game_height) ] );
    ]

type hello_result = {
  protocol : int;
  daemon : string;
  backend : backend;
  probe_kinds : string list;
  watch_notes : string list;
}

let hello_result_of_json j =
  let what = "hello.result" in
  let* watch_notes = field_opt what "watch_notes" j in
  let* watch_notes =
    if watch_notes = None then Ok [] else string_list_field what "watch_notes" j
  in
  let* probe_kinds = list_field what "probe_kinds" j in
  let* probe_kinds = map_list (to_string "probe_kinds") probe_kinds in
  let* backend = field what "backend" j in
  let* backend = backend_of_json backend in
  let* daemon = string_field what "daemon" j in
  let+ protocol = int_field what "protocol" j in
  { protocol; daemon; backend; probe_kinds; watch_notes }

let json_of_hello_result { protocol; daemon; backend; probe_kinds; watch_notes }
    =
  let notes =
    if watch_notes = [] then []
    else [ ("watch_notes", json_of_strings watch_notes) ]
  in
  `Assoc
    ([
       ("protocol", `Int protocol);
       ("daemon", `String daemon);
       ("backend", json_of_backend backend);
       ("probe_kinds", json_of_strings probe_kinds);
     ]
    @ notes)

type load_state_result = { seq : int; load : int }

let load_state_result_of_json j =
  let what = "backend.load_state.result" in
  let* load = int_field what "load" j in
  let+ seq = int_field what "seq" j in
  { seq; load }

let json_of_load_state_result { seq; load } =
  `Assoc [ ("seq", `Int seq); ("load", `Int load) ]

let save_result_of_json j = int_field "backend.save.result" "seq" j
let json_of_save_result seq = `Assoc [ ("seq", `Int seq) ]
