(* Where this differs from the fork: English only (the English final text's
   frames, and the other languages' extra A before the timed one left out), as
   GamePilot reads only the English Trainer Card. The frame is the Switch's
   ({!Rng_timings.switch}), the same as the fork's. *)

let min_target_advances = 2275
let max_target_advances = 99999
let default_target_advances = 3001
let min_candidates = 1
let max_candidates = 11
let default_candidates = 5
let final_text_frames = 249
let fixed_advances_offset = 7
let name_screen_fixed_ms = 13700

(* Advances pass 2 by 2 in the intro, as in the overworld. *)
let advances_per_step = 2
let high_half_shift = 16

let check_target t =
  if t mod advances_per_step = 0 then
    Error (Printf.sprintf "target_advances %d is even; it must be odd" t)
  else if t < min_target_advances || t > max_target_advances then
    Error
      (Printf.sprintf "target_advances %d is not %d..%d" t min_target_advances
         max_target_advances)
  else Ok ()

let sid_delay_ms ~target_advances =
  let advances =
    target_advances
    - (advances_per_step * final_text_frames)
    + fixed_advances_offset
  in
  int_of_float
    (float_of_int advances *. Rng_timings.switch.frame_duration_ms
    /. float_of_int advances_per_step)

let timed_wait_ms ~target_advances =
  max 0 (sid_delay_ms ~target_advances - name_screen_fixed_ms)

type candidate = { advance : int; sid : int }

let candidates ~tid ~target_advances ~count =
  let start = -count / advances_per_step in
  List.init count (fun i ->
      let advance = target_advances + (advances_per_step * (start + i)) in
      let state = Rng_state.of_seed ~seed:tid ~advance Method1 in
      { advance; sid = state.s0 lsr high_half_shift })

let describe c = Printf.sprintf "%d Advances: %d" c.advance c.sid
