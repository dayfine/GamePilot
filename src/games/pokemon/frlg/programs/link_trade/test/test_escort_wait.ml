(* The door walk's 2F column after the Trade Center (Desk_walk_steps.door_steps)
   on a timed row of real frames: the fade-in, where a column reads for a moment
   while the attendant still walks the player out, her text box, then the free
   player. The column's probes come from the upstairs_column fixture, the text
   box's from the link_trade one. *)

open OUnit2
open Matchers
module Steps = Frlg_link_trade.Desk_walk_steps

let fixtures = "../../../readers/test/fixtures/"

let frame file tag =
  let path = fixtures ^ file ^ ".switch.probes.jsonl" in
  match List.assoc_opt tag (Image_probe_fixtures.read_image_probes path) with
  | Some probes -> probes
  | None -> failwith ("no fixture frame " ^ tag)

let is_column (id, _) = String.starts_with ~prefix:"upstairs_column." id

let screen ~column ~text_box =
  List.filter is_column (frame "upstairs_column" column)
  @ List.filter (Fun.negate is_column) (frame "link_trade" text_box)

let no_box = "cable-club/other__upstairs-a.png"
let box = "cable-club/other__escorted-b.png"
let fading_in = screen ~column:"none-trade-room-right-step.jpg" ~text_box:no_box
let passing = screen ~column:"x12-b-row5.png" ~text_box:no_box
let goodbye = screen ~column:"x09-a-below-trade-door.jpg" ~text_box:box
let free = screen ~column:"x09-a-below-trade-door.jpg" ~text_box:no_box

(* [until, frame] pairs in ms; the last frame stays. *)
let rec shown_at t_ms = function
  | [] -> fading_in
  | [ (_, probes) ] -> probes
  | (until, probes) :: _ when t_ms < until -> probes
  | _ :: later -> shown_at t_ms later

let frame_ms = 16.

let await clock frames pred timeout_ms =
  let deadline = !clock +. float_of_int timeout_ms in
  let rec go () =
    clock := !clock +. frame_ms;
    let m : Effects.measurements =
      { seq = 0; t_ms = !clock; probes = shown_at !clock frames }
    in
    if pred m then Effects.Holds m
    else if !clock >= deadline then Effects.Timeout
    else go ()
  in
  go ()

(* The column read, and when. *)
let read_on frames =
  let clock = ref 0. in
  let column =
    Effect.Deep.match_with (Steps.door_steps ~log:ignore).read_upstairs ()
      {
        retc = Fun.id;
        exnc = raise;
        effc =
          (fun (type a) (eff : a Effect.t) ->
            let answer (v : a) =
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k v)
            in
            match eff with
            | Effects.Now -> answer !clock
            | Effects.Await (pred, timeout_ms) ->
                answer (await clock frames pred timeout_ms)
            | _ -> None);
      }
  in
  (column, !clock)

let printer = function None -> "none" | Some x -> string_of_int x
let free_at = 8000.

module Float_order = struct
  type t = float

  let compare = Float.compare
  let show = string_of_float
end

let test_waits_for_the_free_player _ =
  assert_that
    (read_on
       [ (500., fading_in); (600., passing); (free_at, goodbye); (0., free) ])
    (pair (equal_to ~printer (Some 9)) (ge (module Float_order) free_at))

let test_free_at_once _ =
  assert_that
    (read_on [ (0., free) ])
    (pair (equal_to ~printer (Some 9)) (lt (module Float_order) free_at))

let test_never_free _ =
  assert_that
    (read_on [ (0., goodbye) ])
    (pair (equal_to ~printer None)
       (ge (module Float_order) (float_of_int Steps.escort_wait_ms)))

let () =
  run_test_tt_main
    ("Escort_wait"
    >::: [
           "waits for the free player" >:: test_waits_for_the_free_player;
           "free at once" >:: test_free_at_once;
           "never free" >:: test_never_free;
         ])
