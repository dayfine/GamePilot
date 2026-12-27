(* The Pokédex left open by a failed step: B out of every page, and the
   overworld believed only once START opened its menu there. Every page here
   shows the overworld's picture, so the picture alone proves nothing. *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen

type cause = Pokemon_engine.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher, show]

let is_int = equal_to ~printer:string_of_int
let picture_ms = 300

(* How many screens are open over the overworld: 1 is the Start menu. *)
let picture depth = if depth = 1 then S.Start_menu 0 else S.Overworld

(* [stuck]: a page that takes no B. *)
let game ~depth ~stuck =
  let react screen (p : S.press) =
    let next =
      match p.buttons with
      | [ Wire.B ] when not stuck -> max 0 (!depth - 1)
      | [ Wire.Start ] when !depth = 0 -> 1
      | [ Wire.Start ] when !depth = 1 -> 0
      | _ -> !depth
    in
    if next <> !depth then (
      depth := next;
      S.show screen ~at_ms:(p.at_ms + picture_ms) (picture next))
  in
  S.create ~react ()

let backed_out ?(stuck = false) opened =
  let depth = ref opened in
  let result =
    S.run (game ~depth ~stuck) (fun () -> Pokedex_back_out.run ~log:ignore)
  in
  (result, !depth)

let closes name opened =
  name >:: fun _ -> assert_that (backed_out opened) (pair is_ok (is_int 0))

let read_failed = Error (Pokemon_engine.Failure.cause "no_start_menu" "late")

(* The route after a step that failed with [opened] screens up. *)
let route_after ?(stuck = false) opened read =
  let depth = ref opened in
  let route =
    S.run (game ~depth ~stuck) (fun () ->
        Roamer_area.or_back_out ~log:ignore read)
  in
  (route, !depth)

let not_closed () =
  is_error_and_holds
    (match_cause
       ~code:(equal_to ~printer:Fun.id "pokedex_not_closed")
       ~detail:__ ~repeats:__)

let tests =
  [
    closes "from the AREA page" 5;
    closes "from the contents" 2;
    closes "from the Start menu" 1;
    closes "from the overworld" 0;
    ( "a page that stays: pokedex_not_closed" >:: fun _ ->
      assert_that (backed_out ~stuck:true 3) (pair (not_closed ()) (is_int 3))
    );
    ( "a failed lookup is no route, in the overworld" >:: fun _ ->
      assert_that
        (route_after 2 read_failed)
        (pair (is_ok_and_holds is_none) (is_int 0)) );
    ( "a failed lookup that stays open is an error" >:: fun _ ->
      assert_that
        (route_after ~stuck:true 2 read_failed)
        (pair (not_closed ()) (is_int 2)) );
    ( "a route read is passed on" >:: fun _ ->
      assert_that
        (fst (route_after 0 (Ok (Ok (Some 7)))))
        (is_ok_and_holds (is_some_and (is_int 7))) );
    ( "a page that did not read is no route" >:: fun _ ->
      assert_that
        (fst (route_after 0 (Ok (Error "no row"))))
        (is_ok_and_holds is_none) );
  ]

let () = run_test_tt_main ("pokedex_back_out" >::: tests)
