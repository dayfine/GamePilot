(* The battle's party panel on bar colours a console run measured, for what no
   captured scene shows: a member with a few HP left. *)

open OUnit2
open Matchers
open Octopath0_readers

type place =
  (Party_member.place
  [@printer
    fun out at -> Format.pp_print_string out (Party_member.place_text at)])
[@@deriving show]

type panel = Battle_panel.t = { acting_row : int option; fallen : place list }
[@@deriving show]

let lit : Wire.rgb = { r = 76.; g = 128.; b = 75. }
let dark : Wire.rgb = { r = 20.; g = 20.; b = 20. }

(* Kosmos at 41 of 1961 HP, in round 4 of the run of 2026-12-29. *)
let sliver : Wire.rgb = { r = 64.07; g = 57.53; b = 47.67 }

(* A bar still fading in, on scenes/other/battle-opens. *)
let fading : Wire.rgb = { r = 97.; g = 125.; b = 91.75 }

(* The panel with [resting] at each place, row 3 acting. *)
let panel resting =
  let probe id mean =
    (id, Wire.Color_stats { mean; stddev = { r = 0.; g = 0.; b = 0. } })
  in
  let bars (at : Party_member.place) =
    let side = match at.side with Front -> "front" | Back -> "back" in
    let id = Printf.sprintf "octopath0.battle_panel.%s.%d.%s" side at.row in
    let acts = at.row = 2 && at.side = Front in
    [
      probe (id "resting") (resting at);
      probe (id "acting") (if acts then lit else dark);
    ]
  in
  Battle_panel.read
    { seq = 0; t_ms = 0.; probes = List.concat_map bars Party_member.places }

let netter : Party_member.place = { row = 1; side = Front }

let reads name resting expected =
  name >:: fun _ ->
  assert_that (panel resting) (equal_to ~printer:[%show: panel option] expected)

let () =
  run_test_tt_main
    ("battle panel"
    >::: [
           reads "a sliver of HP stands"
             (fun at -> if at = netter then sliver else lit)
             (Some { acting_row = Some 2; fallen = [] });
           reads "a dark bar is down"
             (fun at -> if at = netter then dark else lit)
             (Some { acting_row = Some 2; fallen = [ netter ] });
           reads "no panel while a bar fades in"
             (fun at -> if at = netter then fading else lit)
             None;
         ])
