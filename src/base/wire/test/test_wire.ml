(* Decodes and re-encodes every golden file in protocol/v1; the result must be
   the same JSON value (number spelling and key order aside). *)

open OUnit2
open Matchers

(* The decoded value; a decode error fails the test with its message. *)
let decoded = function Ok v -> v | Error e -> assert_failure e

(* protocol/ sits outside the dune project, so find it from the build dir. *)
let protocol_dir () =
  let rec up dir =
    let candidate = Filename.concat (Filename.concat dir "protocol") "v1" in
    if Sys.file_exists candidate && Sys.is_directory candidate then candidate
    else
      let parent = Filename.dirname dir in
      if parent = dir then
        assert_failure "protocol/v1 not found above the test dir"
      else up parent
  in
  up (Sys.getcwd ())

let rec json_equal (a : Yojson.Safe.t) (b : Yojson.Safe.t) =
  match (a, b) with
  | (`Int _ | `Float _), (`Int _ | `Float _) ->
      let f = function `Int i -> float_of_int i | `Float f -> f | _ -> nan in
      f a = f b
  | `Assoc x, `Assoc y ->
      let sort = List.sort (fun (k, _) (l, _) -> compare k l) in
      List.length x = List.length y
      && List.for_all2
           (fun (k, v) (l, w) -> k = l && json_equal v w)
           (sort x) (sort y)
  | `List x, `List y ->
      List.length x = List.length y && List.for_all2 json_equal x y
  | _ -> a = b

(* Typed codecs for successful responses, by the method of the request with
   the same id (responses do not name their method). *)
let result_round_trips =
  [
    ( "hello",
      fun j -> Wire.(json_of_hello_result (decoded (hello_result_of_json j))) );
    ( "backend.load_state",
      fun j ->
        Wire.(json_of_load_state_result (decoded (load_state_result_of_json j)))
    );
    ( "backend.reset",
      fun j ->
        Wire.(json_of_load_state_result (decoded (load_state_result_of_json j)))
    );
    ( "backend.save_state",
      fun j -> Wire.(json_of_save_result (decoded (save_result_of_json j))) );
    ( "backend.save_frame",
      fun j -> Wire.(json_of_save_result (decoded (save_result_of_json j))) );
    ( "probe.upload_template",
      fun j ->
        Wire.(
          json_of_upload_template_result
            (decoded (upload_template_result_of_json j))) );
    ( "probe.upload_point_map",
      fun j ->
        Wire.(
          json_of_upload_point_map_result
            (decoded (upload_point_map_result_of_json j))) );
    ( "subscribe",
      fun j ->
        Wire.(json_of_subscribe_result (decoded (subscribe_result_of_json j)))
    );
    ("status", fun j -> Wire.Daemon_status.(to_json (decoded (of_json j))));
    ( "unsubscribe",
      fun j ->
        Wire.(
          json_of_unsubscribe_result (decoded (unsubscribe_result_of_json j)))
    );
    ( "submit",
      fun j -> Wire.(json_of_submit_result (decoded (submit_result_of_json j)))
    );
    ( "cancel",
      fun j -> Wire.(json_of_cancel_result (decoded (cancel_result_of_json j)))
    );
    ( "lease.acquire",
      fun j ->
        Wire.Lease.(json_of_acquire_result (decoded (acquire_result_of_json j)))
    );
    ( "lease.release",
      fun j ->
        Wire.Lease.(json_of_release_result (decoded (release_result_of_json j)))
    );
    ( "shutdown",
      fun j -> Wire.Shutdown.(json_of_result (decoded (result_of_json j))) );
    ( "keepawake.set",
      fun j -> Wire.Keepawake.(json_of_result (decoded (result_of_json j))) );
    ( "viewport.set",
      fun j ->
        Wire.Viewport_setting.(json_of_result (decoded (result_of_json j))) );
  ]

let read_golden dir file =
  Yojson.Safe.from_string
    (In_channel.with_open_bin (Filename.concat dir file) In_channel.input_all)

(* Request id -> method, from every golden request. *)
let methods_by_id dir files =
  List.filter_map
    (fun file ->
      match Wire.message_of_json (read_golden dir file) with
      | Ok (Wire.Request { id; call }) -> Some (id, Wire.method_name call)
      | Ok _ | Error _ -> None)
    files

(* [text] does not decode: the error names what is wrong. *)
let is_rejected ~msg text =
  match Wire.message_of_string text with
  | Ok _ -> assert_failure (msg ^ ": " ^ text)
  | Error _ -> ()

let golden_message dir file =
  decoded (Wire.message_of_json (read_golden dir file))

(* The probes of a subscribe request, none for any other message. *)
let subscribed = function
  | Wire.Request { call = Wire.Subscribe probes; _ } -> Some probes
  | _ -> None

(* The probe results of a frame notification, none for any other message. *)
let frame_probes = function
  | Wire.Notification (Wire.Frame { frame = { probes; _ }; _ }) -> Some probes
  | _ -> None

let quoted = Printf.sprintf "%S"
let json_text = Yojson.Safe.to_string

type gap = Wire.gap = {
  from_seq : int;
  to_seq : int;
  from_t_ms : float;
  to_t_ms : float;
}
[@@deriving show]

(* A call as it goes on the wire: the printer for calls and the probe specs
   they carry, whose types nest too deep to re-declare here for [show]. *)
let call_text call = Wire.string_of_message (Wire.Request { id = 0; call })
let spec_text spec = call_text (Wire.Subscribe [ spec ])
let probe id result = pair (equal_to ~printer:quoted ~msg:"probe id" id) result

