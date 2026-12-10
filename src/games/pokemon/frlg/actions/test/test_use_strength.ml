(* Use_strength on a scripted screen read through the FRLG readers
   (Scripted_screen): A on the boulder shows the question, A on it closes it,
   the field effect shows no box, then the message's two pages close with B. *)

open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen

let effect_ms = 1500

(* [message]: whether a message follows the question (false: Strength was
   already on, its one box closed by the A). [boulder]: whether A shows any
   box. *)
let boulder ?(message = true) ?(boulder = true) () =
  let pages = ref 0 in
  fun screen (p : S.press) ->
    let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
    match (p.buttons, S.screen_at screen p.at_ms) with
    | [ Wire.A ], S.Overworld when boulder && !pages = 0 ->
        incr pages;
        show 200 S.Question
    | [ Wire.A ], S.Question ->
        show 100 S.Overworld;
        if message then show effect_ms S.Dialog
    | [ Wire.B ], S.Dialog ->
        incr pages;
        if !pages = 3 then show 100 S.Overworld
    | _ -> ()

let used react () =
  let lines = ref [] in
  let screen = S.create ~react () in
  let result =
    S.run screen (fun () ->
        Menu_input.run (fun () ->
            Use_strength.use ~log:(fun l -> lines := l :: !lines) East))
  in
  let outcome =
    match result with
    | Ok () -> "ok"
    | Error cause -> "failed " ^ Pokemon_engine.Failure.cause_to_string cause
  in
  String.concat "\n"
    (Printf.sprintf "%s; %s; ends on %s at %d ms" outcome
       (S.presses_text screen)
       (S.screen_name (S.screen_at screen screen.S.clock_ms))
       screen.S.clock_ms
    :: List.rev !lines)

let cases =
  [
    {
      Table_test.name = "the question, the field effect, the message";
      input = used (boulder ());
      expectation =
        "ok; A x2, B x2; ends on overworld at 2120 ms\n\
         Boulder: Strength's question; A until it closes.\n\
         Boulder: Strength's message; B until it closes.";
    };
    {
      name = "Strength already on: one box, no message";
      input = used (boulder ~message:false ());
      expectation =
        "ok; A x2; ends on overworld at 5300 ms\n\
         Boulder: Strength's question; A until it closes.\n\
         Boulder: no message after the box: Strength was already on.";
    };
    {
      name = "no boulder: A shows nothing";
      input = used (boulder ~boulder:false ());
      expectation =
        "failed boulder_push: no boulder east: A for Strength showed nothing.; \
         A; ends on overworld at 3160 ms";
    };
  ]

let () = Table_test.run "use strength" cases
