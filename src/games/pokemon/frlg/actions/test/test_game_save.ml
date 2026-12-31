(* Game_save.save and Game_save.save_game on a strict Scripted_screen fake that
   delivers only currently subscribed probe IDs on every frame, so any missing
   probe subscription fails the save instead of reading leaked fixture probes. *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen
module T = Grid_sim_fixtures.Screen_timeline

let strict_game : S.screen T.game =
  {
    S.game with
    probes =
      (fun ~subscribed screen ->
        List.filter
          (fun (id, _) -> List.mem id subscribed)
          (S.game.probes ~subscribed screen));
  }

(* START opens the menu on row 1, B closes it; A on SAVE asks YES/NO twice
   (save and overwrite), then shows the saving text and returns to overworld. *)
let save_react () =
  let asked = ref 0 in
  fun screen (p : S.press) ->
    let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
    match (p.buttons, S.screen_at screen p.at_ms) with
    | [ Wire.Start ], _ -> show 100 (S.Start_menu 1)
    | [ Wire.B ], S.Start_menu _ -> show 100 S.Overworld
    | [ Wire.A ], (S.Start_menu _ | S.Question) when !asked < 2 ->
        incr asked;
        show 100 S.Dialog;
        show 400 S.Question
    | [ Wire.A ], S.Question ->
        show 100 S.Dialog;
        show 2100 S.Overworld
    | _ -> ()

(* Runs [f] under [strict_game] and records every probe ID passed to Subscribe. *)
let run_strict f =
  let subscribed_history = ref [] in
  let screen = T.create ~game:strict_game ~react:(save_react ()) () in
  let spy () =
    Effect.Deep.try_with f ()
      {
        effc =
          (fun (type a) (eff : a Effect.t) ->
            match eff with
            | Effects.Subscribe ps ->
                Some
                  (fun (k : (a, _) Effect.Deep.continuation) ->
                    let ids = List.map (fun (p : Wire.probe_spec) -> p.id) ps in
                    subscribed_history := !subscribed_history @ ids;
                    Effect.Deep.continue k (Effects.subscribe ps))
            | _ -> None);
      }
  in
  let result = T.run screen spy in
  (result, !subscribed_history, screen.subscribed)

let yes_no_ids =
  List.map (fun (p : Wire.probe_spec) -> p.id) Frlg_readers.Dialog.yes_no_probes

let count_of id ids = List.length (List.filter (String.equal id) ids)

let assert_yes_no_subscribed_once history =
  List.iter
    (fun id ->
      assert_that (count_of id history) (equal_to ~printer:string_of_int 1))
    yes_no_ids

let tests =
  [
    ( "Heal_and_save.save under Menu_input.run subscribes yes_no probes"
    >:: fun _ ->
      let result, history, leftover =
        run_strict (fun () -> Menu_input.run (Heal_and_save.save ~log:ignore))
      in
      assert_that result is_ok;
      assert_yes_no_subscribed_once history;
      assert_that leftover (equal_to ~printer:[%show: string list] []) );
    ( "Game_save.save under Menu_input.run subscribes yes_no probes" >:: fun _ ->
      let result, history, leftover =
        run_strict (fun () -> Menu_input.run (Game_save.save ~log:ignore))
      in
      assert_that result is_ok;
      assert_yes_no_subscribed_once history;
      assert_that leftover (equal_to ~printer:[%show: string list] []) );
    ( "Game_save.save_game subscribes yes_no probes once without duplicating"
    >:: fun _ ->
      let result, history, leftover =
        run_strict (fun () -> Game_save.save_game ~log:ignore ())
      in
      assert_that result is_ok;
      assert_yes_no_subscribed_once history;
      assert_that leftover (equal_to ~printer:[%show: string list] []) );
  ]

let () = run_test_tt_main ("game_save" >::: tests)
