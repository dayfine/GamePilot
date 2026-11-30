(* The screens after a ball on a fake clock: a catch only on the nickname
   question held 300 ms; the overworld without it is the foe fainting; a black
   screen that does not clear pauses. *)

open Frlg_actions
module E = Battle_catch_end
module CR = Pokemon_catch.Catch_runner

let case name input expectation = { Table_test.name; input; expectation }

(* [sight t] is what shows at [t] ms after the end began; the overworld
   shows from [overworld] ms on. The verdict and the B presses. *)
let finish ?(balls_thrown = 1) ?(overworld = infinity) sight () =
  let now = ref 0. and presses = ref 0 in
  let steps : E.game_steps =
    {
      look = (fun () -> sight !now);
      now = (fun () -> !now);
      wait = (fun ms -> now := !now +. float_of_int ms);
      press_b = (fun () -> incr presses);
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
  Printf.sprintf "%s, %d B" verdict !presses

(* Messages, then the question from 3 s on. *)
let question_at t ms : E.sight = if ms >= t then Nickname_question else Other

(* The question for 100 ms only, then messages and the overworld. *)
let flicker ms : E.sight =
  if ms >= 1000. && ms < 1100. then Nickname_question else Other

let () =
  Table_test.run "battle_catch_end"
    [
      case "the question held: caught, no B on it"
        (finish (question_at 0.))
        "caught, 0 B";
      case "messages, then the question: B through them, then caught"
        (finish (question_at 3000.))
        "caught, 1 B";
      case "the question with no ball thrown"
        (finish ~balls_thrown:0 (question_at 0.))
        "unexpected: nickname question before any ball was thrown, 0 B";
      case "the overworld with no question: the foe fainted"
        (finish ~overworld:2000. (fun _ -> Other))
        "foe fainted, 1 B";
      case "a question under 300 ms is no catch"
        (finish ~overworld:4000. flicker)
        "foe fainted, 2 B";
      case "a black screen that never clears pauses"
        (finish (fun _ -> Black))
        "unexpected: the battle's black screen did not clear, 0 B";
      case "a black screen, then the question: caught"
        (finish (fun ms -> if ms < 2000. then Black else Nickname_question))
        "caught, 0 B";
      case "nothing ends it: timed out"
        (finish (fun _ -> Other))
        "unexpected: timed out before the battle's end (no nickname question), \
         30 B";
    ]
