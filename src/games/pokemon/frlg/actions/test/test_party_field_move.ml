(* Party_field_move: the member found by reading each menu for the move, the
   given slot alone, and the failures. The fake game_steps stands for a party
   menu: each slot's field moves, recorded calls instead of presses. *)

open OUnit2
open Matchers
open Frlg_actions

type call = Open_party | Menu of int | Back | Choose of int | Effect

let menu moves = Some { Member_menu_moves.field_moves = moves }

(* A party of members, each its menu's field moves read ([None] for a menu
   not read at all). *)
let recorded ?(still_open = false) ?(field_effect = Ok ()) ~slot ~move party =
  let calls = ref [] in
  let note c = calls := c :: !calls in
  let fake_game_steps =
    {
      Party_field_move.open_party =
        (fun () ->
          note Open_party;
          Ok (List.length party));
      open_member_menu =
        (fun s ->
          note (Menu s);
          Ok (List.nth party (s - 1)));
      back_to_party =
        (fun () ->
          note Back;
          Ok ());
      choose_row =
        (fun r ->
          note (Choose r);
          Ok ());
      party_still_open = (fun () -> still_open);
      await_field_effect =
        (fun () ->
          note Effect;
          field_effect);
    }
  in
  let result = Party_field_move.use fake_game_steps ~move ~slot in
  (List.rev !calls, result)

let code r =
  Result.map_error (fun (c : Pokemon_engine.Failure.cause) -> c.code) r

let party =
  [
    menu [];
    menu [ Some "surf"; Some "strength"; Some "waterfall" ];
    menu [ Some "fly" ];
    menu [ Some "flash"; Some "cut"; Some "sweet-scent" ];
  ]

let args json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let slot_of json =
  code (Party_field_move.slot_of_args ~action:"cut_from_party" (args json))

let tests =
  [
    ( "the first member whose menu lists CUT, its row from SUMMARY" >:: fun _ ->
      assert_that
        (recorded ~slot:None ~move:"cut" party)
        (equal_to
           ( [
               Open_party;
               Menu 1;
               Back;
               Menu 2;
               Back;
               Menu 3;
               Back;
               Menu 4;
               Choose 2;
               Effect;
             ],
             Ok 4 )) );
    ( "a given slot: its menu alone" >:: fun _ ->
      assert_that
        (fst (recorded ~slot:(Some 4) ~move:"cut" party))
        (equal_to [ Open_party; Menu 4; Choose 2; Effect ]) );
    ( "a given slot without the move: no user, no other menu read" >:: fun _ ->
      assert_that
        (code (snd (recorded ~slot:(Some 2) ~move:"cut" party)))
        (equal_to (Error "no_field_move_user")) );
    ( "no member knows it: no user, after every menu" >:: fun _ ->
      let calls, result = recorded ~slot:None ~move:"dig" party in
      assert_that
        (List.length (List.filter (fun c -> c = Back) calls), code result)
        (equal_to (4, Error "no_field_move_user")) );
    ( "a menu not read stops the search" >:: fun _ ->
      assert_that
        (code (snd (recorded ~slot:None ~move:"cut" (None :: party))))
        (equal_to (Error "field_move_menu_unread")) );
    ( "a field move's name not read stops the search" >:: fun _ ->
      let unread = menu [ None ] in
      assert_that
        (code (snd (recorded ~slot:None ~move:"cut" (unread :: party))))
        (equal_to (Error "field_move_menu_unread")) );
    ( "the party still open after the row: the game refused it" >:: fun _ ->
      let calls, result =
        recorded ~still_open:true ~slot:(Some 4) ~move:"cut" party
      in
      assert_that
        (List.mem Effect calls, code result)
        (equal_to (false, Error "field_move_unavailable")) );
    ( "the effect's failure is the action's" >:: fun _ ->
      let stuck = Pokemon_engine.Failure.cause "settle_stuck" "no quiet" in
      assert_that
        (code
           (snd
              (recorded ~field_effect:(Error stuck) ~slot:None ~move:"cut" party)))
        (equal_to (Error "settle_stuck")) );
    ( "args: no slot" >:: fun _ ->
      assert_that (slot_of "{}") (equal_to (Ok None)) );
    ( "args: a slot" >:: fun _ ->
      assert_that (slot_of {|{"slot": 5}|}) (equal_to (Ok (Some 5))) );
    ( "args: slot 7 is bad" >:: fun _ ->
      assert_that (slot_of {|{"slot": 7}|}) (equal_to (Error "bad_args")) );
  ]

let () = run_test_tt_main ("party_field_move" >::: tests)
