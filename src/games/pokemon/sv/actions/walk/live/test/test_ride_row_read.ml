(* The ride row read live ({!Sv_walk_live.Live_walk_and_talk}) by a travel change
   when the main menu closes by itself before the row is read, as on the 12.02
   ride to Alfornada Cavern (Violet, 2026-12-12): the row's probe came back with
   the menu open and the strip yellow (riding), and the next frame, 33 ms later,
   showed dusk ground with no menu. The walk took the ground for "on foot" and
   Plus got the player off the ride. ride_row_frames.jsonl holds what the
   readers' probes read on those two frames (seq 1959 and 1960). Fake: a daemon
   with a frame every 33 ms, whose X opens the menu. *)

open OUnit2
open Matchers
module Travel = Sv_walk.Travel_change

let frame_ms = 33.
let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }
let recorded = Image_probe_fixtures.read_image_probes "ride_row_frames.jsonl"
let menu_riding = List.assoc "menu-riding" recorded
let ground = List.assoc "ground" recorded
let ride_id = "sv.ride_indicator"

(* Ground as dark and flat as the strip on foot: it reads on foot whatever
   {!Sv_readers.Ride_indicator}'s limits. *)
let dark_ground =
  let strip =
    Wire.Color_stats
      {
        mean = { r = 20.; g = 40.; b = 45. };
        stddev = { r = 0.; g = 0.; b = 0. };
      }
  in
  (ride_id, strip) :: List.remove_assoc ride_id ground

(* What the open menu does once the ride row's probe has its first frame. *)
type menu = Stays | Closes | Misses_one_frame

type game = {
  menu : menu;
  field : (string * Wire.probe_result) list;
  mutable frame : int;
  mutable opened : bool;
  mutable row_probed_at : int option;
  mutable pressed : Wire.button list;
}

let menu_shows g =
  g.opened
  &&
  match (g.menu, g.row_probed_at) with
  | Stays, _ | _, None -> true
  | Closes, Some at -> g.frame <= at
  | Misses_one_frame, Some at -> g.frame <> at + 1

let now g = float_of_int g.frame *. frame_ms

let measurements g : Effects.measurements =
  {
    seq = g.frame;
    t_ms = now g;
    probes = (if menu_shows g then menu_riding else g.field);
  }

let advance g ms =
  g.frame <- g.frame + max 1 (int_of_float (ceil (ms /. frame_ms)))

let press g button =
  g.pressed <- g.pressed @ [ button ];
  match button with
  | Wire.X -> g.opened <- true
  | B -> g.opened <- false
  | _ -> ()

let submit g = function
  | Wire.Wait { wait_ms } -> advance g (float_of_int wait_ms)
  | Press { buttons; hold_ms; cooldown_ms; _ } ->
      List.iter (press g) buttons;
      advance g (float_of_int (hold_ms + cooldown_ms))

let rec await g pred ~until : Effects.awaited =
  let m = measurements g in
  if pred m then Holds m
  else if now g >= until then Timeout
  else (
    advance g frame_ms;
    await g pred ~until)

(* As the session: a subscribe returns with the first frame that has the
   results. *)
let subscribe g (probes : Wire.probe_spec list) =
  let ids = List.map (fun (p : Wire.probe_spec) -> p.id) probes in
  advance g frame_ms;
  if List.mem ride_id ids then g.row_probed_at <- Some g.frame;
  ids

let answer : type a. game -> a Effect.t -> (unit -> a) option =
 fun g -> function
  | Effects.Now -> Some (fun () -> now g)
  | Effects.Read -> Some (fun () -> Some (measurements g))
  | Effects.Await (pred, ms) ->
      Some (fun () -> await g pred ~until:(now g +. float_of_int ms))
  | Effects.Submit cs ->
      Some
        (fun () ->
          List.iter (submit g) cs;
          { batch_id = "b"; seq = g.frame; t_ms = now g })
  | Effects.Subscribe probes -> Some (fun () -> subscribe g probes)
  | Effects.Unsubscribe ids -> Some (fun () -> ids)
  | Effects.Upload_template name -> Some (fun () -> name)
  | _ -> None

let templates : Sv_walk_live.Live_overworld.templates =
  {
    north = "north";
    exit = "exit";
    rotate = "rotate";
    pokecenter = "pokecenter";
    fast_travel = "fast-travel";
    gym_ice = "gym-ice";
    objective_marker = "objective-marker";
    wild_ball = "wild-ball";
  }

let change ~from ~into steps =
  Travel.change
    (Sv_walk.Walk_and_talk_steps.travel_steps steps ~name:"walk")
    ~log:ignore ~wild:(Sv_rules.Walk_args.Fight None) ~from ~into
  |> Result.map (fun outcome ->
         assert_bool "a talk where none started" (outcome = Travel.Ready))

let presses ~menu ~field ~from ~into =
  let g =
    {
      menu;
      field;
      frame = 0;
      opened = false;
      row_probed_at = None;
      pressed = [];
    }
  in
  let effc : type a.
      a Effect.t -> ((a, 'b) Effect.Deep.continuation -> 'b) option =
   fun eff ->
    Option.map
      (fun result k -> Effect.Deep.continue k (result ()))
      (answer g eff)
  in
  let run () =
    Sv_walk_live.Live_walk_and_talk.run ~delays:Sv_motion.Loop_delays.on_console
      ~picture ~log:ignore templates (change ~from ~into)
  in
  match Effect.Deep.try_with run () { effc } with
  | Ok () -> g.pressed
  | Error _ -> assert_failure "the travel change failed"

let sends name ?(field = ground) ~menu ~from ~into expected =
  name >:: fun _ ->
  assert_that
    (presses ~menu ~field ~from ~into)
    (equal_to
       ~printer:(fun bs ->
         String.concat " "
           (List.map
              (function Wire.X -> "X" | B -> "B" | Plus -> "Plus" | _ -> "?")
              bs))
       expected)

let ride = Sv_rules.Walk_args.Ride
let on_foot = Sv_rules.Walk_args.On_foot
let maybe = Travel.Maybe_mounted

let () =
  run_test_tt_main
    ("SV ride row read"
    >::: [
           sends "the menu stays open: riding, no Plus" ~menu:Stays ~from:maybe
             ~into:ride [ X; B ];
           sends "12.02: the menu closes, then dusk ground: no Plus"
             ~menu:Closes ~from:maybe ~into:ride [ X ];
           sends "the menu closes over ground that reads on foot: no Plus"
             ~field:dark_ground ~menu:Closes ~from:maybe ~into:ride [ X ];
           sends "the menu closes: off the ride as tracked, one Plus"
             ~field:dark_ground ~menu:Closes ~from:maybe ~into:on_foot
             [ X; Plus ];
           sends "the menu closes: onto the ride as tracked, one Plus"
             ~field:dark_ground ~menu:Closes ~from:(Known on_foot) ~into:ride
             [ X; Plus ];
           sends "one frame misses the menu: the row is read on the next"
             ~field:dark_ground ~menu:Misses_one_frame ~from:maybe ~into:on_foot
             [ X; B; Plus ];
           sends "one frame misses the menu, tracked on foot: riding, no Plus"
             ~field:dark_ground ~menu:Misses_one_frame ~from:(Known on_foot)
             ~into:ride [ X; B ];
         ])
