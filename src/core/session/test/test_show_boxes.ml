(* Effects.show_boxes: sent once, with no answer awaited, to a daemon whose
   hello lists "boxes"; to an older one nothing is sent, since it would answer
   with an error. The fake daemon answers hello only and then has nothing to
   say: a program that waited for more would be disconnected. *)

open OUnit2
open Matchers

let hello_result ~notes =
  Printf.sprintf
    {|{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"switch","game_code":"","frame_rate":60,"width":1920,"height":1080,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":1920,"height":1080}},"probe_kinds":[]%s}|}
    notes

let boxes : Wire.Watch.boxes =
  {
    hold_ms = 600;
    items =
      [
        {
          label = "Girafarig";
          at = { x = 0.41; y = 0.52; w = 0.06; h = 0.09 };
          marked = true;
        };
      ];
  }

(* The notifications the daemon got from a program that shows [shown]. *)
let notes_sent ?(shown = boxes) ~notes () =
  let queue = Queue.create () and sent = ref [] in
  let send : Wire.message -> unit = function
    | Wire.Request { id; call = Wire.Hello _ } ->
        let result = Yojson.Safe.from_string (hello_result ~notes) in
        Queue.push
          (Session.Message (Wire.Response { id; outcome = Ok result }))
          queue
    | Wire.Notification n -> sent := n :: !sent
    | Wire.Request _ | Wire.Response _ -> ()
  in
  let recv () =
    Option.value (Queue.take_opt queue) ~default:(Session.Closed "no answer")
  in
  Session.run
    { Session.send; recv; wall_ms = (fun () -> 0.) }
    (fun () -> Effects.show_boxes shown);
  List.rev !sent

let print notes =
  String.concat "; "
    (List.map
       (fun n -> Yojson.Safe.to_string (Wire.json_of_message (Notification n)))
       notes)

let test_listed _ =
  assert_that
    (notes_sent ~notes:{|,"watch_notes":["boxes"]|} ())
    (equal_to ~printer:print ~msg:"a daemon that lists boxes"
       [ Wire.Watch_boxes boxes ])

let test_older_daemon _ =
  assert_that (notes_sent ~notes:"" ())
    (equal_to ~printer:print ~msg:"a daemon with no watch_notes" [])

let test_other_notes_only _ =
  assert_that
    (notes_sent ~notes:{|,"watch_notes":["something_else"]|} ())
    (equal_to ~printer:print ~msg:"a daemon that lists another note" [])

(* JSON cannot hold these numbers, and the line would end the run. *)
let test_not_finite _ =
  let with_x x =
    List.map
      (fun (box : Wire.Watch.box) -> { box with at = { box.at with x } })
      boxes.items
  in
  let shown =
    {
      boxes with
      items = with_x Float.nan @ boxes.items @ with_x Float.infinity;
    }
  in
  assert_that
    (notes_sent ~shown ~notes:{|,"watch_notes":["boxes"]|} ())
    (equal_to ~printer:print ~msg:"only the box with finite coordinates"
       [ Wire.Watch_boxes boxes ])

let () =
  run_test_tt_main
    ("show_boxes"
    >::: [
           "sent to a daemon that lists boxes" >:: test_listed;
           "not sent to an older daemon" >:: test_older_daemon;
           "not sent when only another note is listed" >:: test_other_notes_only;
           "a box that is not finite is left out" >:: test_not_finite;
         ])
