(* What a barrage's turn to a heading sends over the wire: Sv_walk.Camera_turn
   run against a simulated camera, from a given heading. A plan heading only
   reaches the console this way, as the target of the closed-loop turn, so two
   headings that send the same commands from the same start are the same turn.
   The camera turns in proportion to the right stick's tilt at the console's
   measured rate (a 0.117 tilt for 64 ms turned about 1 degree, 2026-12-11, as
   test_camera_turn.ml), and its N reads exactly. *)

module CT = Sv_walk.Camera_turn

let full_turn = 2. *. Float.pi
let degrees_per_turn = 360.
let floor_tilt = 0.117
let floor_push_ms = 64.

let north_angle heading =
  let n = Float.rem (degrees_per_turn -. heading) degrees_per_turn in
  let n = if n < 0. then n +. degrees_per_turn else n in
  n /. degrees_per_turn *. full_turn

let wrap a =
  let a = Float.rem a full_turn in
  if a < 0. then a +. full_turn else a

let radians_turned ~tilt ~hold_ms =
  Float.abs tilt /. floor_tilt /. floor_push_ms *. float_of_int hold_ms
  /. degrees_per_turn *. full_turn

(* The commands the turn sends, in order, and the heading the camera ends at. *)
let commands ~from heading =
  let angle = ref (north_angle from) in
  let sent = ref [] in
  let turn = function
    | Wire.Press { right_stick = Some s; hold_ms; _ } ->
        let x, _ = (s :> float * float) in
        let d = radians_turned ~tilt:x ~hold_ms in
        angle := wrap (if x < 0. then !angle +. d else !angle -. d)
    | Wire.Press _ | Wire.Wait _ -> ()
  in
  let submit =
    List.iter (fun c ->
        sent := c :: !sent;
        turn c)
  in
  let steps : CT.game_steps =
    {
      read_north = (fun () -> Some !angle);
      read_north_by_map = (fun () -> None);
      submit;
      unlock_minimap = (fun () -> Ok ());
      minimap_unlocked = (fun () -> false);
      record_minimap_unlocked = ignore;
      log = ignore;
    }
  in
  ignore (CT.face steps ~heading_deg:heading);
  (List.rev !sent, CT.heading_of_north_angle !angle)
