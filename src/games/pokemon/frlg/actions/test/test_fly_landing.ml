(* A Fly's landing (Fly.landing_verdict): the screen changed from the
   departure town, as the fork judges it, or the warp's fade seen, which is
   the only sign when the Fly goes to the town the player stands in. On a
   scripted screen read through the FRLG readers (Scripted_screen), a Fly to
   the departure town itself lands. *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen

type landing = Fly.landing = Landed | Look_again | No_landing
[@@deriving show]

let verdict ~warp_faded ~left ~past_deadline expected =
  assert_that
    (Fly.landing_verdict ~warp_faded ~left ~past_deadline)
    (equal_to ~printer:show_landing expected)

type cause = Pokemon_engine.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher, show]

(* The menus open on each A; A on the fly map: the fly map's fade onto the
   departure town, 2.6 s of it, then (with [warp]) the warp's black and the
   departure town again: a Fly to the town the player stands in. *)
let same_town ~warp screen (p : S.press) =
  match p.buttons with
  | [ Wire.Start ] -> S.show screen ~at_ms:(p.at_ms + 100) (S.Start_menu 1)
  | [ Wire.Up; Wire.Left ] -> S.show screen ~at_ms:p.at_ms S.Overworld
  | [ Wire.A ] -> (
      match S.screen_at screen p.at_ms with
      | S.Start_menu _ -> S.show screen ~at_ms:(p.at_ms + 300) (S.Party 1)
      | S.Party _ -> S.show screen ~at_ms:(p.at_ms + 200) (S.Member_menu 0)
      | S.Member_menu _ -> S.show screen ~at_ms:(p.at_ms + 300) S.Overworld
      | S.Overworld ->
          S.show screen ~at_ms:(p.at_ms + 500) S.Black;
          S.show screen ~at_ms:(p.at_ms + 800) S.Overworld;
          if warp then (
            S.show screen ~at_ms:(p.at_ms + 3400) S.Black;
            S.show screen ~at_ms:(p.at_ms + 5900) S.Overworld)
      | _ -> ())
  | _ -> ()

let fly_same_town ~warp =
  let plan =
    {
      Fly.town =
        Option.get
          (Fly_towns.find (Result.get_ok (Fly_towns.load ())) "PewterCity");
      slot = 3;
      from_cell = None;
    }
  in
  (* The member's menu lists FLY alone (its text has no scripted frame). *)
  let read_menu () = Some { Member_menu_moves.field_moves = [ Some "fly" ] } in
  S.run
    (S.create ~react:(same_town ~warp) ())
    (fun () -> Fly.fly ~log:ignore ~read_menu plan)

let tests =
  [
    ( "the screen left the departure town: landed" >:: fun _ ->
      verdict ~warp_faded:false ~left:true ~past_deadline:false Landed );
    ( "the warp's fade seen, the screen as before: landed" >:: fun _ ->
      verdict ~warp_faded:true ~left:false ~past_deadline:false Landed );
    ( "neither yet: look again" >:: fun _ ->
      verdict ~warp_faded:false ~left:false ~past_deadline:false Look_again );
    ( "neither by the landing's time: no landing" >:: fun _ ->
      verdict ~warp_faded:false ~left:false ~past_deadline:true No_landing );
    ( "a Fly to the departure town lands" >:: fun _ ->
      assert_that (fly_same_town ~warp:true) is_ok );
    ( "the fly map closing onto it with no warp: fly_no_landing" >:: fun _ ->
      assert_that
        (fly_same_town ~warp:false)
        (is_error_and_holds
           (match_cause
              ~code:(equal_to ~printer:Fun.id "fly_no_landing")
              ~detail:__ ~repeats:__)) );
  ]

let () = run_test_tt_main ("fly_landing" >::: tests)
