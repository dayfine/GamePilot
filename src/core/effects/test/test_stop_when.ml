(* Effects.stop_when over a fake daemon that shows frame 1, 2, 3... one per
   100 ms of a wait: a reason seen in a frame ends an await or a race there, a
   batch already sent runs out, and nothing is sent after it. *)

open OUnit2
open Matchers

let frame seq : Wire.frame =
  { seq; t_ms = float_of_int (100 * seq); probes = [] }

(* What [f] returned or the reason it stopped for, the batches sent, and the
   last frame shown. A batch lasts 3 frames. *)
let fake_daemon f =
  let seq = ref 0 and sent = ref 0 in
  let batch_frames = 3 in
  let rec frames n pred =
    if n = 0 then None
    else (
      incr seq;
      if pred (frame !seq) then Some (frame !seq) else frames (n - 1) pred)
  in
  let done_ () : Wire.batch_done =
    { batch_id = "b"; t_ms = float_of_int (100 * !seq); seq = !seq }
  in
  let race stop =
    incr sent;
    match frames batch_frames stop with
    | Some m -> Effects.Stopped m
    | None -> Effects.Finished (done_ ())
  in
  let answer (type a) (eff : a Effect.t) : (unit -> a) option =
    match eff with
    | Effects.Read -> Some (fun () -> Some (frame !seq))
    | Effects.Submit _ ->
        Some
          (fun () ->
            ignore (race (Fun.const false) : Effects.raced);
            done_ ())
    | Effects.Race (_, stop) -> Some (fun () -> race stop)
    | Effects.Await (pred, timeout_ms) ->
        Some
          (fun () ->
            match frames (timeout_ms / 100) pred with
            | Some m -> Effects.Holds m
            | None -> Effects.Timeout)
    | _ -> None
  in
  let result =
    Effect.Deep.match_with f ()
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
                Effect.Deep.continue k (reply ()))
              (answer eff));
      }
  in
  (result, !sent, !seq)

(* The reason, from frame [n] on or on frame [n] alone. *)
let from n (m : Wire.frame) = if m.seq >= n then Some "seen" else None
let only n (m : Wire.frame) = if m.seq = n then Some "seen" else None
let submit () = ignore (Effects.submit [] : Wire.batch_done)

let await () =
  ignore (Effects.await ~timeout_ms:1_000 (Fun.const false) : Effects.awaited)

let race () = ignore (Effects.race [] ~stop:(Fun.const false) : Effects.raced)
let stopping reason f = fake_daemon (fun () -> Effects.stop_when reason f)

let rec forever f =
  f ();
  forever f

(* A program that takes the stop for a failure of its own and goes on. *)
let swallowing () =
  (try await () with Effects.Stop_requested _ -> ());
  submit ()

let ended (result, sent, seq) =
  Printf.sprintf "%s, %d sent, frame %d"
    (match result with Ok () -> "done" | Error reason -> "stopped: " ^ reason)
    sent seq

let case name actual expected =
  name >:: fun _ ->
  assert_that (ended (actual ())) (equal_to ~printer:Fun.id expected)

let () =
  run_test_tt_main
    ("stop_when"
    >::: [
           case "no reason: the result"
             (fun () -> stopping (Fun.const None) submit)
             "done, 1 sent, frame 3";
           case "an await ends at the frame"
             (fun () -> stopping (from 4) await)
             "stopped: seen, 0 sent, frame 4";
           case "a race ends at the frame"
             (fun () -> stopping (from 2) race)
             "stopped: seen, 1 sent, frame 2";
           case "a batch runs out, the next is not sent"
             (fun () -> stopping (from 4) (fun () -> forever submit))
             "stopped: seen, 2 sent, frame 6";
           case "a reason seen before the first wait: nothing sent"
             (fun () -> stopping (from 0) submit)
             "stopped: seen, 0 sent, frame 0";
           case "a stop caught inside: the next wait stops too"
             (fun () -> stopping (only 4) swallowing)
             "stopped: seen, 0 sent, frame 4";
         ])
