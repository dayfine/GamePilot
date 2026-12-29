(* Game_screen's live steps, on frames that arrive late: the screen of a frame
   is its number, and the daemon's clock is the latest frame's or input's end. *)

open OUnit2
open Matchers
module Game_screen = Octopath0_actions.Game_screen

let frame t_ms : Effects.measurements =
  { seq = int_of_float t_ms; t_ms; probes = [] }

type console = { mutable clock : float; late : Effects.measurements list }

(* An input ends 1000 ms on, while the frames [late] are still to arrive. *)
let input console =
  console.clock <- console.clock +. 1000.;
  { Wire.batch_id = "b"; seq = 0; t_ms = console.clock }

let await console holds =
  match List.find_opt holds console.late with
  | Some m ->
      console.clock <- Float.max console.clock m.t_ms;
      Effects.Holds m
  | None -> Effects.Timeout

let play console body =
  let open Effect.Deep in
  try_with body ()
    {
      effc =
        (fun (type a) (eff : a Effect.t) ->
          let answer (v : unit -> a) =
            Some (fun (k : (a, _) continuation) -> continue k (v ()))
          in
          match eff with
          | Effects.Await (holds, _) -> answer (fun () -> await console holds)
          | Effects.Submit _ -> answer (fun () -> input console)
          | Effects.Now -> answer (fun () -> console.clock)
          | _ -> None);
    }

let steps =
  Game_screen.live_game_steps ~log:ignore (fun (m : Effects.measurements) ->
      m.seq)

let shown = equal_to ~printer:[%show: int option]

(* What shows on [late] frames, first for a clock at 500 and then after B. *)
let test_passes_over_frames_before_the_press _ =
  let console =
    { clock = 500.; late = [ frame 500.; frame 900.; frame 1600. ] }
  in
  let before, after =
    play console (fun () ->
        let before = Game_screen.now steps in
        steps.press Wire.B;
        (before, Game_screen.now steps))
  in
  assert_that before (shown (Some 500));
  assert_that after (shown (Some 1600))

let test_only_old_frames_time_out _ =
  let console = { clock = 500.; late = [ frame 900. ] } in
  let after =
    play console (fun () ->
        steps.press Wire.B;
        Game_screen.now steps)
  in
  assert_that after (shown None)

let () =
  run_test_tt_main
    ("game_screen"
    >::: [
           "passes over frames taken before a press"
           >:: test_passes_over_frames_before_the_press;
           "only old frames: nothing shows" >:: test_only_old_frames_time_out;
         ])
