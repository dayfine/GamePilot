(* Effects.race_swap over a scripted daemon: the swap is one cancel with [then]
   and no release before it, the probes stay subscribed, and [stop] is watched
   from the first stick to the last, so a battle ends the walk whenever it comes.
   The daemon shows frame 1, 2, 3... whenever nothing else is due; the walk
   swaps on frame 3. *)

open OUnit2
open Matchers

let hello_result =
  {|{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"switch","game_code":"","frame_rate":60,"width":1920,"height":1080,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":1920,"height":1080}},"probe_kinds":[]}|}

let black : Wire.rgb = { r = 0.; g = 0.; b = 0. }

let frame seq =
  let result = Wire.Color_stats { mean = black; stddev = black } in
  let frame : Wire.frame =
    { seq; t_ms = float_of_int seq; probes = [ ("p", result) ] }
  in
  Session.Message (Wire.Notification (Wire.Frame { load = 0; frame }))

let batch_done batch_id =
  Session.Message
    (Wire.Notification (Wire.Batch_done { batch_id; seq = 9; t_ms = 9. }))

let reply id body =
  Session.Message
    (Wire.Response { id; outcome = Ok (Yojson.Safe.from_string body) })

(* What the daemon sends after a submit's reply, before the swap's reply and
   after it; the frames in [before_swap] are numbered by the script. *)
type script = {
  after_submit : Session.event list;
  before_swap : Session.event list;
  after_swap : Session.event list;
}

let quiet = { after_submit = []; before_swap = []; after_swap = [] }

let answers script id = function
  | Wire.Hello _ -> [ reply id hello_result ]
  | Wire.Submit { batch_id; _ } ->
      reply id (Printf.sprintf {|{"batch_id":%S,"start_seq":1}|} batch_id)
      :: script.after_submit
  | Wire.Cancel_then _ ->
      script.before_swap
      @ [ reply id {|{"released_seq":5}|} ]
      @ script.after_swap
  | Wire.Cancel -> [ reply id {|{"released_seq":5}|} ]
  | Wire.Subscribe _ -> [ reply id {|{"subscribed":["p"]}|} ]
  | Wire.Unsubscribe _ -> [ reply id {|{"unsubscribed":["p"]}|} ]
  | _ -> [ reply id "{}" ]

(* The transport and the calls it was sent, latest first. *)
let scripted script =
  let due = Queue.create () and sent = ref [] and shown = ref 0 in
  let send = function
    | Wire.Request { id; call } ->
        sent := call :: !sent;
        List.iter (fun event -> Queue.push event due) (answers script id call)
    | _ -> ()
  in
  let recv () =
    match Queue.take_opt due with
    | Some event -> event
    | None ->
        incr shown;
        frame !shown
  in
  ({ Session.send; recv; wall_ms = (fun () -> 0.) }, sent)

let hold button = [ Wire.press ~hold_ms:5000 ~cooldown_ms:0 [ button ] ]
let old_sticks = hold Wire.Up
let new_sticks = hold Wire.Right
let last_sticks = hold Wire.Left

let sticks_text commands =
  if commands = old_sticks then "old sticks"
  else if commands = new_sticks then "new sticks"
  else if commands = last_sticks then "last sticks"
  else "other commands"

let call_text = function
  | Wire.Submit { commands; _ } -> "submit " ^ sticks_text commands
  | Wire.Cancel_then { commands; _ } -> "cancel, then " ^ sticks_text commands
  | call -> Wire.method_name call

let raced_text = function
  | Effects.Finished d -> "finished " ^ d.batch_id
  | Effects.Stopped m -> Printf.sprintf "stopped at %d" m.seq

let p_probe =
  Wire.color_stats_probe ~id:"p"
    ~box:{ x = 0.; y = 0.; w = 1.; h = 1. }
    ~delivery:Every

let from n (m : Wire.frame) = m.seq >= n
let never = Fun.const false
let turned (_ : Wire.frame) = new_sticks

let walk ?(swap = from 3) ?(then_ = turned) stop () =
  Effects.with_probes [ p_probe ] (fun () ->
      raced_text (Effects.race_swap old_sticks ~stop ~swap ~then_))

(* How the walk ended, and the calls after [hello]. *)
let walked script program =
  let transport, sent = scripted script in
  let ended =
    match Session.run transport program with
    | ended -> ended
    | exception Effects.Stop_requested reason -> "stop requested: " ^ reason
  in
  (ended, List.tl (List.rev_map call_text !sent))

let case name script program ~ended ~calls =
  name >:: fun _ ->
  let got_end, got_calls = walked script program in
  assert_that got_end (equal_to ~printer:Fun.id ended);
  assert_that got_calls
    (equal_to ~printer:(String.concat "; ")
       (("subscribe" :: calls) @ [ "unsubscribe" ]))

let swap_call = "cancel, then new sticks"
let last_swap_call = "cancel, then last sticks"
let submit_call = "submit old sticks"

(* [then_] waits on frames before it gives the new sticks. *)
let waiting_until seq (_ : Wire.frame) =
  ignore (Effects.await ~timeout_ms:100 (from seq) : Effects.awaited);
  new_sticks

let stopping_from ?then_ n () =
  Effects.stop_when
    (fun m -> if from n m then Some "asked" else None)
    (walk ?then_ never)

let making_none (_ : Wire.frame) = failwith "no new sticks"

(* The walk whose [then_] raises, its exception as text. *)
let walk_making_none () =
  match walk ~then_:making_none never () with
  | ended -> ended
  | exception Failure why -> "raised: " ^ why

let daemon_stop = Session.Message (Wire.Notification (Wire.Stop "page"))

let raced_to_swap_text = function
  | Effects.Ended raced -> raced_text raced
  | Swap_due (m : Effects.measurements) -> Printf.sprintf "swap due at %d" m.seq

(* A [race_to_swap] with no batch held. *)
let swapped_with_none_held () =
  Effects.with_probes [ p_probe ] (fun () ->
      raced_to_swap_text
        (Effects.race_to_swap old_sticks ~stop:(from 3) ~swap:never))

(* New sticks on frame 3 and the last on frame 6, sent only once frame
   [last_ready] came. *)
let twice_swapped ?(last_ready = 6) stop () =
  let to_swap commands swap = Effects.race_to_swap commands ~stop ~swap in
  let last_race m =
    ignore (waiting_until last_ready m : Wire.command list);
    to_swap last_sticks never
  in
  let new_race (_ : Wire.frame) =
    match to_swap new_sticks (from 6) with
    | Swap_due m -> last_race m
    | Ended _ as ended -> ended
  in
  Effects.with_probes [ p_probe ] (fun () ->
      raced_to_swap_text
        (match to_swap old_sticks (from 3) with
        | Swap_due m -> new_race m
        | Ended _ as ended -> ended))

let () =
  run_test_tt_main
    ("race_swap"
    >::: [
           case "the new sticks replace the old with no release"
             { quiet with after_swap = [ batch_done "b2" ] }
             (walk never) ~ended:"finished b2" ~calls:[ submit_call; swap_call ];
           case "the old batch's late end is not the new one's"
             {
               quiet with
               before_swap = [ batch_done "b1" ];
               after_swap = [ frame 4; batch_done "b2" ];
             }
             (walk never) ~ended:"finished b2" ~calls:[ submit_call; swap_call ];
           case "a battle during the new sticks releases them" quiet
             (walk (from 6))
             ~ended:"stopped at 6"
             ~calls:[ submit_call; swap_call; "cancel" ];
           case "a battle on the swap's own frame: no swap" quiet
             (walk (from 3))
             ~ended:"stopped at 3" ~calls:[ submit_call; "cancel" ];
           case "a battle before the swap's reply"
             { quiet with before_swap = [ frame 40 ] }
             (walk (from 40))
             ~ended:"stopped at 40"
             ~calls:[ submit_call; swap_call; "cancel" ];
           case "a battle while the new sticks are made: they are not sent"
             quiet
             (walk ~then_:(waiting_until 5) (from 5))
             ~ended:"stopped at 5" ~calls:[ submit_call; "cancel" ];
           case "no swap due: as a race"
             { quiet with after_submit = [ frame 2; batch_done "b1" ] }
             (walk ~swap:never never) ~ended:"finished b1"
             ~calls:[ submit_call ];
           case "stop_when ends the new sticks" quiet (stopping_from 6)
             ~ended:"stop requested: asked"
             ~calls:[ submit_call; swap_call; "cancel" ];
           case "stop_when while the new sticks are made releases the old" quiet
             (stopping_from ~then_:(waiting_until 9) 5)
             ~ended:"stop requested: asked" ~calls:[ submit_call; "cancel" ];
           case "no new sticks made: the old are released" quiet
             walk_making_none ~ended:"raised: no new sticks"
             ~calls:[ submit_call; "cancel" ];
           case "the daemon's stop while they are made released the old"
             { quiet with after_submit = [ frame 3; daemon_stop ] }
             (walk ~then_:(waiting_until 9) never)
             ~ended:"stop requested: page" ~calls:[ submit_call ];
           case "race_swap swaps once, though swap holds on" quiet
             (walk ~swap:(from 3) (from 9))
             ~ended:"stopped at 9"
             ~calls:[ submit_call; swap_call; "cancel" ];
           case "race_to_swap swaps the new sticks too" quiet
             (twice_swapped (from 9))
             ~ended:"stopped at 9"
             ~calls:[ submit_call; swap_call; last_swap_call; "cancel" ];
           case "a battle while the second swap is made: it is not sent" quiet
             (twice_swapped ~last_ready:8 (from 8))
             ~ended:"stopped at 8"
             ~calls:[ submit_call; swap_call; "cancel" ];
           case "with no batch held, a race" quiet swapped_with_none_held
             ~ended:"stopped at 3" ~calls:[ submit_call; "cancel" ];
         ])
