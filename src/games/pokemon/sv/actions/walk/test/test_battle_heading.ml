(* Sv_walk.Battle_heading against a fake camera over a textured panorama: the
   far band is the panorama's 160 columns at the camera's yaw, so the reader's
   match sees the turns the fake makes. *)

open OUnit2
open Matchers
open Sv_walk
module Far_band = Sv_readers.Far_band

let panorama_w = 480

(* A fixed texture: smooth bumps across and down, never flat. *)
let texel x y =
  let fx = float_of_int x and fy = float_of_int y in
  let v =
    128.
    +. (50. *. Float.sin (fx /. 7.))
    +. (35. *. Float.cos ((fx /. 17.) +. (fy /. 5.)))
    +. (20. *. Float.sin (fx *. fy /. 300.))
  in
  Char.chr (max 0 (min 255 (int_of_float v)))

(* Band pixels a yaw of [deg] right moves the scene left. *)
let px_of_yaw deg =
  Sv_readers.Yaw_compass.default_config.focal_px /. 12.
  *. Float.tan (deg *. Float.pi /. 180.)

let view yaw_deg =
  let left = (panorama_w - Far_band.width) / 2 in
  let off = left + int_of_float (Float.round (px_of_yaw yaw_deg)) in
  {
    Sv_readers.Gray_pgm.width = Far_band.width;
    height = Far_band.height;
    pixels =
      String.init (Far_band.width * Far_band.height) (fun i ->
          texel (off + (i mod Far_band.width)) (i / Far_band.width));
  }

type fake = { mutable yaw : float; mutable taps : int }

