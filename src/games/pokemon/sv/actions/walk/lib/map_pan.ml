module Route = Sv_rules.Fly_route
module Map_shift = Sv_readers.Map_shift

type game_steps = {
  read_window : unit -> Sv_readers.Gray_pgm.t option;
  press : Route.pulse -> release_ms:int -> unit;
  log : string -> unit;
}

type offset = { east : float; north : float }

type limits = {
  step_east_px : float;
  step_north_px : float;
  arrive_px : float;
  steps : int;
  settle_ms : int;
  between_ms : int;
  last_ms : int;
  px_per_ms : float;
  quantum_px : float;
}

let limits =
  {
    step_east_px = 120.;
    step_north_px = 80.;
    arrive_px = 10.;
    steps = 30;
    settle_ms = 500;
    between_ms = 250;
    last_ms = 800;
    px_per_ms = 0.30;
    quantum_px = 10.;
  }

let press_route steps pulses =
  let last = List.length pulses - 1 in
  List.iteri
    (fun i pulse ->
      let release_ms = if i = last then limits.last_ms else limits.between_ms in
      steps.press pulse ~release_ms)
    pulses

let distance o = Float.hypot o.east o.north
let clip cap v = Float.max (-.cap) (Float.min cap v)

let step left =
  let east_steps = Float.abs left.east /. limits.step_east_px
  and north_steps = Float.abs left.north /. limits.step_north_px in
  if east_steps >= north_steps then
    { east = clip limits.step_east_px left.east; north = 0. }
  else { east = 0.; north = clip limits.step_north_px left.north }

(* A step's pulse: its length rounded to whole quanta, one at least, held for
   that at the cursor's speed. *)
let pulse_of pressed : Route.pulse =
  let px = if pressed.east <> 0. then pressed.east else pressed.north in
  let quanta = Float.max 1. (Float.round (Float.abs px /. limits.quantum_px)) in
  let hold = quanta *. limits.quantum_px /. limits.px_per_ms in
  let sign = Float.copy_sign 1. px in
  let stick = if pressed.east <> 0. then (sign, 0.) else (0., sign) in
  { stick; hold_ms = int_of_float (Float.round hold) }

let say steps text = steps.log ("SV fly: " ^ text)

(* The cursor's move between two windows; [None] when either is missing or
   the match is refused. *)
let offset_of (s : Map_shift.shift) = { east = s.east; north = s.north }

let measured ~before ~after (pressed : offset) =
  match (before, after) with
  | Some before, Some after ->
      let expected = (pressed.east, pressed.north) in
      Option.map offset_of (Map_shift.measure ~expected ~before ~after)
  | _ -> None

let moved_text moved ~how left =
  Printf.sprintf
    "moved %.0f px east, %.0f px north (%s); %.0f px east, %.0f px north left."
    moved.east moved.north how left.east left.north

(* A window read again once when it does not read: a pulse with no window
   leaves the next unmeasured too. *)
let read_window steps =
  match steps.read_window () with
  | Some w -> Some w
  | None -> steps.read_window ()

let rec go steps ~before left taken =
  if distance left <= limits.arrive_px then (
    say steps
      (Printf.sprintf "the cursor is %.0f px from the place after %d pulses."
         (distance left) taken);
    left)
  else if taken >= limits.steps then (
    say steps
      (Printf.sprintf "still %.0f px from the place after %d pulses."
         (distance left) taken);
    left)
  else pulse steps ~before left taken

and pulse steps ~before left taken =
  let pressed = step left in
  steps.press (pulse_of pressed) ~release_ms:limits.settle_ms;
  let after = read_window steps in
  let moved, how =
    match measured ~before ~after pressed with
    | Some m -> (m, "measured")
    | None -> (pressed, "not measured: taken as pressed")
  in
  let left =
    { east = left.east -. moved.east; north = left.north -. moved.north }
  in
  say steps (moved_text moved ~how left);
  go steps ~before:after left (taken + 1)

let run steps ~start ~east_px ~north_px =
  go steps ~before:(Some start) { east = east_px; north = north_px } 0

let move steps (route : Route.t) =
  match steps.read_window () with
  | None ->
      say steps "no map window read: the route's pulses, unmeasured.";
      press_route steps route.pulses
  | Some start ->
      let left =
        run steps ~start ~east_px:route.east_px ~north_px:route.north_px
      in
      ignore (left : offset)
