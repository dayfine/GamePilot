(* pc_withdraw's ["holding"]: by default a box Pokémon holding an item is
   passed; ["anything"] takes it too (a Shellder withdrawn only to evolve can
   hold a Pearl). The args as decoded, and the presses the steps make on a
   made-up box. *)

open OUnit2
open Matchers
open Frlg_actions
module P = Pc_withdraw_steps

type holding = P.holding = Nothing | Anything [@@deriving show]

type pick = P.pick = { species : string option; holding : holding }
[@@deriving show]

type press = Pc_deposit_steps.press =
  | A
  | B
  | Up
  | Down
  | Left
  | Right
  | Box_title
  | Box_left
  | Box_right
  | Wait
  | Done
  | Fail of string
[@@deriving show]

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let picks json =
  match
    Action_requests.decode
      (Result.get_ok (Mart_plan.load ()))
      "pc_withdraw" (obj json)
  with
  | Ok (Pc_withdraw { picks; _ }) -> Ok picks
  | Ok other -> Error (Action_requests.to_string other)
  | Error c -> Error (Pokemon_engine.Failure.cause_to_string c)

let picks_equal = equal_to ~printer:[%show: pick list]

let decoding =
  [
    ( "no holding: holding nothing" >:: fun _ ->
      assert_that
        (picks {|{"species": "shellder"}|})
        (is_ok_and_holds
           (picks_equal [ { species = Some "shellder"; holding = Nothing } ]))
    );
    ( "holding anything, for each species" >:: fun _ ->
      assert_that
        (picks {|{"species": ["shellder", "pikachu"], "holding": "anything"}|})
        (is_ok_and_holds
           (picks_equal
              [
                { species = Some "shellder"; holding = Anything };
                { species = Some "pikachu"; holding = Anything };
              ])) );
    ( "another holding is refused" >:: fun _ ->
      assert_that
        (picks {|{"species": "shellder", "holding": "pearl"}|})
        is_error );
  ]

let look ?species ?panel_empty ?holds_item screen : P.look =
  {
    view = { screen; cursor = None };
    label = None;
    species;
    panel_empty;
    holds_item;
  }

(* At the box's first slot, the PC opened. *)
let to_box =
  [
    look Overworld;
    look Text;
    {
      (look Pc_list) with
      view = { screen = Pc_list; cursor = Some 0 };
      label = Some "BILL'S PC";
    };
    look Text;
    {
      (look Storage_menu) with
      view = { screen = Storage_menu; cursor = Some 0 };
      label = Some P.withdraw_row;
    };
  ]

let holding_pearl =
  look Overworld ~species:"shellder" ~panel_empty:false ~holds_item:true

let holding_nothing =
  look Overworld ~species:"shellder" ~panel_empty:false ~holds_item:false

(* The presses for the looks after the box opens. *)
let presses start looks =
  let _, out =
    List.fold_left
      (fun (t, out) l ->
        let t, p = P.next t l in
        (t, p :: out))
      (start, []) (to_box @ looks)
  in
  List.filteri (fun i _ -> i >= List.length to_box) (List.rev out)

let presses_equal = equal_to ~printer:[%show: press list]
let start holding = P.start_for_all [ P.of_species ~holding "shellder" ]

let walking =
  [
    ( "holding nothing: a Shellder with a Pearl is passed" >:: fun _ ->
      assert_that
        (presses (start Nothing) [ holding_pearl; holding_nothing ])
        (presses_equal [ Right; A ]) );
    ( "holding anything: the Shellder with a Pearl is taken" >:: fun _ ->
      assert_that
        (presses (start Anything) [ holding_pearl ])
        (presses_equal [ A ]) );
    ( "holding anything: an unread item line is looked at again" >:: fun _ ->
      assert_that
        (presses (start Anything)
           [ look Overworld ~species:"shellder" ~panel_empty:false ])
        (presses_equal [ Wait ]) );
  ]

let () = run_test_tt_main ("pc withdraw holding" >::: decoding @ walking)