(* The fake camera turns 0.085 degrees a ms of full tilt, a little under the
   rate's own measure; [turns] false is a camera the stick does not move. *)
let fake_game_steps ?(turns = true) ?(kept = Some (view 0.)) ?read cam :
    Battle_heading.game_steps =
  {
    kept_view = (fun () -> kept);
    read_view =
      (fun () ->
        match read with Some r -> Some r | None -> Some (view cam.yaw));
    turn =
      (fun ~x ~hold_ms ->
        cam.taps <- cam.taps + 1;
        if turns then cam.yaw <- cam.yaw +. (x *. float_of_int hold_ms *. 0.085));
    log = ignore;
  }

let rate = Sv_rules.camera_tap_rate

let test_turned_back _ =
  let cam = { yaw = 20.; taps = 0 } in
  assert_that
    (Battle_heading.face_kept_view (fake_game_steps cam) rate In_battle_menu)
    (is_ok_and_holds
       (matching ~msg:"yaw left"
          (fun y -> Some (Float.abs y))
          (le (module Float_ord) Battle_heading.tolerance_deg)));
  assert_that cam.taps (is_between (module Int_ord) ~low:1 ~high:3)

let test_left_turn_back _ =
  let cam = { yaw = -12.; taps = 0 } in
  assert_that
    (Battle_heading.face_kept_view (fake_game_steps cam) rate After_flee)
    is_ok;
  assert_that cam.yaw (is_between (module Float_ord) ~low:(-3.) ~high:3.)

let test_already_there _ =
  let cam = { yaw = 1.; taps = 0 } in
  assert_that
    (Battle_heading.face_kept_view (fake_game_steps cam) rate In_battle_menu)
    is_ok;
  assert_that cam.taps (equal_to ~printer:string_of_int 0)

let test_no_kept_view _ =
  let cam = { yaw = 20.; taps = 0 } in
  assert_that
    (Battle_heading.face_kept_view
       (fake_game_steps ~kept:None cam)
       rate In_battle_menu)
    (is_error_and_holds
       (equal_to ~printer:Battle_heading.error_text Battle_heading.No_kept_view))

let test_camera_still _ =
  let cam = { yaw = 20.; taps = 0 } in
  assert_that
    (Battle_heading.face_kept_view
       (fake_game_steps ~turns:false cam)
       rate In_battle_menu)
    (is_error_and_holds
       (matching ~msg:"still"
          (function Battle_heading.Camera_still y -> Some y | _ -> None)
          (float_equal ~epsilon:1. 20.)));
  assert_that cam.taps (equal_to ~printer:string_of_int 1)

let test_unread _ =
  let flat =
    {
      Sv_readers.Gray_pgm.width = Far_band.width;
      height = Far_band.height;
      pixels = String.make (Far_band.width * Far_band.height) '\x80';
    }
  in
  let cam = { yaw = 20.; taps = 0 } in
  assert_that
    (Battle_heading.face_kept_view
       (fake_game_steps ~read:flat cam)
       rate In_battle_menu)
    (is_error_and_holds
       (equal_to ~printer:Battle_heading.error_text
          (Battle_heading.View_unread 0)))

let empty_walk_steps ~submit ~race_meadow : Walk_and_talk_steps.game_steps =
  let level_up =
    Sv_actions.Battle_level_up_steps.make
      ~read_screen:(fun () ->
        {
          scene = Not_shown;
          dialog = No_dialog;
          yes_no = false;
          choice = Not_shown;
          forget_cursor = None;
        })
      ~submit
      ~now:(fun () -> 0.)
      ~log:ignore
  in
  {
    read_screen =
      (fun () -> { Walk_and_talk_steps.nothing with overworld = true });
    read_position = (fun ~map:_ ~last:_ -> Ok None);
    read_map_position = (fun ~map:_ ~around:_ -> None);
    read_north_by_map = (fun () -> None);
    read_battle_slot = (fun () -> None);
    read_move_slot = (fun () -> None);
    read_next_pokemon_prompt = (fun () -> None);
    level_up;
    read_pokecenter_icons = (fun () -> []);
    read_fast_travel_icons = (fun () -> []);
    read_map_window = (fun () -> None);
    read_ride = (fun () -> None);
    read_orthworm = (fun () -> false);
    read_gym_icon = (fun () -> None);
    read_objective_marker = (fun () -> None);
    read_wild_ball = (fun () -> false);
    read_talk_menu = (fun () -> false);
    move_to_lead_card = (fun () -> Ok ());
    read_lead_fainted = (fun () -> Some false);
    last_flee = (fun () -> None);
    record_flee = ignore;
    minimap_unlocked = (fun () -> false);
    record_minimap_unlocked = ignore;
    submit;
    queue = submit;
    wait_until = ignore;
    race = (fun _ ~stop:_ -> false);
    race_battle = (fun _ ~stop:_ -> false);
    race_meadow;
    race_corridor = (fun _ ~stop:_ -> false);
    on_land = (fun ~map:_ _ -> None);
    now = (fun () -> 1000.);
    log = ignore;
  }

let test_dodge_sticks_steps_stalled _ =
  let race_meadow ?started ?corridor:_ ?corridor_state:_ ?stalled ?far_band
      ~ground:_ _ ~stop:_ =
    Option.iter (fun f -> f 0.) started;
    Option.iter (fun r -> r := Some (view 0.)) far_band;
    Option.iter (fun r -> r := Some 1900) stalled;
    true
  in
  let ws = empty_walk_steps ~submit:ignore ~race_meadow in
  let ds =
    Walk_and_talk_steps.dodge_sticks_steps ws ~name:"az" ~by:On_foot ~until:None
      ~wild:Flee_and_go ()
  in
  let stop = ds.race [] ~started:ignore ~turn:(fun ~t_ms:_ _ -> false) in
  assert_that stop
    (is_some_and
       (matching ~msg:"stalled"
          (function Dodge_sticks.Stalled ms -> Some ms | _ -> None)
          (equal_to ~printer:string_of_int 1900)))

let () =
  run_test_tt_main
    ("battle_heading"
    >::: [
           "turned back" >:: test_turned_back;
           "left turn back" >:: test_left_turn_back;
           "already there" >:: test_already_there;
           "no kept view" >:: test_no_kept_view;
           "camera still" >:: test_camera_still;
           "unread" >:: test_unread;
           "dodge_sticks_steps stalled" >:: test_dodge_sticks_steps_stalled;
         ])
