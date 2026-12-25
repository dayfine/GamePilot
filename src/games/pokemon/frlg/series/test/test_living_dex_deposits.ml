(* Living_dex_deposits: a pass's deposits recorded in the living dex file when
   no kept census stands for the boxes, through Census_after_pass.after_pass.
   Files go to a temporary folder. *)

open OUnit2
open Matchers
open Frlg_series
module E = Frlg_actions.Box_census_steps
module F = Living_dex_file
module B = Living_dex_borrowed

type where = Living_dex_borrowed.where = Daycare | Party [@@deriving show]

type status = Living_dex_file.status =
  | Filled
  | Waiting
  | Borrowed of where
  | Empty
  | Other
[@@deriving show]

type row = Living_dex_file.row = {
  box : int;
  pos : int;
  species : string;
  there : string option;
  shiny : bool option;
  waits : string option;
  status : status;
}
[@@deriving test_matcher, show]

let save = Census_cache.Console "B"

let mon ?shiny box position species : E.entry =
  {
    box;
    walked = box - 1;
    slot = position;
    position;
    species = Some species;
    level = None;
    shiny;
  }

(* Bulbasaur #1 and a shiny Larvitar in its own slot (Box 6 pos 27). *)
let census =
  [ mon ~shiny:true 8 0 "bulbasaur"; mon ~shiny:true 6 27 "larvitar" ]

let plan events =
  match
    Frlg_checkpoints.Plan_file.decode ~source:"test"
      (Yojson.Safe.from_string
         (Printf.sprintf
            {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
              "checkpoint": {"id": "t", "title": "T", "events": [%s]},
              "execution": {"menu": "full"}}|}
            (String.concat ", " events)))
  with
  | Ok p -> p
  | Error e -> failwith e

let catch =
  {|{"id": "c", "kind": "game_action", "action": "wild_rng", "args": {}}|}

let deposit ?(id = "d") species target =
  Printf.sprintf
    {|{"id": "%s", "kind": "game_action", "action": "pc_deposit",
       "args": {"species": ["%s"], "to": %s}}|}
    id species target

(* A living dex file kept from [census] (and [borrowed]) but no kept census,
   [stale] or not, then a pass of [events]: the file after it, and the
   borrowed shinies. *)
let after_pass ?(stale = false) ?(borrowed = []) events =
  let dir = Filename.temp_dir "living_dex_deposits_" "" in
  let dex = Filename.concat dir "dex" in
  ignore (B.store ~dir:dex save borrowed);
  ignore (F.store ~dir:dex save ~from:"f" census);
  if stale then ignore (F.mark_stale ~dir:dex save);
  Census_after_pass.after_pass ~cache_dir:dir save ~id:"t" ~partial:false
    ~options:Run_options.none (plan events);
  match (F.load ~dir:dex save, B.load ~dir:dex save) with
  | Ok (Some t), Ok b -> (t, b)
  | Ok None, _ -> failwith "no living dex file"
  | Error e, _ | _, Error e -> failwith e

let row (t : F.t) box pos =
  match
    List.find_opt (fun (r : F.row) -> r.box = box && r.pos = pos) t.rows
  with
  | Some r -> r
  | None -> failwith "no such row"

let slot_of species =
  match
    Frlg_actions.Living_dex_plan.living_dex_slot
      (Frlg_actions.Text_data.species_names ())
      species
  with
  | Some s -> (s.box, s.pos)
  | None -> failwith (species ^ ": no living-dex slot")

let show_opt = [%show: string option]

let holds there shiny status got =
  assert_that got
    (match_row ~box:__ ~pos:__ ~species:__ ~waits:__
       ~there:(equal_to ~printer:show_opt there)
       ~shiny:(equal_to ~printer:[%show: bool option] shiny)
       ~status:(equal_to ~printer:show_status status))

let is_stale (t : F.t) = t.stale_since <> None

let stale_is expected t =
  assert_that (is_stale t) (equal_to ~printer:string_of_bool expected)

let action ?(id = "a") name args =
  Printf.sprintf
    {|{"id": "%s", "kind": "game_action", "action": "%s", "args": %s}|} id name
    args

(* The shiny Larvitar from its own slot, as 00-parents-in takes a parent. *)
let withdraw_larvitar =
  action ~id:"w" "pc_withdraw"
    {|{"species": ["larvitar"], "from": [{"box": 6, "pos": 27}]}|}

let leave species =
  action ~id:"l" "daycare_leave"
    (Printf.sprintf {|{"species": [%s]}|}
       (String.concat ", " (List.map (Printf.sprintf "%S") species)))

let take ?(last = false) species =
  action ~id:("t-" ^ species) "daycare_take"
    (Printf.sprintf {|{"species": "%s", "last": %b}|} species last)

let borrowed_as species expected borrowed =
  assert_that
    (List.assoc_opt species borrowed)
    (equal_to ~printer:[%show: where option] expected)

let owned t = (F.summary t).filled + (F.summary t).borrowed

