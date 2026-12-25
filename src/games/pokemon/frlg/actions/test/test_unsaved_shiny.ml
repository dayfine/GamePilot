open OUnit2
open Frlg_actions

let capture ?species () : Capture.result =
  {
    end_ = All_caught;
    encounters = 1;
    balls_thrown = 1;
    caught = [ { species; destination = Party } ];
  }

(* What a hunt with this end and catch leaves held. *)
let holds ?capture end_ expected _ =
  let t = Unsaved_shiny.create () in
  Unsaved_shiny.hold_caught t end_ capture;
  assert_equal
    ~printer:(Option.value ~default:"nothing")
    expected (Unsaved_shiny.held t)

let saved_clears _ =
  let t = Unsaved_shiny.create () in
  Unsaved_shiny.hold t "slowpoke";
  Unsaved_shiny.saved t;
  assert_equal None (Unsaved_shiny.reason t "no_luck: nothing")

let slowpoke = capture ~species:"slowpoke" ()

let () =
  run_test_tt_main
    ("unsaved shiny"
    >::: [
           "a shiny caught: by its species"
           >:: holds ~capture:slowpoke Shiny (Some "slowpoke");
           "its species not read"
           >:: holds ~capture:(capture ()) Shiny (Some "the catch");
           "a star in doubt too"
           >:: holds ~capture:slowpoke Star_in_doubt (Some "slowpoke");
           "a plain catch kept" >:: holds ~capture:slowpoke Plain_kept None;
           "a miss" >:: holds Not_shiny_intro None;
           "a save covers it" >:: saved_clears;
         ])
