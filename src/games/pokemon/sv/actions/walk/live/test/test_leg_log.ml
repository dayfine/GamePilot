(* Sv_walk_live.Leg_log on a made-up run: the camera looks along the ground's
   ahead, and each picture says how much of each of the reader's boxes is grass.
   The clock stands at 0: only the walk's first line asks for it. *)

open OUnit2
open Matchers
module Log = Sv_walk_live.Leg_log
module Estimate = Sv_place.Walk_estimate
module Described = Sv_rules.Described_route

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

(* What the stick does from a time on, in ms. *)
type held = Runs of float  (** so far to the right of the camera *) | Stands

let estimate sticks =
  let start =
    Estimate.start Sv_motion.Loop_delays.on_console Sv_motion.Motion.on_foot
      ~tilt:15.
      { x = 0.; y = 0.; heading = 0. }
  in
  let move held : Sv_rules.Walk_args.stick_move =
    let x, y =
      match held with
      | Stands -> (0., 0.)
      | Runs degrees ->
          let angle = degrees *. Float.pi /. 180. in
          (Float.sin angle, Float.cos angle)
    in
    {
      x;
      y;
      right_stick = (0., 0.);
      hold_ms = 60_000;
      jump = false;
      dash = false;
    }
  in
  let send estimate (from_ms, held) =
    Estimate.sent estimate
      { asked_ms = from_ms; from_ms; moves = [ move held ] }
  in
  List.fold_left send start sticks

(* A picture of the overworld; [grass] is the share of it in each of the 20
   boxes across. *)
let frame ~grass t_ms : Effects.measurements =
  let box (p : Wire.probe_spec) fill : Wire.Blob_find.blob =
    {
      filter = 0;
      x = p.box.x *. 1920.;
      y = p.box.y *. 1080.;
      w = p.box.w *. 1920.;
      h = p.box.h *. 1080.;
      fill;
      stray = None;
      score = None;
      overlap = None;
      ground = None;
    }
  in
  let ground i (p : Wire.probe_spec) =
    (p.id, Wire.Find { blobs = [ box p (grass i) ] })
  in
  let ball (p : Wire.probe_spec) =
    (p.id, Wire.Color_count { fraction = 0.2; mean = None })
  in
  {
    seq = int_of_float t_ms;
    t_ms;
    probes =
      List.mapi ground (Sv_readers.Grass_ahead.probes ~picture)
      @ List.map ball (Sv_readers.Overworld.probes ~picture);
  }

let share part _ = part
let all = share 1.
let none = share 0.

let clock_at_0 f =
  let open Effect.Deep in
  try_with f ()
    {
      effc =
        (fun (type a) (e : a Effect.t) ->
          match e with
          | Effects.Now -> Some (fun (k : (a, _) continuation) -> continue k 0.)
          | _ -> None);
    }

let leg name until : Described.leg =
  {
    name;
    note = None;
    headings_deg = [ 0. ];
    keep = None;
    slope = None;
    drop = [];
    confirm = [];
    until;
  }

let last = leg "last" (Until_sight "dialog")

(* What is logged in one race of these pictures, a fifth of a second apart from
   0 on, and in one of the pictures [after] once the walk is over. *)
let lines ?(after = []) ~sticks legs pictures =
  let said = ref [] in
  let log = Log.make ~picture ~log:(fun line -> said := line :: !said) in
  let heard = Log.listener log in
  let race from pictures =
    let saw i grass =
      heard.saw (frame ~grass (from +. (200. *. float_of_int i)))
    in
    List.iteri saw pictures;
    heard.ended ()
  in
  clock_at_0 (fun () ->
      Log.following log legs
        (ref (estimate sticks))
        (fun () -> race 0. pictures));
  race (200. *. float_of_int (List.length pictures)) after;
  List.rev !said

(* The names of the legs begun. *)
let logged ?after ~sticks legs pictures =
  let name line = List.hd (List.rev (String.split_on_char ' ' line)) in
  lines ?after ~sticks legs pictures
  |> List.filter (String.starts_with ~prefix:"leg ")
  |> List.map name

let names expected = elements_are (List.map equal_to expected)
let for_2_s grass = List.init 10 (fun _ -> grass)
let to_bare = leg "first" (Until_ground Bare)

(* 20 degrees to the right is about three quarters across the picture. *)
let test_the_ground_where_the_player_runs _ =
  let over grass =
    logged
      ~sticks:[ (0., Runs 20.) ]
      [ to_bare; last ]
      (for_2_s all @ for_2_s grass)
  in
  assert_that
    (over (fun box -> if box < 12 then 1. else 0.))
    (names [ "first"; "last" ]);
  assert_that
    (over (fun box -> if box >= 12 then 1. else 0.))
    (names [ "first" ])

let test_a_doubtful_share_is_no_ground _ =
  let after_2_s_of first ~until part =
    logged
      ~sticks:[ (0., Runs 0.) ]
      [ leg "first" (Until_ground until); last ]
      (for_2_s first @ for_2_s (share part))
  in
  assert_that (after_2_s_of all ~until:Bare 0.25) (names [ "first"; "last" ]);
  assert_that (after_2_s_of all ~until:Bare 0.35) (names [ "first" ]);
  assert_that (after_2_s_of none ~until:Grass 0.45) (names [ "first" ]);
  assert_that (after_2_s_of none ~until:Grass 0.55) (names [ "first"; "last" ])

let test_the_last_leg_ends_before_the_walk _ =
  assert_that
    (lines ~sticks:[ (0., Runs 0.) ] [ to_bare ] (for_2_s all @ for_2_s none))
    (elements_are
       [
         contains_substring "leg 1 of 1 at ";
         contains_substring "legs: the last ended at ";
         equal_to "legs: the walk ended after the last.";
       ])

let test_the_direction_the_player_runs _ =
  let bend = leg "first" (Until_heading 20.) in
  let then_ held =
    logged
      ~sticks:[ (0., Runs 0.); (2_000., held) ]
      [ bend; last ]
      (for_2_s all @ for_2_s all)
  in
  assert_that (then_ (Runs 20.)) (names [ "first"; "last" ]);
  assert_that (then_ (Runs 0.)) (names [ "first" ])

let test_a_stand_ends_no_leg _ =
  let then_ held =
    logged
      ~sticks:[ (0., Runs 0.); (1_800., held) ]
      [ to_bare; last ]
      (for_2_s all @ for_2_s none)
  in
  assert_that (then_ (Runs 0.)) (names [ "first"; "last" ]);
  assert_that (then_ Stands) (names [ "first" ])

let test_two_legs_in_one_race _ =
  let second = leg "second" (Until_ground Grass) in
  assert_that
    (logged
       ~sticks:[ (0., Runs 0.) ]
       [ to_bare; second; last ]
       (for_2_s all @ for_2_s none @ for_2_s all))
    (names [ "first"; "second"; "last" ])

let test_nothing_after_the_walk _ =
  assert_that
    (logged
       ~sticks:[ (0., Runs 0.) ]
       [ to_bare; last ] (for_2_s all) ~after:(for_2_s none))
    (names [ "first" ])

let () =
  run_test_tt_main
    ("the log of a walk's legs"
    >::: [
           "the ground where the player runs"
           >:: test_the_ground_where_the_player_runs;
           "a doubtful share is no ground"
           >:: test_a_doubtful_share_is_no_ground;
           "the last leg ends before the walk"
           >:: test_the_last_leg_ends_before_the_walk;
           "the direction the player runs"
           >:: test_the_direction_the_player_runs;
           "a stand ends no leg" >:: test_a_stand_ends_no_leg;
           "two legs in one race" >:: test_two_legs_in_one_race;
           "nothing after the walk" >:: test_nothing_after_the_walk;
         ])