let check_file dir methods file =
  let golden = read_golden dir file in
  let reencoded =
    if Filename.check_suffix file ".line.json" then
      Wire.(json_of_log_line (decoded (log_line_of_json golden)))
    else Wire.(json_of_message (decoded (message_of_json golden)))
  in
  assert_that reencoded
    (equal_to ~cmp:json_equal ~printer:json_text
       ~msg:(file ^ ": re-encoded differs from the golden file")
       golden);
  match Wire.message_of_json golden with
  | Ok (Wire.Response { id; outcome = Ok result }) ->
      let m =
        match List.assoc_opt id methods with
        | Some m -> m
        | None ->
            assert_failure (Printf.sprintf "%s: no request with id %d" file id)
      in
      let round_trip =
        match List.assoc_opt m result_round_trips with
        | Some round_trip -> round_trip
        | None -> assert_failure (file ^ ": no typed result codec for " ^ m)
      in
      assert_that (round_trip result)
        (equal_to ~cmp:json_equal ~printer:json_text
           ~msg:(file ^ ": typed result does not round-trip")
           result)
  | Ok _ | Error _ -> ()

let test_golden_files dir =
  let files =
    Sys.readdir dir |> Array.to_list
    |> List.filter (fun f -> Filename.check_suffix f ".json")
    |> List.sort compare
  in
  let methods = methods_by_id dir files in
  ( "at least 20 golden files" >:: fun _ ->
    assert_that (List.length files) (ge (module Int_ord) 20) )
  :: List.map (fun file -> file >:: fun _ -> check_file dir methods file) files

(* Bad input names the field instead of crashing. *)
let test_bad_frame _ =
  is_rejected ~msg:"bad frame decoded"
    {|{"jsonrpc":"2.0","method":"frame","params":{"seq":"x"}}|}

let frame_with result =
  Printf.sprintf
    {|{"jsonrpc":"2.0","method":"frame","params":{"seq":1,"load":0,"t_ms":0,"probes":{"p":%s}}}|}
    result

(* Probe results are decoded by kind: another kind with the same fields is
   not color stats, and a result without a kind is an error. *)
let test_other_kind _ =
  assert_that
    (decoded
       (Wire.message_of_string
          (frame_with
             {|{"kind":"core.other@1","mean":[1,2,3],"stddev":[1,2,3]}|})))
    (matching ~msg:"other kind decoded as something else" frame_probes
       (elements_are
          [
            probe "p"
              (matching ~msg:"other kind decoded as color stats"
                 (function Wire.Other _ -> Some () | _ -> None)
                 __);
          ]))

let test_no_kind _ =
  is_rejected ~msg:"probe result without kind decoded"
    (frame_with {|{"mean":[1,2,3],"stddev":[1,2,3]}|})

let golden_hash dir =
  decoded
    (Wire.upload_template_result_of_json
       (Yojson.Safe.Util.member "result"
          (read_golden dir "16-upload_template.response.json")))

(* The golden upload carries the 3x2 PNG's bytes, and its spec names the hash
   the golden response returned. *)
let test_template_upload dir _ =
  assert_that
    (golden_message dir "15-upload_template.request.json")
    (matching ~msg:"upload request decoded as something else"
       (function
         | Wire.Request { call = Wire.Upload_template { png }; _ } -> Some png
         | _ -> None)
       (field
          (fun png -> String.sub png 1 3)
          (equal_to ~printer:quoted ~msg:"upload is not a PNG" "PNG")));
  let hash = golden_hash dir in
  let box = { Wire.x = 0.5; y = 0.0; w = 0.5; h = 0.25 } in
  let word_box = { Wire.x = 0.38333; y = 0.1625; w = 0.425; h = 0.1 } in
  let ink = { Wire.min = (0, 0, 0); max = (144, 144, 255) } in
  assert_that
    (golden_message dir "17-subscribe.template_match.request.json")
    (matching ~msg:"template subscribe decoded as something else" subscribed
       (elements_are
          [
            equal_to ~printer:spec_text
              ~msg:"template subscribe differs from the constructor"
              (Wire.template_match_probe ~id:"cursor" ~box ~delivery:Latest
                 ~template:hash ());
            equal_to ~printer:spec_text
              ~msg:"ink subscribe differs from the constructor"
              (Wire.template_match_probe ~ink ~id:"bag.1/TM CASE" ~box:word_box
                 ~delivery:Latest ~template:hash ());
          ]));
  let box = { Wire.x = 0.558333; y = 0.125; w = 0.2; h = 0.1 } in
  let ink = { Wire.min = (0, 0, 0); max = (90, 90, 90) } in
  assert_that
    (golden_message dir "55-subscribe.skip_seams.request.json")
    (matching ~msg:"skip_seams subscribe decoded as something else" subscribed
       (elements_are
          [
            equal_to ~printer:spec_text
              ~msg:"skip_seams subscribe differs from the constructor"
              (Wire.template_match_probe ~ink ~skip_seams:true
                 ~id:"pc_box_title/BOX1" ~box ~delivery:Latest ~template:hash ());
          ]));
  (* Wrong length, '=' inside, padding before the end, a char outside the
     alphabet. *)
  List.iter
    (fun text ->
      is_rejected ~msg:"bad base64 decoded"
        (Printf.sprintf
           {|{"jsonrpc":"2.0","id":1,"method":"probe.upload_template","params":{"png":%S}}|}
           text))
    [ "TWF"; "TW=u"; "TQ==TWFu"; "T!Fu" ]

