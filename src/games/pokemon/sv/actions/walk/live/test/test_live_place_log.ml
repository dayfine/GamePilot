(* Sv_walk_live.Live_place_log beside Sv_walk_live.Live_dodge_race, on made-up maps.
   Fake: [played] handles [Effects] with a daemon whose clock moves 1 s a race
   and which answers each race with the frames a case gives. As the session
   does, it asks [stop] inside its own handler, so an effect performed there
   fails the test. *)

open OUnit2
open Matchers
module Live = Sv_walk_live.Live_place_log
module Reader = Sv_walk_live.Place_reader
module Files = Sv_walk_live.Point_map_files
module Estimate = Sv_place.Walk_estimate

let delays = Sv_motion.Loop_delays.on_console
let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

(* Maps every run-second ahead, from 0 to 9, all standing at this right. *)
let maps_at right : Files.t =
  let map i : Files.map =
    let name = Printf.sprintf "m%d" i in
    {
      place =
        {
          name;
          stand =
            {
              player = { x = right; y = float_of_int i; heading = 0. };
              tilt = 12.;
            };
        };
      source = "made up";
      points = name;
      descriptors = name;
    }
  in
  { id = "made up"; focal = 0.65625; maps = List.init 10 map }

let flat : Wire.Camera_place.camera =
  { x = 0.; y = 0.; z = 0.; yaw = 0.; tilt = 12. }

(* The player [z] ahead of a map's own. *)
let hit z : Wire.Camera_place.hit option =
  Some
    {
      camera = { flat with z };
      inliers = 100;
      matched = 50;
      rival = 5;
      roll = 0.;
      sd = { flat with tilt = 0. };
    }

(* A frame of [t_ms] whose place was read in the picture [seq], taken then or at
   [taken_ms]. *)
let frame ?taken_ms seq t_ms hits : Effects.measurements =
  let place : Wire.Camera_place.t =
    { seq; t_ms = Option.value taken_ms ~default:t_ms; hits }
  in
  { seq; t_ms; probes = [ ("place", Wire.Camera_place place) ] }

type played = {
  wire : string list;  (** what the daemon was asked, in order *)
  lines : string list;
  every_ms : float option;  (** how often the held probe reads *)
  swapped_unheld : bool;  (** a swap named an id not subscribed *)
}

let maps_of (p : Wire.probe_spec) =
  match p.camera_place with
  | Some params -> " " ^ String.concat "," params.maps
  | None -> ""

let ahead_for_a_second : Sv_rules.Walk_args.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., 0.);
    hold_ms = 1000;
    jump = false;
    dash = false;
  }

(* Each race runs ahead for a second over its frames; the last frame stops it
   when [stops]. From the race [second_walk] on, counted from 0, they are
   another walk's. With [judges] the first walk goes by the places read, and
   looks at the newest at the frames it holds for. *)
