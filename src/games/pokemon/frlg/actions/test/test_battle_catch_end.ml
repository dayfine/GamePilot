(* The screens after a ball on a fake clock: a catch only on the nickname
   question held 300 ms; the overworld without it is the foe fainting; a black
   screen that does not clear pauses. One fact per case: the verdict, the B
   presses, or the looks' spacing. *)

open Frlg_actions
module E = Battle_catch_end
module CR = Pokemon_catch.Catch_runner

let case name input expectation = { Table_test.name; input; expectation }

(* A B press takes this long on the fake clock, as a held button does. *)
let press_ms = 160.

type run = { verdict : string; presses : int; looks : float list }

(* [sight t] is what shows at [t] ms after the end began; the overworld
   shows from [overworld] ms on. *)
let run ?(balls_thrown = 1) ?(overworld = infinity) sight =
  let now = ref 0. and presses = ref 0 and looks = ref [] in
  let steps : E.game_steps =
    {
      look =
        (fun () ->
          looks := !now :: !looks;
          sight !now);
      now = (fun () -> !now);
      wait = (fun ms -> now := !now +. float_of_int ms);
      press_b =
        (fun () ->
          incr presses;
          now := !now +. press_ms);
      overworld_shows = (fun () -> !now >= overworld);
    }
  in
  let verdict =
    match E.finish ~log:ignore E.default_timing steps ~balls_thrown with
    | CR.Caught -> "caught"
    | CR.Foe_fainted -> "foe fainted"
    | CR.Unexpected why -> "unexpected: " ^ why
    | _ -> "other"
  in
  { verdict; presses = !presses; looks = List.rev !looks }

let verdict ?balls_thrown ?overworld sight () =
  (run ?balls_thrown ?overworld sight).verdict

let presses sight () = string_of_int (run sight).presses

(* The first [n] looks' times, in ms. *)
let first_looks n sight () =
  (run sight).looks
  |> List.filteri (fun i _ -> i < n)
  |> List.map (Printf.sprintf "%.0f")
  |> String.concat " "

(* Messages, then the question from [t] ms on. *)
let question_at t ms : E.sight = if ms >= t then Nickname_question else Other

(* The question for 100 ms only, then messages and the overworld. *)
let flicker ms : E.sight =
  if ms >= 1000. && ms < 1100. then Nickname_question else Other

let verdict_cases =
  [
    case "the question held: caught" (verdict (question_at 0.)) "caught";
    case "messages, then the question held: caught"
      (verdict (question_at 3000.))
      "caught";
    case "the question with no ball thrown: unexpected"
      (verdict ~balls_thrown:0 (question_at 0.))
      "unexpected: nickname question before any ball was thrown";
    case "the overworld with no question: the foe fainted"
      (verdict ~overworld:2000. (fun _ -> Other))
      "foe fainted";
    case "a question under 300 ms is no catch"
      (verdict ~overworld:4000. flicker)
      "foe fainted";
    case "a black screen that never clears pauses"
      (verdict (fun _ -> Black))
      "unexpected: the battle's black screen did not clear";
    case "a black screen, then the question held: caught"
      (verdict (fun ms -> if ms < 2000. then Black else Nickname_question))
      "caught";
    case "nothing ends it: timed out"
      (verdict (fun _ -> Other))
      "unexpected: timed out before the battle's end (no nickname question)";
  ]

let press_cases =
  [
    case "no B while the question is read" (presses (question_at 0.)) "0";
    case "B through the messages before the question"
      (presses (question_at 3000.))
      "1";
    case "a black screen gets no B" (presses (fun _ -> Black)) "0";
  ]

let spacing_cases =
  [
    case "looks 500 ms apart, a B press in between included"
      (first_looks 6 (fun _ -> Other))
      "0 500 1000 1500 2000 2500";
  ]

let () =
  Table_test.run "battle_catch_end" (verdict_cases @ press_cases @ spacing_cases)
