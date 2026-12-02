(* Unit tests for Swsh_readers.New_game_screen.
   Synthetic [Effects.measurements] records stand in for daemon color_stats
   probe responses from a 1080p SwSh new-game frame: white background
   (250, 250, 250, stddev 1), neutral grey border (210, 210, 210), and
   mint-green highlight border (90, 220, 170). *)

open OUnit2
module NG = Swsh_readers.New_game_screen

let color_stat ~r ~g ~b ~s =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = s; g = s; b = s } }

let white = color_stat ~r:250. ~g:250. ~b:250. ~s:1.
let dark = color_stat ~r:20. ~g:20. ~b:20. ~s:1.
let mint = color_stat ~r:90. ~g:220. ~b:170. ~s:5.
let grey = color_stat ~r:210. ~g:210. ~b:210. ~s:2.

let frame ~bg ?lang ?look ?(yes = false) () : Effects.measurements =
  let langs =
    List.init 10 (fun i ->
        ( Printf.sprintf "swsh.ng.lang.%d" i,
          if lang = Some i then mint else grey ))
  in
  let looks =
    List.init 8 (fun i ->
        let n = i + 1 in
        ( Printf.sprintf "swsh.ng.look.%d" n,
          if look = Some n then mint else grey ))
  in
  let results =
    ("swsh.ng.bg", bg)
    :: ("swsh.ng.confirm_yes", if yes then mint else grey)
    :: (langs @ looks)
  in
  { seq = 1; t_ms = 0.; probes = results }

let test_probes_count _ =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  assert_equal ~printer:string_of_int 20 (List.length (NG.probes ~picture))

let test_language_slot _ =
  assert_equal (Some 0) (NG.language_slot (frame ~bg:white ~lang:0 ()));
  assert_equal (Some 7) (NG.language_slot (frame ~bg:white ~lang:7 ()));
  assert_equal None (NG.language_slot (frame ~bg:white ()));
  assert_equal None (NG.language_slot (frame ~bg:dark ~lang:0 ()))

let test_look_slot _ =
  assert_equal (Some 1) (NG.look_slot (frame ~bg:white ~look:1 ()));
  assert_equal (Some 8) (NG.look_slot (frame ~bg:white ~look:8 ()));
  assert_equal None (NG.look_slot (frame ~bg:white ()));
  assert_equal None (NG.look_slot (frame ~bg:dark ~look:3 ()))

let test_confirm_yes _ =
  assert_bool "yes highlighted on white bg"
    (NG.confirm_yes (frame ~bg:white ~yes:true ()));
  assert_bool "yes not highlighted"
    (not (NG.confirm_yes (frame ~bg:white ~yes:false ())));
  assert_bool "dark bg rejected"
    (not (NG.confirm_yes (frame ~bg:dark ~yes:true ())))

let () =
  run_test_tt_main
    ("swsh_new_game_screen"
    >::: [
           "probes count" >:: test_probes_count;
           "language slot" >:: test_language_slot;
           "look slot" >:: test_look_slot;
           "confirm yes" >:: test_confirm_yes;
         ])