let lending_tests =
  [
    ( "a parent left at the Day Care is borrowed there" >:: fun _ ->
      let t, borrowed =
        after_pass [ withdraw_larvitar; leave [ "larvitar" ] ]
      in
      borrowed_as "larvitar" (Some B.Daycare) borrowed;
      holds None None (F.Borrowed B.Daycare) (row t 6 27);
      stale_is false t );
    ( "owned stays the same while the parent is out" >:: fun _ ->
      let t, _ = after_pass [ withdraw_larvitar; leave [ "larvitar" ] ] in
      assert_that (owned t) (equal_to ~printer:string_of_int 2) );
    ( "the Ditto with it is borrowed at the Day Care" >:: fun _ ->
      let _, borrowed =
        after_pass
          ~borrowed:[ ("ditto", B.Party) ]
          [ withdraw_larvitar; leave [ "larvitar"; "ditto" ] ]
      in
      borrowed_as "ditto" (Some B.Daycare) borrowed );
    ( "a parent taken back to its slot is given back" >:: fun _ ->
      let t, borrowed =
        after_pass
          ~borrowed:[ ("larvitar", B.Daycare) ]
          [ take "larvitar"; deposit "larvitar" {|"living_dex"|} ]
      in
      borrowed_as "larvitar" None borrowed;
      holds (Some "larvitar") None F.Filled (row t 6 27) );
    ( "a parent taken back, stored, withdrawn and left again is borrowed there"
    >:: fun _ ->
      let t, borrowed =
        after_pass
          ~borrowed:[ ("larvitar", B.Daycare) ]
          [
            take "larvitar";
            deposit "larvitar" {|"living_dex"|};
            withdraw_larvitar;
            leave [ "larvitar" ];
          ]
      in
      borrowed_as "larvitar" (Some B.Daycare) borrowed;
      holds None None (F.Borrowed B.Daycare) (row t 6 27);
      stale_is false t );
    ( "the Ditto taken back stays borrowed in the party" >:: fun _ ->
      let t, borrowed =
        after_pass
          ~borrowed:[ ("ditto", B.Daycare) ]
          [ take ~last:true "ditto" ]
      in
      borrowed_as "ditto" (Some B.Party) borrowed;
      let box, pos = slot_of "ditto" in
      holds None None (F.Borrowed B.Party) (row t box pos);
      stale_is false t );
    ( "another borrowed entry is kept" >:: fun _ ->
      let _, borrowed =
        after_pass
          ~borrowed:[ ("lapras", B.Party) ]
          [ withdraw_larvitar; leave [ "larvitar" ] ]
      in
      borrowed_as "lapras" (Some B.Party) borrowed );
    ( "a withdrawal from another slot marks the file stale" >:: fun _ ->
      let t, _ =
        after_pass
          [
            action "pc_withdraw"
              {|{"species": ["larvitar"], "from": [{"box": 6, "pos": 1}]}|};
          ]
      in
      stale_is true t );
    ( "a plain parent from Box 1 to the Day Care changes nothing" >:: fun _ ->
      let t, borrowed =
        after_pass
          [
            action "pc_withdraw"
              {|{"species": ["farfetchd"], "from": [{"box": 1, "pos": 9}]}|};
            leave [ "farfetchd" ];
          ]
      in
      stale_is false t;
      borrowed_as "farfetchd" None borrowed );
  ]

let suite =
  "living_dex_deposits"
  >::: [
         ( "a shiny caught and stored in its slot fills its row" >:: fun _ ->
           let t, _ =
             after_pass [ catch; deposit "scyther" {|"living_dex"|} ]
           in
           let box, pos = slot_of "scyther" in
           holds (Some "scyther") (Some true) F.Filled (row t box pos);
           stale_is false t;
           assert_that t.from (equal_to ~printer:Fun.id "pass of t") );
         ( "a borrowed shiny put back is filled, no longer borrowed" >:: fun _ ->
           let t, borrowed =
             after_pass
               ~borrowed:[ ("ditto", B.Daycare) ]
               [ deposit "ditto" {|"living_dex"|} ]
           in
           let box, pos = slot_of "ditto" in
           holds (Some "ditto") None F.Filled (row t box pos);
           assert_that (List.length borrowed)
             (equal_to ~printer:string_of_int 0) );
         ( "a stale file still records a deposit to a known slot" >:: fun _ ->
           let t, _ =
             after_pass ~stale:true
               [ catch; deposit "scyther" {|"living_dex"|} ]
           in
           let box, pos = slot_of "scyther" in
           holds (Some "scyther") (Some true) F.Filled (row t box pos);
           stale_is true t );
         ( "a deposit the plan does not place marks the file stale" >:: fun _ ->
           let t, _ =
             after_pass
               [
                 {|{"id": "d", "kind": "game_action", "action": "pc_deposit",
                    "args": {"species": ["scyther"]}}|};
               ]
           in
           let box, pos = slot_of "scyther" in
           holds None None F.Empty (row t box pos);
           stale_is true t );
         ( "a released box leaves every row and the file up to date" >:: fun _ ->
           let t, _ =
             after_pass
               [
                 {|{"id": "r", "kind": "game_action", "action": "release_box",
                    "args": {"throwaway": ["wooper"]}}|};
               ]
           in
           holds (Some "larvitar") (Some true) F.Filled (row t 6 27);
           stale_is false t );
         ( "the file reads back as written" >:: fun _ ->
           let t =
             F.of_entries
               ~borrowed:[ ("ditto", B.Party) ]
               (Frlg_actions.Text_data.species_names ())
               ~save ~updated_at:"u" ~from:"f" census
           in
           assert_that
             (F.of_json ~where:"" (F.to_json t))
             (is_ok_and_holds (equal_to t)) );
         "lending" >::: lending_tests;
       ]

let () = run_test_tt_main suite
