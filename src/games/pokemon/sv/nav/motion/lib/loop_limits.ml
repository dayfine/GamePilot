type t = {
  turn_ahead_s : float;
  ahead_ms : float;
  latest_ms : float;
  taken_by_ms : float;
  oldest_ms : float;
  oldest_taken_ms : float;
  on_one_picture_ms : float;
  runs_out_ms : float;
}

let ms_per_s = 1000.

(* A picture comes in this time, a slow one too. *)
let next_picture_ms = 80.
let ahead_ms = 350.
let latest_ms = 300.

(* What is left of the sticks when a way begins as late as it may. *)
let spare_ms = 190.

let of_delays (delays : Loop_delays.t) =
  let swap_ms = float_of_int delays.swap_ms in
  {
    turn_ahead_s = (swap_ms +. next_picture_ms) /. ms_per_s;
    ahead_ms;
    latest_ms;
    taken_by_ms = 350.;
    oldest_ms = 3_000.;
    oldest_taken_ms = 3_500.;
    on_one_picture_ms = 4_000.;
    runs_out_ms = ahead_ms +. latest_ms +. swap_ms +. spare_ms;
  }
