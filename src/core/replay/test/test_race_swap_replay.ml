(* Effects.race_swap on a recorded wire log: a log with a swap replays to the
   end it had, and a program that swaps otherwise than the log diverges. *)

open OUnit2
open Matchers

let request ~id ~name params =
  Printf.sprintf
    {|{"dir":"in","t_ms":0,"msg":{"jsonrpc":"2.0","id":%d,"method":"%s","params":%s}}|}
    id name params

let response ~id result =
  Printf.sprintf
    {|{"dir":"out","t_ms":0,"msg":{"jsonrpc":"2.0","id":%d,"result":%s}}|} id
    result

let notification ~name params =
  Printf.sprintf
    {|{"dir":"out","t_ms":0,"msg":{"jsonrpc":"2.0","method":"%s","params":%s}}|}
    name params

let frame seq =
  notification ~name:"frame"
    (Printf.sprintf {|{"seq":%d,"load":0,"t_ms":%d,"probes":{}}|} seq seq)

let batch_done batch_id =
  notification ~name:"batch_done"
    (Printf.sprintf {|{"batch_id":"%s","seq":600,"t_ms":600}|} batch_id)

let batch ~batch_id button =
  Printf.sprintf
    {|{"batch_id":"%s","commands":[{"press":["%s"],"hold_ms":500,"cooldown_ms":0}]}|}
    batch_id button

let released = {|{"released_seq":503}|}

(* Up from the start, Right in its place from frame 502. *)
let swapped =
  [
    request ~id:1 ~name:"hello"
      {|{"protocol":1,"client":"gamepilot-programs/0.1"}|};
    response ~id:1
      {|{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"mgba","game_code":"BPRE","frame_rate":59.7275,"width":240,"height":160,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":240,"height":160}},"probe_kinds":[]}|};
    request ~id:2 ~name:"submit" (batch ~batch_id:"b1" "Up");
    response ~id:2 {|{"batch_id":"b1","start_seq":500}|};
    frame 501;
    frame 502;
    request ~id:3 ~name:"cancel"
      (Printf.sprintf {|{"then":%s}|} (batch ~batch_id:"b2" "Right"));
    frame 503;
    response ~id:3 released;
    frame 504;
  ]

let finished_log = swapped @ [ batch_done "b2" ]

let stopped_log =
  swapped @ [ request ~id:4 ~name:"cancel" "{}"; response ~id:4 released ]

let hold button = [ Wire.press ~hold_ms:500 ~cooldown_ms:0 [ button ] ]
let at seq (m : Wire.frame) = m.seq = seq
let never = Fun.const false

let race_swap ?(stop = never) button () =
  Effects.race_swap (hold Wire.Up) ~stop ~swap:(at 502)
    ~then_:(fun (_ : Wire.frame) -> hold button)

let race_stopped () = Effects.race (hold Wire.Up) ~stop:(at 502)

let raced_text = function
  | Effects.Finished d -> "finished " ^ d.batch_id
  | Effects.Stopped m -> Printf.sprintf "stopped at %d" m.seq

let replayed lines program =
  Result.bind (Replay.log_of_lines lines) (fun log ->
      Replay.check_with_backend log (fun (_ : Wire.backend) ->
          Ok (raced_text (program ()))))

let show = function Ok ended -> ended | Error e -> "error: " ^ e

let case name lines program expected =
  name >:: fun _ ->
  assert_that (replayed lines program) (equal_to ~printer:show expected)

let () =
  run_test_tt_main
    ("race_swap on a wire log"
    >::: [
           case "a swap that ran out" finished_log (race_swap Wire.Right)
             (Ok "finished b2");
           case "a battle after the swap" stopped_log
             (race_swap ~stop:(at 504) Wire.Right)
             (Ok "stopped at 504");
           case "other new sticks diverge" finished_log (race_swap Wire.Left)
             (Error
                "replay diverged: wire log line 7: commands differs: program \
                 sent cancel (id 3) then [press Left hold 500 cooldown 0], log \
                 has cancel (id 3) then [press Right hold 500 cooldown 0]");
           case "a release where the log swapped diverges" finished_log
             race_stopped
             (Error
                "replay diverged: wire log line 7: then differs: program sent \
                 cancel (id 3), log has cancel (id 3) then [press Right hold \
                 500 cooldown 0]");
         ])
