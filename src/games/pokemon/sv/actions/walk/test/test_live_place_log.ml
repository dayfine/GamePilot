(* Sv_walk.Live_place_log beside Sv_walk.Live_dodge_race, on made-up maps.
   Fake: [played] handles [Effects] with a daemon whose clock moves 1 s a race
   and which answers each race with the frames a case gives. As the session
   does, it asks [stop] inside its own handler, so an effect performed there
   fails the test. *)

open OUnit2
open Matchers
module Live = Sv_walk.Live_place_log
module Files = Sv_walk.Point_map_files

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
  { focal = 0.65625; maps = List.init 10 map }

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

(* A frame whose place was read in the picture [seq] at [t_ms]. *)
let frame seq t_ms hits : Effects.measurements =
  { seq; t_ms; probes = [ ("place", Wire.Camera_place { seq; t_ms; hits }) ] }

type played = {
  wire : string list;  (** what the daemon was asked, in order *)
  lines : string list;
  swapped_unheld : bool;  (** a swap named an id not subscribed *)
}

let maps_of (p : Wire.probe_spec) =
  match p.camera_place with
  | Some params -> " " ^ String.concat "," params.maps
  | None -> ""

(* Each race runs ahead for a second over its frames; the last frame stops it
   when [stops]. *)
let played ?(stops = false) ?(screen = Sv_walk.Walk_and_talk.nothing) files
    races =
  let clock = ref 0. and held = ref [] and frames = ref races in
  let wire = ref [] and lines = ref [] and swapped_unheld = ref false in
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
                if p.id = "place" then ask ("hold" ^ maps_of p))
              ps;
            held := ids @ !held;
            Effect.Deep.continue k ids)
    | Effects.Unsubscribe gone ->
        Some
          (fun k ->
            if List.mem "place" gone then ask "let go";
            held := List.filter (fun id -> not (List.mem id gone)) !held;
            Effect.Deep.continue k gone)
    | Effects.Sample _ -> Some (fun k -> Effect.Deep.continue k ())
    | Effects.End_sample -> Some (fun k -> Effect.Deep.continue k ())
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
  let race place_log _ =
    ignore
      (Sv_walk.Live_dodge_race.race ?place_log ~picture
         ~screen_of:(fun _ -> screen)
         [ ahead ]
         ~started:(fun _ -> ())
         ~stop:(fun _ _ -> stops)
         ~keep:None
        : bool)
  in
  let walk () =
    Live.holding ~picture
      ~log:(fun line -> lines := line :: !lines)
      files
      (fun place_log -> List.iter (race place_log) races)
  in
  Effect.Deep.try_with walk () { effc };
  {
    wire = List.rev !wire;
    lines = List.rev !lines;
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

(* Taken at 1000, the picture is of 800 ms: 0.7 ahead by the sticks. *)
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

let test_maps_the_probe_refuses _ =
  let files = { (maps_at 0.) with focal = -1. } in
  let p = played (Some files) [ [] ] in
  assert_that p.wire (texts [ "race" ]);
  says "place: not read, " (only_line p)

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
           "ground without maps is said once" >:: test_no_maps_is_said_once;
           "maps the probe refuses are logged" >:: test_maps_the_probe_refuses;
         ])
