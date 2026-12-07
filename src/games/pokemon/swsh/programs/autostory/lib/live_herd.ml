module Herd = Swsh_actions.Wooloo_herd
module Monitor = Swsh_actions.Walk_monitor
module Flock = Swsh_readers.Wooloo_flock
module Mat = Swsh_readers.Wooloo_mat
module Bales = Swsh_readers.Hay_bales
module Push = Swsh_actions.Wooloo_push
module Board = Swsh_readers.Wooloo_board

let not_field : Herd.look =
  {
    on_field = false;
    wool = [];
    landed = 0;
    player = None;
    pen = Swsh_actions.Wooloo_pen_end.nothing;
    mat_behind = false;
  }

let player m = Option.map (fun (x, y) -> Push.{ x; y }) (Flock.player m)

(* Seen from the player's row: wool lands on the pen's own mat, north of the
   player; the last pen's mat, south of it, is the pen's south edge. *)
let look_at m : Herd.look =
  let player = player m in
  let player_y = (Option.value player ~default:Push.usual_player).y in
  let mats = Mat.read m in
  let at_mat, in_pen =
    List.partition (Mat.beyond (Mat.north_of ~player_y mats)) (Flock.wool m)
  in
  {
    on_field = Live_walk_screen.classify_walk m = Overworld;
    wool = in_pen;
    landed = List.length at_mat;
    player;
    pen =
      {
        bales = Bales.in_view m;
        bales_far = Bales.far_in_view m;
        falling = Bales.falling m;
        mat_near = Mat.beside_or_ahead ~player_y mats;
      };
    mat_behind = Mat.south_of ~player_y mats <> [];
  }

let look () =
  Option.fold ~none:not_field ~some:look_at (Switch.Fresh_frame.read ())

let wait wait_ms = ignore (Effects.submit [ Wire.Wait { wait_ms } ])

(* The walk's stall check: a hold that stops moving ends early as stalled, and
   the time it moved is the monitor's forward progress. *)
let race_held cmd ~heading_deg ~hold_ms : Herd.held =
  let monitor =
    Monitor.create ~config:Monitor.default_config ~stall_check:true
      ~detect_wall_slide:false ~leg_index:0 ~heading_deg
  in
  let stalled = ref false in
  let stop frame =
    let stop = Monitor.step monitor frame in
    if stop then stalled := true;
    stop
  in
  ignore (Live_walk_screen.race_one cmd ~stop ~until_screen:true);
  let moved_ms =
    Option.fold ~none:(float_of_int hold_ms) ~some:float_of_int
      (Monitor.progress_ms monitor)
  in
  { moved_ms; stalled = !stalled }

let hold ~heading_deg ~hold_ms =
  match
    Switch.Stick_tilt.tilt ~degrees:heading_deg ~duration_ms:hold_ms
      ~release_ms:0 ()
  with
  | Error detail -> Error (Engine_run.Failure.cause "herd_stick" detail)
  | Ok cmd -> Ok (race_held cmd ~heading_deg ~hold_ms)

(* What a walk does about a battle: mash through it, fighting a trainer, for
   at most the story's mash time. *)
let clear_timeout_ms = 300_000

let clear_screen mash_steps () =
  Mash_control.mash_until_overworld ~flee:true mash_steps ~b_after_a:false
    ~timeout_ms:clear_timeout_ms

(* The board's grey pixels are read over the candidates of the latest frame,
   from the first frame that carries them: the player stands still between a
   look and its hold, so the board is where the candidates found it. *)
let board_wait_ms = 500

let read_board ~picture () =
  let with_pixels m = Effects.probe m (Board.gray_id 0) <> None in
  let read cs =
    Effects.with_probes (Board.gray_probes ~picture cs) (fun () ->
        match Effects.await ~timeout_ms:board_wait_ms with_pixels with
        | Holds m -> Board.read m cs
        | Timeout -> None)
  in
  match Option.map Board.candidates (Switch.Fresh_frame.read ()) with
  | Some (_ :: _ as cs) -> read cs
  | _ -> None

let run ~picture ~log ~mash_steps herd =
  let clear_screen = clear_screen mash_steps in
  let steps : Herd.game_steps =
    {
      look;
      hold;
      wait;
      clear_screen;
      now = Effects.now;
      log;
      read_board = read_board ~picture;
    }
  in
  Effects.with_probes
    (Flock.probes ~picture @ Mat.probes ~picture @ Bales.probes ~picture
   @ Board.probes ~picture)
    (fun () -> Result.map ignore (Herd.run steps herd))
