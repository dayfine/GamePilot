(* Effects.stop_when over a fake daemon that shows frame 1, 2, 3... one per
   100 ms of a wait: a reason seen in a frame ends an await or a race there, a
   batch already sent runs out, and nothing is sent after it. A nested
   within_time or with_probes and a wait that raises behave as without it. *)

open OUnit2
open Matchers

exception Reader_broke

let frame_ms = 100

(* A batch lasts 3 frames. *)
let batch_frames = 3

let frame seq : Wire.frame =
  { seq; t_ms = float_of_int (frame_ms * seq); probes = [] }

(* What a program returned: its end, or its own time limit's cut. *)
type returned = Done | Cut

(* How a program ended: what it returned or the reason it stopped for, the
   batches sent, the last frame shown and the probes unsubscribed. *)
type ended = {
  result : (returned, string) result;
  sent : int;
  last_frame : int;
  unsubscribed : string list;
}
[@@deriving test_matcher]

type daemon = {
  mutable seq : int;
  mutable batches : int;
  mutable released : string list;
}

(* The next [n] frames, up to the first on which [pred] holds. *)
let rec frames daemon n pred =
  if n = 0 then None
  else (
    daemon.seq <- daemon.seq + 1;
    let m = frame daemon.seq in
    if pred m then Some m else frames daemon (n - 1) pred)

let batch_done daemon : Wire.batch_done =
  { batch_id = "b"; t_ms = (frame daemon.seq).t_ms; seq = daemon.seq }

let run_batch daemon stop =
  daemon.batches <- daemon.batches + 1;
  match frames daemon batch_frames stop with
  | Some m -> Effects.Stopped m
  | None -> Effects.Finished (batch_done daemon)

let wait_for daemon pred timeout_ms =
  match frames daemon (timeout_ms / frame_ms) pred with
  | Some m -> Effects.Holds m
  | None -> Effects.Timeout

let ids_of probes = List.map (fun (p : Wire.probe_spec) -> p.id) probes

let reply (type a) daemon (eff : a Effect.t) : (unit -> a) option =
  match eff with
  | Effects.Read -> Some (fun () -> Some (frame daemon.seq))
  | Effects.Now -> Some (fun () -> (frame daemon.seq).t_ms)
  | Effects.Submit _ ->
      Some
        (fun () ->
          ignore (run_batch daemon (Fun.const false) : Effects.raced);
          batch_done daemon)
  | Effects.Race (_, stop) -> Some (fun () -> run_batch daemon stop)
  | Effects.Await (pred, timeout_ms) ->
      Some (fun () -> wait_for daemon pred timeout_ms)
  | Effects.Subscribe probes -> Some (fun () -> ids_of probes)
  | Effects.Unsubscribe ids ->
      Some
        (fun () ->
          daemon.released <- ids @ daemon.released;
          ids)
  | _ -> None

(* As the session does, a reply that raises raises in the program. *)
let resume reply k =
  match reply () with
  | v -> Effect.Deep.continue k v
  | exception e -> Effect.Deep.discontinue k e

let stopping reason f =
  let daemon = { seq = 0; batches = 0; released = [] } in
  let result =
    Effect.Deep.match_with
      (fun () -> Effects.stop_when reason f)
      ()
      {
        retc = Result.ok;
        exnc =
          (function
          | Effects.Stop_requested reason -> Error reason
          | e -> raise e);
        effc =
          (fun (type a) (eff : a Effect.t) ->
            Option.map
              (fun reply (k : (a, _) Effect.Deep.continuation) ->
                resume reply k)
              (reply daemon eff));
      }
  in
  {
    result;
    sent = daemon.batches;
    last_frame = daemon.seq;
    unsubscribed = daemon.released;
  }

(* The reason, from frame [n] on or on frame [n] alone. *)
let from n (m : Wire.frame) = if m.seq >= n then Some "seen" else None
let only n (m : Wire.frame) = if m.seq = n then Some "seen" else None
let never = Fun.const None
let submit () = ignore (Effects.submit [] : Wire.batch_done)

let await () =
  ignore (Effects.await ~timeout_ms:1_000 (Fun.const false) : Effects.awaited)

let race () = ignore (Effects.race [] ~stop:(Fun.const false) : Effects.raced)

let rec submit_forever () =
  submit ();
  submit_forever ()

(* A program that takes the stop for a failure of its own and goes on. *)
let swallowing () =
  (try await () with Effects.Stop_requested _ -> ());
  submit ()

let probe_spec =
  Wire.color_stats_probe ~id:"p"
    ~box:{ x = 0.; y = 0.; w = 1.; h = 1. }
    ~delivery:Latest

let holding_a_probe () = Effects.with_probes [ probe_spec ] await

(* Its own time limit is up at frame 6, after two batches. *)
let time_limited () =
  match Effects.within_time ~limit_ms:600 submit_forever with
  | Some returned -> returned
  | None -> Cut

(* A wait whose reader raises, which the program catches and goes on from. *)
let catching_a_raise () =
  (try
     ignore
       (Effects.await ~timeout_ms:1_000 (fun _ -> raise Reader_broke)
         : Effects.awaited)
   with Reader_broke -> ());
  submit ()

let is_int = equal_to ~printer:string_of_int
let is_ids = equal_to ~printer:(String.concat ",")
let is_seen = is_error_and_holds (equal_to ~printer:Fun.id "seen")
let show_returned = function Done -> "done" | Cut -> "cut"
let returns v = is_ok_and_holds (equal_to ~printer:show_returned v)

let ends ?(unsubscribed = []) result ~sent ~last_frame =
  match_ended ~result ~sent:(is_int sent) ~last_frame:(is_int last_frame)
    ~unsubscribed:(is_ids unsubscribed)

let case name reason f expected =
  name >:: fun _ -> assert_that (stopping reason f) expected

let finishing f () =
  f ();
  Done

let () =
  run_test_tt_main
    ("stop_when"
    >::: [
           case "no reason: the result" never (finishing submit)
             (ends (returns Done) ~sent:1 ~last_frame:3);
           case "an await ends at the frame" (from 4) (finishing await)
             (ends is_seen ~sent:0 ~last_frame:4);
           case "a race ends at the frame" (from 2) (finishing race)
             (ends is_seen ~sent:1 ~last_frame:2);
           case "a batch runs out, the next is not sent" (from 4) submit_forever
             (ends is_seen ~sent:2 ~last_frame:6);
           case "a reason seen before the first wait: nothing sent" (from 0)
             (finishing submit)
             (ends is_seen ~sent:0 ~last_frame:0);
           case "a stop caught inside: the next wait stops too" (only 4)
             (finishing swallowing)
             (ends is_seen ~sent:0 ~last_frame:4);
           case "a nested within_time does not take the stop for its limit"
             (from 1) time_limited
             (ends is_seen ~sent:1 ~last_frame:3);
           case "a nested within_time still cuts at its own limit" never
             time_limited
             (ends (returns Cut) ~sent:2 ~last_frame:6);
           case "a nested with_probes unsubscribes on the stop" (from 4)
             (finishing holding_a_probe)
             (ends is_seen ~sent:0 ~last_frame:4 ~unsubscribed:[ "p" ]);
           case "a raise inside a watched wait reaches the program" never
             (finishing catching_a_raise)
             (ends (returns Done) ~sent:1 ~last_frame:4);
         ])
