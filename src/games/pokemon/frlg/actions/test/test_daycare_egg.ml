(* The plain Day Care egg actions: daycare_collect_egg's visit legs on
   pokefirered's Four Island tiles, its args, and its talk and ride loop over
   fake game steps; daycare_hatch_egg's args and its ride between two party
   reads. Fakes log each step; the party reads come from a list in turn. *)

open Frlg_actions
module R = Daycare_step_route
module Collect = Daycare_collect_egg
module Hatch = Daycare_hatch_egg

let case name input expectation = { Table_test.name; input; expectation }
let man = (16, 14)
let show_tile (x, y) = Printf.sprintf "(%d, %d)" x y

let legs_of moves =
  List.filter_map (function R.Ride l | R.Walk l -> Some l | _ -> None) moves

let show_result = function
  | Ok party -> "ok " ^ String.concat "," party
  | Error c -> Pokemon_engine.Failure.cause_to_string c

(* A fake party read: [reads] in turn, the last one repeated. *)
let reader call reads =
  let reads = ref reads in
  fun () ->
    call "read";
    match !reads with
    | [ last ] -> last
    | r :: rest ->
        reads := rest;
        r
    | [] -> []

let calls_and result calls =
  String.concat "; " (List.rev !calls) ^ " -> " ^ result

(* Collect over fakes: each visit rides [ride] (an [Error] fails it). *)
let collected ?(ride = Ok Collect.visit_steps) ~max_steps reads () =
  let calls = ref [] in
  let call s = calls := s :: !calls in
  let steps : Collect.game_steps =
    {
      read_party = reader call reads;
      talk_to_man = (fun () -> call "talk");
      ride_visit =
        (fun () ->
          call "ride";
          ride);
      log = ignore;
    }
  in
  calls_and (show_result (Collect.collect steps ~max_steps)) calls

let hatched ~hatches ?(leave = Ok ()) reads () =
  let calls = ref [] in
  let call s = calls := s :: !calls in
  let steps : Hatch.game_steps =
    {
      read_party = reader call reads;
      ride_to_hatch =
        (fun ~max_steps ->
          call (Printf.sprintf "ride %d" max_steps);
          hatches);
      back_to_man =
        (fun () ->
          call "back";
          leave);
    }
  in
  calls_and (show_result (Hatch.hatch steps ~max_steps:500)) calls

let decoded decode json () =
  match decode (Yojson.Safe.Util.to_assoc (Yojson.Safe.from_string json)) with
  | Ok n -> string_of_int n
  | Error e -> "error: " ^ e

let parents = [ "pidgeotto"; "lapras" ]
let with_egg = parents @ [ "egg" ]
let six = [ "a"; "b"; "c"; "d"; "e"; "f" ]

let route_cases =
  [
    case "a visit leaves the man and comes back below him"
      (fun () -> show_tile (R.ends_at man (legs_of Collect.visit)))
      "(16, 14)";
    case "the way back from the lap's start ends below the man"
      (fun () -> show_tile (R.ends_at (28, 16) (legs_of Collect.back_to_man)))
      "(16, 14)";
    case "a visit counts 274 steps, past one egg cycle of 256"
      (fun () -> string_of_int Collect.visit_steps)
      "274";
    case "the visit's own count is the route's"
      (fun () -> string_of_int (R.steps Collect.visit))
      "274";
    case "the bike goes on, then off below the man"
      (fun () ->
        String.concat ","
          (List.filter_map
             (fun (i, m) ->
               if m = R.Mount_bike then Some (string_of_int i) else None)
             (List.mapi (fun i m -> (i, m)) Collect.visit)))
      "0,18";
  ]

let collect_cases =
  [
    case "an egg at the first talk: no ride"
      (collected ~max_steps:1000 [ parents; with_egg ])
      "read; talk; read -> ok pidgeotto,lapras,egg";
    case "no egg, a visit's ride, then the egg"
      (collected ~max_steps:1000 [ parents; parents; with_egg ])
      "read; talk; read; ride; talk; read -> ok pidgeotto,lapras,egg";
    case "no egg by the step limit: fails after the talk past it"
      (collected ~max_steps:300 [ parents ])
      "read; talk; read; ride; talk; read; ride; talk; read -> daycare_no_egg: \
       no egg from the Day Care man in 548 steps (max_steps 300)";
    case "a full party: nothing pressed"
      (collected ~max_steps:1000 [ six ])
      "read -> daycare_party_full: no party room for the egg";
    case "a failed ride fails the action"
      (collected ~ride:(Error "SELECT showed a box") ~max_steps:1000 [ parents ])
      "read; talk; read; ride -> daycare_ride_failed: SELECT showed a box";
    case "a party read that changed otherwise fails"
      (collected ~max_steps:1000 [ parents; [ "pidgeotto" ] ])
      "read; talk; read -> daycare_party_changed: the party reads pidgeotto \
       after the Day Care man, not pidgeotto, lapras or pidgeotto, lapras, egg";
    case "args: max_steps"
      (decoded Collect.decode {|{"max_steps": 2000}|})
      "2000";
    case "args: none, the default" (decoded Collect.decode {|{}|}) "6000";
    case "args: max_steps 0"
      (decoded Collect.decode {|{"max_steps": 0}|})
      "error: daycare_collect_egg.max_steps is 0, not 1..65535";
  ]

let hatch_cases =
  [
    case "the egg hatches: back to the man, the party read again"
      (hatched ~hatches:(Ok true) [ with_egg; parents @ [ "paras" ] ])
      "read; ride 500; back; read -> ok pidgeotto,lapras,paras";
    case "no egg in the party: nothing ridden"
      (hatched ~hatches:(Ok true) [ parents ])
      "read -> daycare_no_egg: no egg in the party to hatch";
    case "no hatch in the step limit"
      (hatched ~hatches:(Ok false) [ with_egg ])
      "read; ride 500 -> daycare_no_hatch: the egg did not hatch in 500 steps";
    case "the bike did not go on"
      (hatched ~hatches:(Error "SELECT showed a box") [ with_egg ])
      "read; ride 500 -> daycare_ride_failed: SELECT showed a box";
    case "the way back failed"
      (hatched ~hatches:(Ok true) ~leave:(Error "no bike") [ with_egg ])
      "read; ride 500; back -> daycare_ride_failed: no bike";
    case "still as many eggs after"
      (hatched ~hatches:(Ok true) [ with_egg; with_egg ])
      "read; ride 500; back; read -> daycare_not_hatched: the party reads \
       pidgeotto, lapras, egg after the hatch, still 1 egg";
    case "args: max_steps" (decoded Hatch.decode {|{"max_steps": 300}|}) "300";
    case "args: none, the default" (decoded Hatch.decode {|{}|}) "7000";
  ]

let () = Table_test.run "daycare_egg" (route_cases @ collect_cases @ hatch_cases)
