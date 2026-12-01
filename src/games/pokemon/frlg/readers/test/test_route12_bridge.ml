(* Probe samples from the same Route 12 bridge on Switch and mGBA, including
   frames with Snorlax asleep, the Start menu and the save dialog. *)

open OUnit2
open Matchers
module Bridge = Frlg_readers.Route12_bridge

type verdict = Bridge.verdict = Clear | Unconfirmed | Unread [@@deriving show]

let check expected probes =
  let frame : Effects.measurements = { seq = 0; t_ms = 0.; probes } in
  assert_that (Bridge.classify frame) (equal_to ~printer:show_verdict expected)

let captured backend =
  let path = Printf.sprintf "fixtures/route12.%s.probes.jsonl" backend in
  Image_probe_fixtures.read_image_probes path
  |> List.map (fun (image, probes) ->
         backend ^ " " ^ image >:: fun _ ->
         let expected =
           if Filename.remove_extension image = "clear" then Clear
           else Unconfirmed
         in
         check expected probes)

let () =
  run_test_tt_main
    ("Route 12 bridge"
    >::: captured "switch" @ captured "mgba"
         @ [ ("missing probes" >:: fun _ -> check Unread []) ])