(* The golden map's two points and descriptors come back as the bytes sent. *)
let test_point_map_upload dir _ =
  let points = Bytes.create 24 in
  List.iteri
    (fun i v -> Bytes.set_int32_le points (4 * i) (Int32.bits_of_float v))
    [ 0.25; 0.5; 3.5; -1.5; -0.75; 12. ];
  assert_that
    (golden_message dir "80-upload_point_map.request.json")
    (matching ~msg:"map upload decoded as something else"
       (function Wire.Request { call; _ } -> Some call | _ -> None)
       (equal_to ~printer:call_text ~msg:"map upload differs"
          (Wire.Upload_point_map
             {
               points = Bytes.to_string points;
               descriptors = String.init 256 Char.chr;
             })));
  is_rejected ~msg:"bad base64 in a map decoded"
    {|{"jsonrpc":"2.0","id":1,"method":"probe.upload_point_map","params":{"points":"TWF","descriptors":""}}|}

let test_probe_constructors _ =
  let box = { Wire.x = 0.; y = 0.; w = 1.; h = 1. } in
  let spec = Wire.color_stats_probe ~id:"p" ~box ~delivery:Every in
  assert_that spec.kind
    (equal_to ~printer:quoted ~msg:"color stats kind" "core.color_stats@1");
  assert_that spec.template is_none;
  (* Bytes of every value survive base64, whatever the padding. *)
  List.iter
    (fun png ->
      let call = Wire.Upload_template { png } in
      assert_that
        (decoded
           (Wire.message_of_string
              (Wire.string_of_message (Wire.Request { id = 1; call }))))
        (matching ~msg:"upload round trip is not a request"
           (function Wire.Request { call; _ } -> Some call | _ -> None)
           (equal_to ~printer:call_text ~msg:"upload round trip" call)))
    [ ""; "\x00"; "\xff\xfe"; "PNG"; "\x89PNG\r\n" ]

(* The golden color count subscribe is what the constructor builds; in its
   frame the line without red pixels has no mean and the other one has. A
   range needs both ends. *)
let test_color_count dir _ =
  let box = { Wire.x = 0.0625; y = 0.75; w = 0.875; h = 0.09375 } in
  assert_that
    (golden_message dir "19-subscribe.color_count.request.json")
    (matching ~msg:"color count subscribe decoded as something else"
       (fun m ->
         match subscribed m with Some [ first; _ ] -> Some first | _ -> None)
       (equal_to ~printer:spec_text
          ~msg:"color count subscribe differs from the constructor"
          (Wire.color_count_probe ~id:"arrow_line1" ~box ~delivery:Every
             ~min:(160, 0, 0) ~max:(255, 120, 120))));
  let mean = function Wire.Color_count { mean; _ } -> Some mean | _ -> None in
  assert_that
    (golden_message dir "20-frame.color_count.notification.json")
    (matching ~msg:"color count frame decoded as something else" frame_probes
       (elements_are
          [
            probe "arrow_line1" (matching ~msg:"not a color count" mean is_none);
            probe "arrow_line2"
              (matching ~msg:"not a color count" mean
                 (is_some_and
                    (field
                       (fun (c : Wire.rgb) -> c.r)
                       (equal_to ~printer:Float.to_string ~msg:"red" 224.))));
          ]));
  is_rejected ~msg:"color count without max decoded"
    {|{"jsonrpc":"2.0","id":1,"method":"subscribe","params":{"probes":[{"id":"p","kind":"core.color_count@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"every","min":[0,0,0]}]}}|}

(* probe_images prints one line per image; blank lines (a trailing newline)
   are skipped and each probes map decodes like a frame's. *)
let test_image_probes _ =
  let text =
    {|{"image":"a.png","probes":{"bg":{"kind":"core.color_stats@1","mean":[1,2,3],"stddev":[0,0,0]}}}
{"image":"b.png","probes":{"cursor":{"kind":"core.template_match@1","score":0.5,"x":0.25,"y":0}}}
|}
  in
  assert_that
    (decoded (Wire.image_probes_of_string text))
    (elements_are
       [
         pair
           (equal_to ~printer:quoted "a.png")
           (elements_are
              [
                probe "bg"
                  (matching ~msg:"bg is not color stats"
                     (function
                       | Wire.Color_stats { mean; _ } -> Some mean.r | _ -> None)
                     (equal_to ~printer:Float.to_string ~msg:"bg mean red" 1.));
              ]);
         pair
           (equal_to ~printer:quoted "b.png")
           (elements_are
              [
                probe "cursor"
                  (matching ~msg:"cursor is not a template match"
                     (function
                       | Wire.Template_match { score; x; _ } -> Some (score, x)
                       | _ -> None)
                     (equal_to ~printer:[%show: float * float]
                        ~msg:"cursor score and x" (0.5, 0.25)));
              ]);
       ]);
  assert_that
    (Wire.image_probes_of_string {|{"probes":{}}|})
    (is_error_and_holds
       (equal_to ~msg:"probe_images line without image"
          "probe_images line: missing field \"image\""))

(* The golden status has every heartbeat fresh; a capture thread whose last
   frame is older than the limit is the one reported stuck. *)
let test_daemon_status dir _ =
  let golden =
    match golden_message dir "29-status.response.json" with
    | Wire.Response { outcome = Ok result; _ } ->
        decoded (Wire.Daemon_status.of_json result)
    | _ -> assert_failure "29-status.response.json: expected a result"
  in
  let module S = Wire.Daemon_status in
  assert_that (S.stuck golden) is_empty;
  assert_that golden.client
    (equal_to ~printer:[%show: string option] ~msg:"golden status: client"
       (Some "gamepilot-programs/0.1"));
  let stalled =
    {
      golden with
      threads =
        List.map
          (fun (th : S.thread) ->
            if th.name = "capture" then
              { th with t_ms = golden.t_ms -. S.stuck_limit_ms -. 1. }
            else th)
          golden.threads;
    }
  in
  assert_that (S.stuck stalled)
    (elements_are
       [
         field
           (fun (th : S.thread) -> th.name)
           (equal_to ~printer:quoted ~msg:"stuck" "capture");
       ])

(* v1.21: template_ncc, gap notification, submit start_at_t_ms. *)
let test_v1_21 dir _ =
  let box = { Wire.x = 0.45; y = 0.4; w = 0.08; h = 0.08 } in
  assert_that
    (golden_message dir "56-subscribe.template_ncc.request.json")
    (matching ~msg:"template_ncc subscribe decoded wrong" subscribed
       (elements_are
          [
            equal_to ~printer:spec_text
              ~msg:"template_ncc subscribe differs from constructor"
              (Wire.template_ncc_probe ~id:"eye.player" ~box ~delivery:Every
                 ~template:(golden_hash dir) ());
          ]));
  assert_that
    (golden_message dir "57-frame.template_ncc.notification.json")
    (matching ~msg:"template_ncc frame decoded wrong" frame_probes
       (elements_are
          [
            probe "eye.player"
              (matching ~msg:"not a template_ncc"
                 (function
                   | Wire.Template_ncc { score; _ } -> Some score | _ -> None)
                 (equal_to ~printer:Float.to_string ~msg:"score" 0.874215));
          ]));
  assert_that
    (golden_message dir "58-gap.notification.json")
    (matching ~msg:"gap notification decoded wrong"
       (function Wire.Notification (Wire.Gap gap) -> Some gap | _ -> None)
       (equal_to ~printer:show_gap ~msg:"gap"
          {
            Wire.from_seq = 1002;
            to_seq = 1004;
            from_t_ms = 16683.3;
            to_t_ms = 16750.0;
          }));
  assert_that
    (golden_message dir "59-submit.start_at.request.json")
    (matching ~msg:"submit start_at_t_ms decoded wrong"
       (function
         | Wire.Request { call = Wire.Submit { batch_id; start_at_t_ms; _ }; _ }
           ->
             Some (batch_id, start_at_t_ms)
         | _ -> None)
       (equal_to ~printer:[%show: string * float option] ~msg:"batch and start"
          ("timed1", Some 25000.5)))

(* v1.24: core.gray_pixels@1. *)
let test_v1_24 dir _ =
  let box = { Wire.x = 0.48; y = 0.66; w = 0.05; h = 0.08 } in
  assert_that
    (golden_message dir "63-subscribe.gray_pixels.request.json")
    (matching ~msg:"gray_pixels subscribe decoded wrong" subscribed
       (elements_are
          [
            equal_to ~printer:spec_text
              ~msg:"gray_pixels subscribe differs from constructor"
              (Wire.gray_pixels_probe ~id:"eye.capture" ~box ~delivery:Every);
          ]));
  assert_that
    (golden_message dir "64-frame.gray_pixels.notification.json")
    (matching ~msg:"gray_pixels frame decoded wrong" frame_probes
       (elements_are
          [
            probe "eye.capture"
              (matching ~msg:"not gray_pixels"
                 (function
                   | Wire.Gray_pixels { width; height; pixels } ->
                       Some (width, height, pixels)
                   | _ -> None)
                 (equal_to ~printer:[%show: int * int * string] ~msg:"pixels"
                    (4, 3, "\x0c\x28\xc8\xd2\x0f\x2c\xbe\xcd\x12\x3c\x78\x82")));
          ]))

(* v1.32: a gray_pixels probe shrunk by [scale], a camera's far band. *)
let test_gray_pixels_scale dir _ =
  let box = { Wire.x = 0.; y = 0.; w = 1.; h = 0.4444 } in
  assert_that
    (golden_message dir "79-subscribe.gray_pixels.scale.request.json")
    (matching ~msg:"gray_pixels scale subscribe decoded wrong" subscribed
       (elements_are
          [
            equal_to ~printer:spec_text
              ~msg:"gray_pixels scale subscribe differs from constructor"
              (Result.get_ok
                 (Wire.scaled_gray_pixels_probe ~scale:0.0833 ~id:"sv.far_band"
                    ~box ~delivery:Every));
          ]));
  assert_that
    (Result.is_error
       (Wire.scaled_gray_pixels_probe ~scale:1.5 ~id:"x" ~box ~delivery:Every))
    (equal_to true)

(* A template_ncc probe resized by [scale]: one per scale aims at a landmark
   seen nearer or farther. *)
let test_template_ncc_scale dir _ =
  let box = { Wire.x = 0.3; y = 0.2; w = 0.4; h = 0.5 } in
  assert_that
    (golden_message dir "75-subscribe.template_ncc.scale.request.json")
    (matching ~msg:"template_ncc scale subscribe decoded wrong" subscribed
       (elements_are
          [
            equal_to ~printer:spec_text
              ~msg:"template_ncc scale subscribe differs from constructor"
              (Wire.template_ncc_probe ~scale:0.85 ~id:"landmark:staff.png@0.85"
                 ~box ~delivery:Latest ~template:(golden_hash dir) ());
          ]))

(* v1.27: core.motion_flow@1. *)
let test_v1_27 dir _ =
  let ground_box = { Wire.x = 0.05; y = 0.55; w = 0.9; h = 0.35 } in
  let sky_box = { Wire.x = 0.05; y = 0.1; w = 0.9; h = 0.25 } in
  let ground_spec =
    decoded
      (Wire.motion_flow_probe ~id:"ground_flow" ~box:ground_box ~delivery:Latest
         ())
  in
  let sky_spec =
    decoded
      (Wire.motion_flow_probe ~id:"sky_flow" ~box:sky_box ~delivery:Every
         ~grid:{ cols = 2; rows = 1 } ~min_dt_ms:60.0 ~include_cells:true ())
  in
  assert_that
    (golden_message dir "68-subscribe.motion_flow.request.json")
    (matching ~msg:"motion_flow subscribe decoded wrong" subscribed
       (elements_are
          [
            equal_to ~printer:spec_text
              ~msg:"ground_flow subscribe differs from constructor" ground_spec;
            equal_to ~printer:spec_text
              ~msg:"sky_flow subscribe differs from constructor" sky_spec;
          ]));
  assert_that
    (golden_message dir "69-frame.motion_flow.notification.json")
    (matching ~msg:"motion_flow frame decoded wrong" frame_probes
       (elements_are
          [
            probe "ground_flow"
              (matching ~msg:"not motion_flow"
                 (function Wire.Motion_flow mf -> Some mf | _ -> None)
                 (equal_to ~msg:"ground_flow reading"
                    {
                      Wire.Motion_flow.dx = -0.012;
                      dy = 0.004;
                      speed = 0.013;
                      div = 0.003;
                      response = 0.78;
                      coherence = 0.91;
                      dt_ms = 33.3;
                      cells = None;
                    }));
            probe "sky_flow"
              (matching ~msg:"not motion_flow"
                 (function Wire.Motion_flow mf -> Some mf | _ -> None)
                 (equal_to ~msg:"sky_flow reading"
                    {
                      Wire.Motion_flow.dx = -0.01;
                      dy = 0.0;
                      speed = 0.01;
                      div = 0.0;
                      response = 0.85;
                      coherence = 1.0;
                      dt_ms = 66.667;
                      cells =
                        Some
                          [
                            { dx = -0.01; dy = 0.0; response = 0.84 };
                            { dx = -0.01; dy = 0.0; response = 0.86 };
                          ];
                    }));
          ]));
  let minimal_json =
    {|{"jsonrpc":"2.0","id":70,"method":"subscribe","params":{"probes":[{"id":"ground_flow","kind":"core.motion_flow@1","box":{"x":0.05,"y":0.55,"w":0.9,"h":0.35},"delivery":"latest"}]}}|}
  in
  assert_that
    (decoded (Wire.message_of_string minimal_json))
    (matching ~msg:"minimal motion_flow subscribe" subscribed
       (elements_are
          [
            equal_to ~printer:spec_text ~msg:"defaults filled on decode"
              ground_spec;
          ]));
  let check_invalid ~msg res =
    assert_that (Result.is_error res)
      (equal_to ~printer:string_of_bool ~msg true)
  in
  check_invalid ~msg:"scale 0 rejected"
    (Wire.motion_flow_probe ~scale:0.0 ~id:"bad" ~box:ground_box
       ~delivery:Latest ());
  check_invalid ~msg:"scale > 1 rejected"
    (Wire.motion_flow_probe ~scale:1.5 ~id:"bad" ~box:ground_box
       ~delivery:Latest ());
  check_invalid ~msg:"scale nan rejected"
    (Wire.motion_flow_probe ~scale:Float.nan ~id:"bad" ~box:ground_box
       ~delivery:Latest ());
  check_invalid ~msg:"grid cols 0 rejected"
    (Wire.motion_flow_probe ~grid:{ cols = 0; rows = 2 } ~id:"bad"
       ~box:ground_box ~delivery:Latest ());
  check_invalid ~msg:"grid rows 5 rejected"
    (Wire.motion_flow_probe ~grid:{ cols = 2; rows = 5 } ~id:"bad"
       ~box:ground_box ~delivery:Latest ());
  check_invalid ~msg:"negative min_dt_ms rejected"
    (Wire.motion_flow_probe ~min_dt_ms:(-1.0) ~id:"bad" ~box:ground_box
       ~delivery:Latest ());
  is_rejected ~msg:"invalid scale in JSON"
    {|{"jsonrpc":"2.0","id":71,"method":"subscribe","params":{"probes":[{"id":"bad","kind":"core.motion_flow@1","box":{"x":0.0,"y":0.0,"w":1.0,"h":1.0},"delivery":"latest","scale":0.0}]}}|}

(* v1.31: core.keyframe_match@1. The golden probe is the constructor's; its
   frame decodes to one hit per reference; bad settings are refused. *)
let test_v1_32 dir _ =
  let module K = Wire.Keyframe_match in
  let golden = golden_message dir "77-subscribe.keyframe_match.request.json" in
  let references =
    match subscribed golden with
    | Some [ (s : Wire.probe_spec) ] ->
        Option.fold ~none:[]
          ~some:(fun (p : K.params) -> p.references)
          s.keyframe
    | _ -> []
  in
  let params =
    decoded
      (K.params
         ~exclude:
           [
             { x = 0.42188; y = 0.33333; w = 0.15625; h = 0.66667 };
             { x = 0.78125; y = 0.63889; w = 0.21875; h = 0.36111 };
           ]
         ~min_dt_ms:200. references)
  in
  let box = { Wire.x = 0.; y = 0.; w = 1.; h = 0.69444 } in
  assert_that golden
    (matching ~msg:"keyframe subscribe decoded wrong" subscribed
       (elements_are
          [
            equal_to ~printer:spec_text ~msg:"keyframe probe differs"
              (Wire.keyframe_match_probe ~id:"rock_spot" ~box ~delivery:Latest
                 params);
          ]));
  assert_that
    (golden_message dir "78-frame.keyframe_match.notification.json")
    (matching ~msg:"keyframe frame decoded wrong" frame_probes
       (elements_are
          [
            probe "rock_spot"
              (matching ~msg:"not keyframe_match"
                 (function Wire.Keyframe_match h -> Some h | _ -> None)
                 (elements_are
                    [
                      equal_to
                        {
                          K.inliers = 49;
                          dx = -0.22133;
                          dy = 0.0127;
                          scale = 1.0798;
                          rot = -0.23;
                        };
                      equal_to
                        {
                          K.inliers = 55;
                          dx = 0.09905;
                          dy = -0.0213;
                          scale = 1.0952;
                          rot = 1.14;
                        };
                    ]));
          ]));
  let refused ~msg r = assert_bool msg (Result.is_error r) in
  refused ~msg:"no references" (K.params []);
  refused ~msg:"nine references" (K.params (List.init 9 string_of_int));
  refused ~msg:"ratio 1" (K.params ~ratio:1. [ "a" ]);
  refused ~msg:"work width 32" (K.params ~work_width:32 [ "a" ]);
  refused ~msg:"negative min_dt_ms" (K.params ~min_dt_ms:(-1.) [ "a" ]);
  refused ~msg:"exclude off the picture"
    (K.params ~exclude:[ { x = 0.9; y = 0.; w = 0.2; h = 1. } ] [ "a" ])

(* v1.37: core.upright_quads@1. *)
let quads_params ?(line = [ (0.5, 560.); (960.5, 512.); (1900.5, 540.) ])
    ?(above = 270.) ?(below = 81.) ?(first_level = 42) ?(level_step = 14)
    ?(min_height = 39.) ?(min_fit = 0.75) ?(scale = 0.5)
    ?(over = [ { Wire.Blob_find.low = (42, 50, 40); high = (95, 255, 255) } ])
    () =
  Wire.Upright_quads.params ~over ~hsv:true ~line ~above ~below ~first_level
    ~level_step ~min_height ~min_fit ~scale ()

let test_upright_quads dir _ =
  let module Q = Wire.Upright_quads in
  let params = Result.get_ok (quads_params ()) in
  let box = { Wire.x = 0.; y = 0.; w = 1.; h = 1. } in
  assert_that
    (golden_message dir "87-subscribe.upright_quads.request.json")
    (matching ~msg:"upright_quads subscribe decoded wrong" subscribed
       (elements_are
          [
            equal_to ~printer:spec_text ~msg:"upright_quads probe differs"
              (Wire.upright_quads_probe ~id:"huts.panels" ~box ~delivery:Every
                 params);
          ]));
  assert_that
    (golden_message dir "88-frame.upright_quads.notification.json")
    (matching ~msg:"upright_quads frame decoded wrong" frame_probes
       (elements_are
          [
            probe "huts.panels"
              (matching ~msg:"not upright_quads"
                 (function Wire.Upright_quads q -> Some q | _ -> None)
                 (equal_to
                    [
                      {
                        Q.left = 870.;
                        right = 918.;
                        top = (438.5, 436.25);
                        bottom = (540., 538.75);
                        level = 168;
                        fit = 0.95;
                        over = Some 0.125;
                      };
                      {
                        left = 918.;
                        right = 1038.;
                        top = (436., 441.);
                        bottom = (538., 540.5);
                        level = 126;
                        fit = 0.875;
                        over = Some 0.;
                      };
                    ]));
          ]))

(* v1.38: core.ocr@1. *)
let test_ocr dir _ =
  assert_that
    (golden_message dir "89-subscribe.ocr.request.json")
    (matching ~msg:"ocr subscribe decoded wrong" subscribed
       (elements_are
          [
            equal_to ~printer:spec_text ~msg:"ocr probe differs"
              (Wire.ocr_probe ~id:"skill"
                 ~box:{ Wire.x = 0.25; y = 0.5; w = 0.125; h = 0.04 }
                 ~delivery:Latest
                 (decoded (Wire.Ocr.params ~invert:true ~min_dt_ms:250. ())));
          ]));
  assert_that
    (golden_message dir "90-frame.ocr.notification.json")
    (matching ~msg:"ocr frame decoded wrong" frame_probes
       (elements_are
          [
            probe "skill"
              (matching ~msg:"not ocr"
                 (function Wire.Ocr t -> Some t | _ -> None)
                 (equal_to
                    {
                      Wire.Ocr.seq = 2401;
                      t_ms = 40016.7;
                      text = "\u{706b}\u{7130}\u{9b54}\u{6cd5} Lv.3";
                      confidence = 0.9877;
                    }));
          ]));
  assert_that
    (Wire.Ocr.params ~min_dt_ms:(-1.) ())
    (equal_to (Error "core.ocr@1: min_dt_ms must be finite and >= 0"))

let test_upright_quads_limits _ =
  let ok = List.map Result.is_ok in
  let all =
    equal_to ~printer:(fun l -> String.concat " " (List.map string_of_bool l))
  in
  let taken =
    [
      quads_params ();
      quads_params ~above:0. ~below:0. ();
      quads_params ~first_level:1 ~level_step:1 ();
      quads_params ~first_level:255 ~level_step:255 ();
      quads_params ~min_height:0.1 ();
      quads_params ~min_fit:0. ();
      quads_params ~min_fit:1. ();
      quads_params ~scale:1. ();
      quads_params ~over:[] ();
    ]
  in
  assert_that (ok taken) (all (List.map (fun _ -> true) taken));
  let refused =
    [
      quads_params ~line:[] ();
      quads_params ~line:[ (9., 5.); (9., 7.) ] ();
      quads_params ~line:[ (0., Float.nan) ] ();
      quads_params ~above:(-1.) ();
      quads_params ~below:(-1.) ();
      quads_params ~first_level:0 ();
      quads_params ~first_level:256 ();
      quads_params ~level_step:0 ();
      quads_params ~level_step:256 ();
      quads_params ~min_height:0. ();
      quads_params ~min_fit:(-0.1) ();
      quads_params ~min_fit:1.5 ();
      quads_params ~scale:0. ();
      quads_params ~scale:1.1 ();
      quads_params ~over:[ { low = (9, 0, 0); high = (1, 0, 0) } ] ();
    ]
  in
  assert_that (ok refused) (all (List.map (fun _ -> false) refused))

(* On the wire [over] is left out or has a range, as the daemon takes it. *)
let test_upright_quads_over _ =
  let module Q = Wire.Upright_quads in
  let fields = Q.params_fields (Result.get_ok (quads_params ~over:[] ())) in
  let decoded fields = Q.params_of_json "probe" (`Assoc fields) in
  assert_that
    (List.mem_assoc "over" fields)
    (equal_to ~printer:string_of_bool false);
  assert_bool "without over" (Result.is_ok (decoded fields));
  assert_that
    (decoded (("over", `List []) :: fields))
    (equal_to (Error "probe: over needs a range"))

(* v1.39: core.pixel_shifts@1. *)
let level_ground =
  {
    Wire.Pixel_shifts.up = (0., -0.93969, -0.34202);
    move_per_s = (0., -0.82941, 2.27877);
  }

let shifts_params ?work_width ?step ?(planes = [ level_ground ])
    ?(min_dt_ms = 200.) ?(focal = 0.65625) () =
  Wire.Pixel_shifts.params ?work_width ?step ~planes ~min_dt_ms ~focal ()

let test_pixel_shifts dir _ =
  let module P = Wire.Pixel_shifts in
  let box = { Wire.x = 0.; y = 0.; w = 1.; h = 1. } in
  assert_that
    (golden_message dir "91-subscribe.pixel_shifts.request.json")
    (matching ~msg:"pixel_shifts subscribe decoded wrong" subscribed
       (elements_are
          [
            equal_to ~printer:spec_text ~msg:"pixel_shifts probe differs"
              (Wire.pixel_shifts_probe ~id:"ground" ~box ~delivery:Latest
                 (decoded (shifts_params ())));
          ]));
  let shift dx dy miss = { P.dx; dy; miss } in
  assert_that
    (golden_message dir "92-frame.pixel_shifts.notification.json")
    (matching ~msg:"pixel_shifts frame decoded wrong" frame_probes
       (elements_are
          [
            probe "ground"
              (matching ~msg:"not pixel_shifts"
                 (function Wire.Pixel_shifts s -> Some s | _ -> None)
                 (equal_to
                    ~printer:(fun s -> Yojson.Safe.to_string (P.to_json s))
                    {
                      P.seq = 1805;
                      t_ms = 30083.3;
                      dt_ms = 216.7;
                      cols = 3;
                      rows = 2;
                      shifts =
                        [|
                          shift 1. 0. 0.;
                          shift (-2.5) 16. 0.0625;
                          shift 0. (-16.) 1.5;
                          shift 0.0625 0.5 15.9375;
                          shift (-0.0625) (-2048.) 15.9375;
                          shift 2047.9375 8. 0.5;
                        |];
                    }));
          ]))

let test_pixel_shifts_limits _ =
  let ok = List.map Result.is_ok in
  let all =
    equal_to ~printer:(fun l -> String.concat " " (List.map string_of_bool l))
  in
  let taken =
    [
      shifts_params ~work_width:64 ~step:2 ();
      shifts_params ~work_width:640 ~step:32 ();
      shifts_params ~planes:[] ~min_dt_ms:0. ();
      shifts_params ~planes:(List.init 8 (fun _ -> level_ground)) ();
    ]
  in
  assert_that (ok taken) (all (List.map (fun _ -> true) taken));
  let refused =
    [
      shifts_params ~work_width:63 ();
      shifts_params ~work_width:641 ();
      shifts_params ~step:1 ();
      shifts_params ~step:33 ();
      shifts_params ~focal:0. ();
      shifts_params ~focal:Float.infinity ();
      shifts_params ~min_dt_ms:(-1.) ();
      shifts_params ~planes:(List.init 9 (fun _ -> level_ground)) ();
      shifts_params ~planes:[ { level_ground with up = (0., -1.1, 0.) } ] ();
      shifts_params
        ~planes:[ { level_ground with move_per_s = (0., Float.nan, 0.) } ]
        ();
    ]
  in
  assert_that (ok refused) (all (List.map (fun _ -> false) refused))

(* A result without exactly one shift for each point is refused. *)
let test_pixel_shifts_grid dir _ =
  let shifts =
    match
      frame_probes
        (golden_message dir "92-frame.pixel_shifts.notification.json")
    with
    | Some [ (_, Wire.Pixel_shifts s) ] -> Wire.Pixel_shifts.to_json s
    | _ -> `Null
  in
  let with_field name value =
    match shifts with
    | `Assoc fields -> `Assoc ((name, value) :: List.remove_assoc name fields)
    | other -> other
  in
  let read j =
    Result.map (fun _ -> ()) (Wire.Pixel_shifts.of_json "ground" j)
  in
  assert_that
    (List.map read
       [
         shifts;
         with_field "rows" (`Int 3);
         with_field "cols" (`Int 0);
         with_field "miss" (`String "AAAA");
         with_field "dx" (`String "?");
       ])
    (equal_to
       [
         Ok ();
         Error "ground.dx: not one number for each point";
         Error "ground: no grid";
         Error "ground.miss: not one number for each point";
         Error "ground.dx: not base64";
       ])

(* A shift is written to the nearest sixteenth, held within what the wire can
   carry. *)
let test_pixel_shifts_written _ =
  let module P = Wire.Pixel_shifts in
  let written shift =
    let one =
      {
        P.seq = 1;
        t_ms = 200.;
        dt_ms = 100.;
        cols = 1;
        rows = 1;
        shifts = [| shift |];
      }
    in
    Result.map (fun (r : P.t) -> r.shifts) (P.of_json "ground" (P.to_json one))
  in
  assert_that
    (List.map written
       [
         { P.dx = 0.05; dy = -0.05; miss = 0.05 };
         { P.dx = 5000.; dy = -5000.; miss = 99. };
       ])
    (equal_to
       [
         Ok [| { P.dx = 0.0625; dy = -0.0625; miss = 0.0625 } |];
         Ok [| { P.dx = 2047.9375; dy = -2048.; miss = 15.9375 } |];
       ])

(* v1.34: core.camera_place@1. *)
let test_camera_place dir _ =
  let module C = Wire.Camera_place in
  let golden = golden_message dir "82-subscribe.camera_place.request.json" in
  let maps =
    match subscribed golden with
    | Some [ (s : Wire.probe_spec) ] ->
        Option.fold ~none:[] ~some:(fun (p : C.params) -> p.maps) s.camera_place
    | _ -> []
  in
  let focal = 0.65625 in
  let params =
    decoded
      (C.params
         ~exclude:[ { x = 0.40938; y = 0.375; w = 0.18125; h = 0.60278 } ]
         ~min_dt_ms:250. ~focal maps)
  in
  let box = { Wire.x = 0.0125; y = 0.0625; w = 0.975; h = 0.91667 } in
  assert_that golden
    (matching ~msg:"camera_place subscribe decoded wrong" subscribed
       (elements_are
          [
            equal_to ~printer:spec_text ~msg:"camera_place probe differs"
              (Wire.camera_place_probe ~id:"place" ~box ~delivery:Latest params);
          ]));
  assert_that
    (golden_message dir "83-frame.camera_place.notification.json")
    (matching ~msg:"camera_place frame decoded wrong" frame_probes
       (elements_are
          [
            probe "place"
              (matching ~msg:"not camera_place"
                 (function Wire.Camera_place p -> Some p | _ -> None)
                 (equal_to
                    {
                      C.seq = 1805;
                      t_ms = 30083.3;
                      hits =
                        [
                          Some
                            {
                              camera =
                                {
                                  x = -0.0999;
                                  y = -0.0195;
                                  z = 1.5338;
                                  yaw = -31.041;
                                  tilt = 2.107;
                                };
                              inliers = 498;
                              matched = 468;
                              rival = 94;
                              roll = -0.279;
                              sd =
                                {
                                  x = 0.0003;
                                  y = 0.00041;
                                  z = 0.00043;
                                  yaw = 0.00311;
                                  tilt = 0.00368;
                                };
                            };
                          None;
                        ];
                    }));
          ]));
  let refused ~msg r = assert_bool msg (Result.is_error r) in
  refused ~msg:"no maps" (C.params ~focal []);
  refused ~msg:"nine maps" (C.params ~focal (List.init 9 string_of_int));
  refused ~msg:"no focal length" (C.params ~focal:0. [ "a" ]);
  refused ~msg:"ratio 1" (C.params ~focal ~ratio:1. [ "a" ]);
  refused ~msg:"no rounds" (C.params ~focal ~guide_px:[] [ "a" ]);
  refused ~msg:"a round of 0 px" (C.params ~focal ~guide_px:[ 4.; 0. ] [ "a" ])

(* Lease.describe_error: a lease refusal names its holder as Lease.describe
   does; any other error gives its code and message. *)
let holder : Wire.Lease.t =
  {
    owner = "ctl:bring-up";
    client = "ctl:bring-up";
    held_ms = 4200;
    ttl_ms = 30000;
  }

let lease_held : Wire.error =
  {
    code = Wire.Lease.held_code;
    message = "input lease held by ctl:bring-up";
    data = Some (Wire.Lease.to_json holder);
  }

let test_describe_refusal _ =
  assert_that
    (Wire.Lease.describe_error lease_held)
    (equal_to ~printer:Fun.id
       ("refused: input lease held by " ^ Wire.Lease.describe holder))

let test_describe_other_error _ =
  assert_that
    (Wire.Lease.describe_error
       { code = -32602; message = "no button Home"; data = None })
    (equal_to ~printer:Fun.id "daemon error -32602: no button Home")

(* A daemon from before v1.35 lists no watch notes. *)
let test_hello_without_watch_notes _ =
  let hello =
    {|{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"mgba","game_code":"BPRE","frame_rate":59.7275,"width":240,"height":160,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":240,"height":160}},"probe_kinds":[]}|}
  in
  let result =
    decoded (Wire.hello_result_of_json (Yojson.Safe.from_string hello))
  in
  assert_that result.watch_notes
    (equal_to ~printer:(String.concat ", ") ~msg:"watch notes" [])

(* watch.counters with and without the optional until_ms: the field is left
   out when absent and the list round-trips. *)
let test_watch_counters _ =
  let counters =
    [
      Wire.Watch.counter "Attempt" "1/5";
      Wire.Watch.counter ~until_ms:1_800_000_000_000 "Countdown" "24:15";
    ]
  in
  let json = Wire.Watch.json_of_counters counters in
  let expected =
    `Assoc
      [
        ( "items",
          `List
            [
              `Assoc [ ("label", `String "Attempt"); ("value", `String "1/5") ];
              `Assoc
                [
                  ("label", `String "Countdown");
                  ("value", `String "24:15");
                  ("until_ms", `Int 1_800_000_000_000);
                ];
            ] );
      ]
  in
  assert_that json
    (equal_to ~printer:Yojson.Safe.to_string ~msg:"watch.counters json shape"
       expected);
  assert_bool "watch.counters round-trip with until_ms"
    (decoded (Wire.Watch.counters_of_json json) = counters)

let () =
  let dir = protocol_dir () in
  run_test_tt_main
    ("wire"
    >::: [
           "golden files round-trip" >::: test_golden_files dir;
           "bad frame rejected" >:: test_bad_frame;
           "a lease refusal names its holder" >:: test_describe_refusal;
           "another error gives code and message" >:: test_describe_other_error;
           "other kind with color stats fields stays Other" >:: test_other_kind;
           "probe result without kind rejected" >:: test_no_kind;
           "template upload" >:: test_template_upload dir;
           "point map upload" >:: test_point_map_upload dir;
           "color count" >:: test_color_count dir;
           "daemon status" >:: test_daemon_status dir;
           "probe constructors and upload round trip"
           >:: test_probe_constructors;
           "probe_images lines" >:: test_image_probes;
           "v1.21 template_ncc, gap, start_at_t_ms" >:: test_v1_21 dir;
           "v1.24 gray_pixels" >:: test_v1_24 dir;
           "v1.27 motion_flow" >:: test_v1_27 dir;
           "v1.31 keyframe_match" >:: test_v1_32 dir;
           "v1.34 camera_place" >:: test_camera_place dir;
           "v1.37 upright_quads" >:: test_upright_quads dir;
           "v1.38 ocr" >:: test_ocr dir;
           "upright_quads limits" >:: test_upright_quads_limits;
           "upright_quads over" >:: test_upright_quads_over;
           "v1.39 pixel_shifts" >:: test_pixel_shifts dir;
           "pixel_shifts limits" >:: test_pixel_shifts_limits;
           "pixel_shifts grid" >:: test_pixel_shifts_grid dir;
           "pixel_shifts written" >:: test_pixel_shifts_written;
           "template_ncc scale" >:: test_template_ncc_scale dir;
           "gray_pixels scale" >:: test_gray_pixels_scale dir;
           "hello without watch_notes" >:: test_hello_without_watch_notes;
           "watch.counters with and without until_ms" >:: test_watch_counters;
         ])