let played ?judges ?(stops = false) ?second_walk
    ?(screen = Sv_walk.Walk_and_talk.nothing) files races =
  let clock = ref 0. and held = ref [] and frames = ref races in
  let wire = ref [] and lines = ref [] and swapped_unheld = ref false in
  let every_ms = ref None in
  let ask text = wire := text :: !wire in
  let next_frames () =
    match !frames with
    | [] -> []
    | first :: rest ->
        frames := rest;
        first
  in
  let race_one stop : Effects.raced =
    ask "race";
    clock := !clock +. 1000.;
    match List.find_opt stop (next_frames ()) with
    | Some m -> Stopped m
    | None -> Finished { batch_id = "b"; seq = 1; t_ms = !clock }
  in
  let effc : type a.
      a Effect.t -> ((a, 'b) Effect.Deep.continuation -> 'b) option = function
    | Effects.Now -> Some (fun k -> Effect.Deep.continue k !clock)
    | Effects.Subscribe ps ->
        Some
          (fun k ->
            let ids = List.map (fun (p : Wire.probe_spec) -> p.id) ps in
            List.iter
              (fun (p : Wire.probe_spec) ->
                if p.id = "place" then (
                  every_ms :=
                    Option.map
                      (fun (c : Wire.Camera_place.params) -> c.min_dt_ms)
                      p.camera_place;
                  ask ("hold" ^ maps_of p)))
              ps;
            held := ids @ !held;
            Effect.Deep.continue k ids)
    | Effects.Unsubscribe gone ->
        Some
          (fun k ->
            if List.mem "place" gone then ask "let go";
            held := List.filter (fun id -> not (List.mem id gone)) !held;
            Effect.Deep.continue k gone)
    | Effects.Camera_place.Upload_map { points; _ } ->
        Some (fun k -> Effect.Deep.continue k points)
    | Effects.Camera_place.Swap ps ->
        Some
          (fun k ->
            List.iter
              (fun (p : Wire.probe_spec) ->
                ask ("swap" ^ maps_of p);
                if not (List.mem p.id !held) then swapped_unheld := true)
              ps;
            Effect.Deep.continue k ())
    | Effects.Race (_, stop) ->
        Some (fun k -> Effect.Deep.continue k (race_one stop))
    | _ -> None
  in
  let ahead =
    match Wire.stick 0. 1. with
    | Ok left_stick -> Wire.press ~left_stick ~hold_ms:1000 ~cooldown_ms:0 []
    | Error e -> assert_failure e
  in
  let from : Sv_motion.Goal_walk.pose = { x = 0.; y = 0.; heading = 0. } in
  let new_walk () =
    ref
      (Estimate.start delays Sv_motion.Motion.on_foot ~tilt:Estimate.usual_tilt
         from)
  in
  let first = new_walk () and second = new_walk () in
  let started estimate t_ms =
    estimate :=
      Estimate.sent !estimate
        { asked_ms = t_ms; from_ms = t_ms; moves = [ ahead_for_a_second ] }
  in
  let stopped_ms = ref None in
  let look reader estimate (m : Effects.measurements) judges =
    match Reader.newest_place reader m with
    | Some picture when judges m ->
        estimate := fst (Estimate.look !estimate picture)
    | Some _ | None -> ()
  in
  let stop reader estimate (frame : Sv_walk.Walk_and_talk_steps.raced_frame) _ =
    Option.iter
      (fun reader -> Option.iter (look reader estimate frame.measured) judges)
      reader;
    if stops then stopped_ms := Some frame.measured.t_ms;
    stops
  in
  let race reader listeners i _ =
    let later = Option.fold second_walk ~none:false ~some:(fun n -> i >= n) in
    let estimate = if later then second else first in
    ignore
      (Sv_walk_live.Live_dodge_race.race ~listeners ~picture
         ~screen_of:(fun _ -> screen)
         ~floor:(ref Sv_walk_live.Settled_floor.start)
         [ ahead ]
         ~walk:{ estimate; course = (fun ~t_ms:_ -> None); downhill = false }
         ~probes:[] ~started:(started estimate) ~stop:(stop reader estimate)
         ~keep:None
        : bool);
    (* As the walk does, after the race. *)
    Option.iter
      (fun at_ms -> estimate := Estimate.let_go !estimate ~at_ms)
      !stopped_ms;
    stopped_ms := None
  in
  let walk () =
    let log line = lines := line :: !lines in
    Reader.holding ~delays ~picture ~log files (fun reader ->
        Live.beside reader ~log (fun listeners ->
            let run () = List.iteri (race reader listeners) races in
            match (reader, judges) with
            | Some reader, Some _ -> Reader.leading reader first run
            | _ -> run ()))
  in
  Effect.Deep.try_with walk () { effc };
  {
    wire = List.rev !wire;
    lines = List.rev !lines;
    every_ms = !every_ms;
    swapped_unheld = !swapped_unheld;
  }

let texts = equal_to ~printer:(String.concat "\n")
let bool_is = equal_to ~printer:string_of_bool

let says text line =
  assert_bool (line ^ "\nlacks " ^ text) (Strings.Contains.substring line text)

let only_line p =
  match p.lines with
  | [ line ] -> line
  | lines -> assert_failure ("not one line:\n" ^ String.concat "\n" lines)

let test_off_sends_only_the_races _ =
  let p = played None [ []; [] ] in
  assert_that p.wire (texts [ "race"; "race" ]);
  assert_that p.lines (texts [])

(* The second race starts at 1 s, the player 0.9 ahead: m0 to m2 are nearest,
   the order changed. The third at 2 s, 1.9 ahead. *)
let test_maps_change_between_races_only _ =
  let p = played (Some (maps_at 0.)) [ []; []; [] ] in
  assert_that p.wire
    (texts
       [
         "hold m0,m1,m2";
         "race";
         "swap m1,m0,m2";
         "race";
         "swap m2,m1,m3";
         "race";
         "let go";
       ]);
  assert_that p.swapped_unheld (bool_is false)

(* Taken at 1000, the sticks' count is 0.9. *)
let test_a_place_is_logged_once _ =
  let seen = frame 9 1000. [ hit 0.8; hit (-0.2); hit (-1.2) ] in
  let p = played (Some (maps_at 0.)) [ [ seen; seen ] ] in
  says "believed right 0.00 ahead 0.80" (only_line p)

(* The dodge's own readers rest on the frame, which has nothing of theirs. *)
let test_a_place_is_logged_between_two_looks _ =
  let screen = { Sv_walk.Walk_and_talk.nothing with overworld = true } in
  let seen = frame 9 1000. [ hit 0.8; hit (-0.2); hit (-1.2) ] in
  let p = played ~screen (Some (maps_at 0.)) [ [ seen ] ] in
  says "believed right 0.00 ahead 0.80" (only_line p)

let test_a_stopped_race_logs_its_place _ =
  let seen = frame 9 900. [ hit 0.6; hit (-0.4); hit (-1.4) ] in
  let p = played ~stops:true (Some (maps_at 0.)) [ [ seen ] ] in
  says "believed right 0.00 ahead 0.60" (only_line p)

let test_no_maps_is_said_once _ =
  let seen seq = frame seq (float_of_int (100 * seq)) [ None; None; None ] in
  let p = played (Some (maps_at 12.6)) [ [ seen 1; seen 2 ]; [ seen 3 ] ] in
  assert_that p.lines (texts [ "place at 100 ms: no maps here" ])

let place_ahead y = [ hit y; hit (y -. 1.); hit (y -. 2.) ]

(* What each line makes of its place, without the figures. *)
let words p =
  List.map
    (fun line ->
      Scanf.sscanf line "place at %_f ms (frame %d): %[a-z ]" (fun seq word ->
          Printf.sprintf "%d %s" seq (String.trim word)))
    p.lines

(* A walk that goes by the places judges the first and the third picture: the
   third is wrong. The log has no other opinion, and none on the second. *)
let test_the_log_says_what_the_walk_made_of_each _ =
  let judges (m : Effects.measurements) = m.seq <> 2 in
  let races =
    [
      [
        frame 1 600. (place_ahead 0.5);
        frame 2 800. (place_ahead 0.7);
        frame 3 1000. (place_ahead 2.4);
      ];
    ]
  in
  assert_that
    (words (played ~judges (Some (maps_at 0.)) races))
    (texts [ "1 believed right"; "2 passed over right"; "3 unexpected right" ]);
  assert_that
    (words (played (Some (maps_at 0.)) races))
    (texts [ "1 believed right"; "2 believed right"; "3 unexpected right" ])

(* The walk looks at it in the next race; then at none. *)
let test_a_place_waits_for_its_verdict _ =
  let seen = frame 1 900. (place_ahead 0.8) in
  let races = [ [ seen ]; [ { seen with seq = 2; t_ms = 1100. } ] ] in
  let lines_when judges = words (played ~judges (Some (maps_at 0.)) races) in
  assert_that
    (lines_when (fun (m : Effects.measurements) -> m.t_ms > 1000.))
    (texts [ "1 believed right" ]);
  assert_that (lines_when (fun _ -> false)) (texts [ "1 passed over right" ])

let test_maps_the_probe_refuses _ =
  let files = { (maps_at 0.) with focal = -1. } in
  let p = played (Some files) [ [] ] in
  assert_that p.wire (texts [ "race" ]);
  says "place: not read, " (only_line p)

(* The maps asked for from the second race on: where the log goes on from. *)
let swaps p = List.filter (String.starts_with ~prefix:"swap") p.wire

let place_at seq t_ms ahead =
  frame seq t_ms [ hit ahead; hit (ahead -. 1.); hit (ahead -. 2.) ]

(* By the sticks alone the second race starts 0.9 ahead, with m0 the second
   nearest. A place 0.4 further on is believed and moves that to 1.3. *)
let test_a_believed_place_moves_the_count _ =
  let p = played (Some (maps_at 0.)) [ [ place_at 9 1000. 1.3 ]; [] ] in
  says "believed right 0.00 ahead 1.30" (only_line p);
  assert_that (swaps p) (texts [ "swap m1,m2,m0" ])

(* Taken at 600 ms, where the count is 0.5: by the second race, at 1 s, the
   player is 0.4 past it. *)
let test_a_place_is_where_its_picture_was_taken _ =
  let seen = frame ~taken_ms:600. 9 1000. [ hit 1.15; hit 0.15; hit (-0.85) ] in
  let p = played (Some (maps_at 0.)) [ [ seen ]; [] ] in
  says "believed right 0.00 ahead 1.15 turn 0.0, 0.65 from" (only_line p);
  assert_that (swaps p) (texts [ "swap m2,m1,m3" ])

(* Three pictures show the player at one place, 1 ahead, though the sticks push.
   The last is read at 4.9 s: held until then, it is 1.1 ahead at 5 s. *)
let test_a_held_player_runs_on_once_that_is_read _ =
  let stands ?taken_ms seq t_ms maps =
    frame ?taken_ms seq t_ms
      (List.map (fun m -> hit (1. -. float_of_int m)) maps)
  in
  let p =
    played
      (Some (maps_at 0.))
      [
        [];
        [ stands 1 2000. [ 1; 0; 2 ] ];
        [ stands 2 3000. [ 2; 1; 3 ] ];
        [];
        [ stands ~taken_ms:4000. 3 4900. [ 4; 3; 5 ] ];
        [];
      ]
  in
  assert_that (List.nth (swaps p) 4) (equal_to ~printer:Fun.id "swap m1,m2,m0")

(* The first walk has the player 1.9 ahead when the second begins. *)
let test_another_walk_goes_on_from_there _ =
  let p = played ~second_walk:2 (Some (maps_at 0.)) [ []; []; []; [] ] in
  assert_that (swaps p)
    (texts [ "swap m1,m0,m2"; "swap m2,m1,m3"; "swap m3,m2,m4" ])

let test_an_unexpected_place_does_not _ =
  let p = played (Some (maps_at 0.)) [ [ place_at 9 1000. 3. ]; [] ] in
  says "unexpected right 0.00 ahead 3.00" (only_line p);
  assert_that (swaps p) (texts [ "swap m1,m0,m2" ])

(* The count is 0.3 behind the first place, and right for the second. *)
let test_places_are_judged_in_their_order _ =
  let p =
    played (Some (maps_at 0.)) [ [ place_at 8 600. 0.8; place_at 9 1000. 1.2 ] ]
  in
  match p.lines with
  | [ first; second ] ->
      says "ahead 0.80 turn 0.0, 0.30 from" first;
      says "ahead 1.20 turn 0.0, 0.00 from" second
  | lines -> assert_failure ("not two lines:\n" ^ String.concat "\n" lines)

(* Let go at 400 ms, the player is 0.3 ahead: m0 stays the nearest. Its picture
   shows no place, so more maps are asked for behind the first three. *)
let test_sticks_let_go_early_stop_the_count _ =
  let p = played ~stops:true (Some (maps_at 0.)) [ [ frame 9 400. [] ]; [] ] in
  assert_that (swaps p) (texts [ "swap m0,m1,m2,m3,m4,m5" ])

(* The battle's menu, its first row lit. *)
let battle t_ms : Effects.measurements =
  let row slot : Wire.probe_result =
    let mean : Wire.rgb =
      if slot = 0 then { r = 252.; g = 211.; b = 4. }
      else { r = 41.; g = 63.; b = 82. }
    in
    Color_stats { mean; stddev = { r = 1.6; g = 1.9; b = 1.7 } }
  in
  let menu slot = (Sv_readers.Battle_menu.row_id slot, row slot) in
  { seq = 9; t_ms; probes = List.init 4 menu }

(* The battle opens 4.9 ahead, and a flee lands 3.3 behind that. The race
   after goes on from there. *)
let test_after_a_battle_the_count_is_where_a_flee_lands _ =
  let p =
    played ~stops:true
      (Some (maps_at 0.))
      [ []; []; []; []; [ battle 5000. ]; []; [] ]
  in
  assert_that (swaps p)
    (texts
       [
         "swap m1,m0,m2";
         "swap m2,m1,m3";
         "swap m3,m2,m4";
         "swap m4,m3,m5";
         "swap m2,m1,m3";
         "swap m3,m2,m4";
       ])

(* The second race's maps are m1, m0, m2: each has the player 1.9 ahead. *)
let test_a_place_is_read_in_its_race's_maps _ =
  let seen = frame 9 2000. [ hit 0.9; hit 1.9; hit (-0.1) ] in
  let p = played (Some (maps_at 0.)) [ []; [ seen ] ] in
  says "believed right 0.00 ahead 1.90" (only_line p)

(* The menu is gone again before the race ends. No place was read, so more maps
   follow the three nearest. *)
let test_a_battle_seen_once_counts _ =
  let gone = frame 10 4900. [] in
  let p =
    played (Some (maps_at 0.)) [ []; []; []; []; [ battle 4500.; gone ]; [] ]
  in
  assert_that
    (List.nth (swaps p) 4)
    (equal_to ~printer:Fun.id "swap m2,m1,m3,m0,m4,m5")

let right_by x =
  Option.map (fun (h : Wire.Camera_place.hit) ->
      { h with camera = { h.camera with x } })

(* The maps start 0.3 right of the walk. The flee lands the player on their
   ground, and two places that agree put them left of it again: nothing is read
   there. *)
let test_no_maps_is_said_again_after_ground_that_has_some _ =
  let at seq t_ms right ahead =
    let hits = [ hit ahead; hit (ahead -. 1.); hit (ahead -. 2.) ] in
    frame seq t_ms (List.map (right_by (right -. 0.3)) hits)
  in
  let p =
    played
      (Some (maps_at 0.3))
      [
        [ frame 1 500. [ None; None; None ]; battle 900. ];
        [ at 2 2000. 1. 0. ];
        [ at 3 3000. (-0.2) 1.; at 4 3300. (-0.2) 1.3; at 5 3600. (-0.2) 1.6 ];
        [ frame 6 4500. [ None; None; None ] ];
      ]
  in
  assert_that
    (List.filter (String.ends_with ~suffix:"no maps here") p.lines)
    (texts
       [ "place at 500 ms: no maps here"; "place at 4500 ms: no maps here" ])

(* A flee's landing may be 2 off, and 8 s on more: of two places beside the
   count there, the second is believed 3.6 off, which it is not after a sure
   start, and not 5 off. *)
let test_after_a_flee_a_place_far_off_is_believed _ =
  let second_line right =
    let beside seq t_ms ahead =
      let in_map m = right_by right (hit (ahead -. float_of_int m)) in
      frame seq t_ms (List.map in_map [ 9; 8; 7 ])
    in
    let nothing = List.init 7 (fun _ -> []) in
    let p =
      played
        (Some (maps_at 0.))
        ([ []; []; []; []; [ battle 5000. ] ]
        @ nothing
        @ [ [ beside 1 13000. 9.6; beside 2 13300. 9.9 ] ])
    in
    match p.lines with
    | [ _; second ] -> second
    | lines -> assert_failure ("not two lines:\n" ^ String.concat "\n" lines)
  in
  says "believed right 4.80" (second_line 4.8);
  says "unexpected right 6.20" (second_line 6.2)

let test_the_probe_reads_every_300_ms _ =
  let p = played (Some (maps_at 0.)) [ [] ] in
  assert_that p.every_ms (is_some_and (float_equal 300.))

let () =
  run_test_tt_main
    ("Live_place_log"
    >::: [
           "with no maps only the races are sent"
           >:: test_off_sends_only_the_races;
           "the maps change between races, on the held probe"
           >:: test_maps_change_between_races_only;
           "a place held over frames is logged once"
           >:: test_a_place_is_logged_once;
           "a place is logged between two looks"
           >:: test_a_place_is_logged_between_two_looks;
           "a stopped race logs its place"
           >:: test_a_stopped_race_logs_its_place;
           "the log says what the walk made of each place"
           >:: test_the_log_says_what_the_walk_made_of_each;
           "a place waits for its verdict"
           >:: test_a_place_waits_for_its_verdict;
           "a believed place moves the count"
           >:: test_a_believed_place_moves_the_count;
           "another walk goes on from there"
           >:: test_another_walk_goes_on_from_there;
           "a place is where its picture was taken"
           >:: test_a_place_is_where_its_picture_was_taken;
           "a held player runs on once that is read"
           >:: test_a_held_player_runs_on_once_that_is_read;
           "after a flee a place far off is believed"
           >:: test_after_a_flee_a_place_far_off_is_believed;
           "an unexpected place does not" >:: test_an_unexpected_place_does_not;
           "places are judged in their order"
           >:: test_places_are_judged_in_their_order;
           "sticks let go early stop the count"
           >:: test_sticks_let_go_early_stop_the_count;
           "after a battle the count is where a flee lands"
           >:: test_after_a_battle_the_count_is_where_a_flee_lands;
           "a place is read in its race's maps"
           >:: test_a_place_is_read_in_its_race's_maps;
           "a battle seen once counts" >:: test_a_battle_seen_once_counts;
           "no maps is said again after ground that has some"
           >:: test_no_maps_is_said_again_after_ground_that_has_some;
           "the probe reads every 300 ms" >:: test_the_probe_reads_every_300_ms;
           "ground without maps is said once" >:: test_no_maps_is_said_once;
           "maps the probe refuses are logged" >:: test_maps_the_probe_refuses;
         ])
