(* The talk_check action's decision on scripted pages: the first page showing
   an expected line passes and hands over to the settle; a box that closes, or
   runs past Talk_check.max_pages, with none fails as not_said. *)

open Frlg_actions
module Lr = Frlg_text.Line_reading

let read text : Lr.reading = Read { text; score = 0.01 }
let blank : Lr.reading = No_match { best = None; score = 0.2 }
let other : Lr.reading = No_match { best = Some "x"; score = 0.12 }

(* The presses and settles the check makes over these pages, then its
   outcome. *)
let run pages =
  let left = ref pages and presses = ref 0 and settled = ref false in
  let steps =
    {
      Talk_check.press_a = (fun () -> incr presses);
      read_page =
        (fun () ->
          match !left with
          | [] -> None
          | p :: rest ->
              left := rest;
              Some p);
      finish =
        (fun () ->
          settled := true;
          Ok ());
    }
  in
  let outcome =
    match
      Talk_check.check steps ~log:ignore
        ~expect:[ "I was trying to find the gem" ]
    with
    | Ok () -> "ok"
    | Error cause -> Pokemon_engine.Failure.cause_to_string cause
  in
  Printf.sprintf "%d presses, %s, %s" !presses
    (if !settled then "settled" else "not settled")
    outcome

let endless = List.init (Talk_check.max_pages + 4) (fun _ -> [ other; blank ])

let () =
  Table_test.run "talk_check"
    [
      {
        Table_test.name = "the first page";
        input =
          (fun () -> run [ [ read "I was trying to find the gem"; blank ] ]);
        expectation = "1 presses, settled, ok";
      };
      {
        name = "the second line of the third page";
        input =
          (fun () ->
            run
              [
                [ other; other ];
                [ other; blank ];
                [ other; read "I was trying to find the gem" ];
              ]);
        expectation = "3 presses, settled, ok";
      };
      {
        name = "the box closes first";
        input = (fun () -> run [ [ other; other ]; [ other; blank ] ]);
        expectation =
          "3 presses, not settled, not_said: 2 page(s) read, none showing \"I \
           was trying to find the gem\" (each page's best score: 0.120, 0.120; \
           a line reads at 0.06 or below)";
      };
      {
        name = "no box";
        input = (fun () -> run []);
        expectation =
          "1 presses, not settled, not_said: no text box after A, so nothing \
           said \"I was trying to find the gem\"";
      };
      {
        name = "pages without end";
        input = (fun () -> run endless);
        expectation =
          Printf.sprintf
            "%d presses, not settled, not_said: %d page(s) read, none showing \
             \"I was trying to find the gem\" (each page's best score: %s; a \
             line reads at 0.06 or below)"
            (Talk_check.max_pages + 1) Talk_check.max_pages
            (String.concat ", "
               (List.init Talk_check.max_pages (fun _ -> "0.120")));
      };
    ]
