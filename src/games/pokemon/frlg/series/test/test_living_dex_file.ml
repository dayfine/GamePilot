(* Living_dex_file: the living dex a census shows, slot by slot, and
   Census_after_pass keeping it with the census after a pass whose deposits
   are known. Files go to a temporary folder. *)

open OUnit2
open Matchers
open Frlg_series
module E = Frlg_actions.Box_census_steps
module L = Frlg_actions.Census_ledger
module D = Frlg_checkpoints.Box_deposits

let mon ?shiny box position species : E.entry =
  {
    box;
    walked = box - 1;
    slot = position;
    position;
    species = Some species;
    shiny;
  }

let order = Frlg_actions.Text_data.species_names ()
let save = Census_cache.Console "B"
let evolutions = Result.get_ok (Frlg_actions.Living_dex_evolutions.load ())

let trades =
  match Dex_needs.load_ledger () with
  | Ok ledger -> Living_dex_file.trade_steps ledger
  | Error e -> failwith e

(* Bulbasaur #1 at Box 8 pos 0, Machamp #68 at Box 10 pos 7, Raikou at Box 6
   pos 24, a plain Pidgey #16 at Box 8 pos 15, and a Rattata in Box 1. *)
let census =
  [
    mon ~shiny:true 8 0 "bulbasaur";
    mon ~shiny:true 10 7 "machoke";
    mon ~shiny:true 6 24 "raikou";
    mon ~shiny:false 8 15 "pidgey";
    mon ~shiny:true 1 0 "rattata";
  ]

let file entries =
  Living_dex_file.of_entries ~trades order ~save ~updated_at:"t" ~from:"f"
    entries

let row t box pos =
  List.find
    (fun (r : Living_dex_file.row) -> r.box = box && r.pos = pos)
    t.Living_dex_file.rows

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

type summary = Living_dex_file.summary = {
  filled : int;
  waiting : int;
  borrowed : int;
  empty : int;
  other : int;
  slots : int;
}
[@@deriving test_matcher, show]

let count n = equal_to ~printer:string_of_int n

let counts ~filled ~waiting ~borrowed ~empty ~other ~slots =
  match_summary ~filled:(count filled) ~waiting:(count waiting)
    ~borrowed:(count borrowed) ~empty:(count empty) ~other:(count other)
    ~slots:(count slots)

let holds ~there ~shiny ~waits ~status species =
  match_row ~box:__ ~pos:__
    ~species:(equal_to ~printer:Fun.id species)
    ~there:(equal_to ~printer:[%show: string option] there)
    ~shiny:(equal_to ~printer:[%show: bool option] shiny)
    ~waits:(equal_to ~printer:[%show: string option] waits)
    ~status:(equal_to ~printer:show_status status)

module B = Living_dex_borrowed

(* Ditto #132: Box 12 pos 11. *)
let ditto_at = (12, 11)

let borrowed_file entries borrowed =
  Living_dex_file.of_entries ~trades ~borrowed order ~save ~updated_at:"t"
    ~from:"f" entries

let settle entries borrowed =
  let t = borrowed_file entries [] in
  B.settle
    ~filled:(fun s ->
      List.exists
        (fun (r : Living_dex_file.row) ->
          r.species = s && r.status = Living_dex_file.Filled)
        t.rows)
    entries borrowed

let entries t = equal_to ~printer:[%show: (string * where) list] t
let with_dir f = f (Filename.temp_dir "living_dex_file_" "")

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

let catch_and_store species =
  plan
    [
      {|{"id": "c", "kind": "game_action", "action": "wild_rng", "args": {}}|};
      Printf.sprintf
        {|{"id": "d", "kind": "game_action", "action": "pc_deposit",
           "args": {"species": ["%s"], "to": "living_dex"}}|}
        species;
    ]

let update dir p =
  Census_after_pass.update ~cache_dir:dir save ~id:"t" ~partial:false
    ~options:Run_options.none p

let kept_census dir =
  match Census_cache.fresh ~dir save with
  | Some f -> Census_cache.load f
  | None -> Error "no fresh census"

let living_dex_json dir =
  Repo_io.Json_file.read
    (Living_dex_file.path ~dir:(Filename.concat dir "dex") save)

let field name = function
  | `Assoc fields -> List.assoc_opt name fields
  | _ -> None

(* Census_after_pass.apply_deposits of one RNG catch stored with
   living_dex_if_free: where it lands, or why the census cannot know. *)
let if_free ?(census = census) species =
  let d : Frlg_checkpoints.Box_deposits.deposit =
    {
      species;
      target = Frlg_actions.Deposit_target.Living_dex_if_free;
      shiny = Some true;
      caught = true;
    }
  in
  Result.map
    (List.filter_map (fun (e : E.entry) ->
         if e.species = Some species then Some (e.box, e.position) else None))
    (Census_after_pass.apply_deposits order evolutions [ d ] census)

(* A census kept and its living dex written, then rounds of plan [p] passed:
   whether the census is still fresh and the living dex not stale. *)
let after_rounds p =
  with_dir (fun dir ->
      ignore (Census_cache.store ~dir save (L.to_census_json census));
      ignore
        (Living_dex_file.store
           ~dir:(Filename.concat dir "dex")
           save ~from:"f" census);
      Census_after_pass.after_rounds ~cache_dir:dir save ~partial:false
        ~options:Run_options.none p;
      ( Option.is_some (Census_cache.fresh ~dir save),
        Result.map (field "stale_since") (living_dex_json dir) ))

let save_and_grind =
  plan
    [
      {|{"id": "s", "kind": "game_action", "action": "save_game", "args": {}}|};
      {|{"id": "g", "kind": "game_action", "action": "grind", "args": {}}|};
    ]

(* Census_after_pass.apply_party_moves on [census] with a shiny Ditto and a plain
   Pidgeot in the party. *)
let with_party =
  census @ [ mon ~shiny:false (-1) 0 "pidgeot"; mon ~shiny:true (-1) 1 "ditto" ]

let party_species entries =
  List.filter_map
    (fun (e : E.entry) -> if e.box < 0 then e.species else None)
    entries

let party species =
  Matchers.field party_species (equal_to ~printer:[%show: string list] species)

let after_daycare moves borrowed =
  Census_after_pass.apply_party_moves moves (with_party, borrowed)

let withdrawal ?from species : D.withdrawal =
  {
    species;
    from =
      Option.map
        (fun (box, pos) -> { Frlg_actions.Living_dex_plan.box; pos })
        from;
  }

let withdrawn species =
  Census_after_pass.apply_withdrawals [ withdrawal species ] (census, [])

let pidgeys = [ mon ~shiny:false 8 15 "pidgey"; mon ~shiny:false 9 3 "pidgey" ]

let suite =
  "living_dex_file"
  >::: [
         ( "living_dex_if_free into an empty slot: the census places it"
         >:: fun _ ->
           assert_that (if_free "ekans")
             (is_ok_and_holds (equal_to [ (8, 22) ])) );
         ( "living_dex_if_free whose slot was held: its next stage's slot"
         >:: fun _ ->
           assert_that
             (if_free
                ~census:(mon ~shiny:true 6 27 "larvitar" :: census)
                "larvitar")
             (is_ok_and_holds (equal_to [ (6, 27); (6, 28) ])) );
         ( "living_dex_if_free whose slots were all held: the census cannot know"
         >:: fun _ ->
           assert_that (if_free "raikou")
             (is_error_and_holds
                (equal_to ~printer:Fun.id
                   "raikou: its slots were filled, so the PC chose the box")) );
         ( "one row per living-dex slot, Boxes 5-12" >:: fun _ ->
           assert_that
             (Living_dex_file.summary (file census))
             (counts ~filled:2 ~waiting:1 ~borrowed:0 ~empty:211 ~other:1
                ~slots:215) );
         ( "a borrowed Ditto at the Day Care counts as owned, not empty"
         >:: fun _ ->
           let t = borrowed_file census [ ("ditto", B.Daycare) ] in
           assert_that (row t (fst ditto_at) (snd ditto_at)).status
             (equal_to ~printer:show_status (Borrowed Daycare));
           assert_that
             (Living_dex_file.summary t)
             (counts ~filled:2 ~waiting:1 ~borrowed:1 ~empty:210 ~other:1
                ~slots:215) );
         ( "a shiny left at the Day Care is borrowed there, out of the party"
         >:: fun _ ->
           assert_that
             (after_daycare [ D.Leaves [ "ditto" ] ] [])
             (is_ok_and_holds
                (pair (party [ "pidgeot" ]) (entries [ ("ditto", Daycare) ])))
         );
         ( "a plain one left is not borrowed" >:: fun _ ->
           assert_that
             (Result.map snd (after_daycare [ D.Leaves [ "pidgeot" ] ] []))
             (is_ok_and_holds (entries [])) );
         ( "a shiny taken back is borrowed in the party, at its end" >:: fun _ ->
           assert_that
             (after_daycare [ D.Leaves [ "ditto" ]; D.Takes "ditto" ] [])
             (is_ok_and_holds
                (pair
                   (party [ "pidgeot"; "ditto" ])
                   (entries [ ("ditto", Party) ]))) );
         ( "a species swapped to slot 1 trades rows with its first member"
         >:: fun _ ->
           assert_that
             (after_daycare [ D.Swaps_to ("ditto", 1) ] [])
             (is_ok_and_holds
                (pair (party [ "ditto"; "pidgeot" ]) (entries []))) );
         ( "two slots swapped trade rows" >:: fun _ ->
           assert_that
             (Result.map fst (after_daycare [ D.Swaps (2, 1) ] []))
             (is_ok_and_holds (party [ "ditto"; "pidgeot" ])) );
         ( "a swap past the party's end is not known" >:: fun _ ->
           assert_that (after_daycare [ D.Swaps (1, 4) ] []) is_error );
         ( "a swap of a species the party lacks is not known" >:: fun _ ->
           assert_that (after_daycare [ D.Swaps_to ("raikou", 1) ] []) is_error
         );
         ( "a pass swapping a species to the lead keeps both files" >:: fun _ ->
           with_dir (fun dir ->
               ignore
                 (Census_cache.store ~dir save (L.to_census_json with_party));
               let p =
                 plan
                   [
                     {|{"id": "s", "kind": "game_action", "action": "party_swap",
                        "args": {"species": "ditto", "target_slot": 1}}|};
                   ]
               in
               assert_that (update dir p) is_ok;
               assert_that
                 (Result.map
                    (List.filter_map (fun (e : E.entry) ->
                         if e.box < 0 then e.species else None))
                    (kept_census dir))
                 (is_ok_and_holds
                    (equal_to ~printer:[%show: string list]
                       [ "ditto"; "pidgeot" ]));
               assert_that
                 (Result.map (field "stale_since") (living_dex_json dir))
                 (is_ok_and_holds (equal_to (Some `Null)))) );
         ( "a member left that the census's party lacks is not known"
         >:: fun _ ->
           assert_that (after_daycare [ D.Leaves [ "blastoise" ] ] []) is_error
         );
         ( "a pass leaving a shiny at the Day Care keeps its slot owned"
         >:: fun _ ->
           with_dir (fun dir ->
               ignore
                 (Census_cache.store ~dir save (L.to_census_json with_party));
               let p =
                 plan
                   [
                     {|{"id": "l", "kind": "game_action", "action": "daycare_leave",
                        "args": {"species": ["ditto"]}}|};
                   ]
               in
               assert_that (update dir p) is_ok;
               let dex = Filename.concat dir "dex" in
               assert_that (B.load ~dir:dex save)
                 (is_ok_and_holds (entries [ ("ditto", Daycare) ]));
               assert_that
                 (Result.map (field "stale_since") (living_dex_json dir))
                 (is_ok_and_holds (equal_to (Some `Null)))) );
         ( "a shiny withdrawn from its one slot is borrowed in the party"
         >:: fun _ ->
           let raikou (es, _) =
             List.filter_map
               (fun (e : E.entry) ->
                 if e.species = Some "raikou" then Some (e.box, e.shiny)
                 else None)
               es
           in
           assert_that
             (Result.map raikou (withdrawn "raikou"))
             (is_ok_and_holds (equal_to [ (-1, Some true) ]));
           assert_that
             (Result.map snd (withdrawn "raikou"))
             (is_ok_and_holds (entries [ ("raikou", Party) ])) );
         ( "a plain one withdrawn is not borrowed" >:: fun _ ->
           assert_that
             (Result.map snd (withdrawn "pidgey"))
             (is_ok_and_holds (entries [])) );
         ( "a species no box slot holds is not known" >:: fun _ ->
           assert_that (withdrawn "ekans") is_error );
         ( "a species two box slots hold is not known" >:: fun _ ->
           assert_that
             (Census_after_pass.apply_withdrawals
                [ withdrawal "pidgey" ]
                (census @ pidgeys, []))
             is_error );
         ( "two copies: the named slot's taken, it then takes the evolution"
         >:: fun _ ->
           let two = census @ [ mon ~shiny:true 8 17 "pidgey" ] in
           let after =
             Census_after_pass.apply_withdrawals
               [ withdrawal ~from:(8, 17) "pidgey" ]
               (two, [])
           in
           let census = Result.fold ~ok:fst ~error:(fun _ -> []) after in
           assert_that
             (List.filter_map
                (fun (e : E.entry) ->
                  if e.species = Some "pidgey" then Some (e.box, e.position)
                  else None)
                census)
             (equal_to [ (8, 15); (-1, 0) ]);
           assert_that (Result.map snd after)
             (is_ok_and_holds (entries [ ("pidgey", Party) ]));
           assert_that
             (if_free ~census "pidgeot")
             (is_ok_and_holds (equal_to [ (8, 17) ])) );
         ( "a named slot holding another species is not known" >:: fun _ ->
           assert_that
             (Census_after_pass.apply_withdrawals
                [ withdrawal ~from:(8, 0) "pidgey" ]
                (census, []))
             is_error );
         ( "a named slot empty in the census is not known" >:: fun _ ->
           assert_that
             (Census_after_pass.apply_withdrawals
                [ withdrawal ~from:(8, 17) "pidgey" ]
                (census, []))
             is_error );
         ( "a box slot not read may hold it" >:: fun _ ->
           let unread : E.entry =
             { (mon 9 3 "x") with species = None; shiny = None }
           in
           assert_that
             (Census_after_pass.apply_withdrawals
                [ withdrawal "raikou" ]
                (unread :: census, []))
             is_error );
         ( "borrow and give back" >:: fun _ ->
           let t =
             B.borrow "ditto" B.Daycare (B.borrow "blastoise" B.Daycare [])
           in
           assert_that t
             (entries [ ("blastoise", Daycare); ("ditto", Daycare) ]);
           assert_that (B.give_back "ditto" t)
             (entries [ ("blastoise", Daycare) ]);
           assert_that
             (B.borrow "ditto" B.Party t)
             (entries [ ("blastoise", Daycare); ("ditto", Party) ]) );
         ( "a census keeps a borrowed entry it does not find" >:: fun _ ->
           assert_that
             (settle census [ ("ditto", B.Daycare) ])
             (entries [ ("ditto", Daycare) ]) );
         ( "a census finding it in the party moves it there" >:: fun _ ->
           assert_that
             (settle
                (mon ~shiny:true (-1) 1 "ditto" :: census)
                [ ("ditto", B.Daycare) ])
             (entries [ ("ditto", Party) ]) );
         ( "a census finding it back in its slot clears it" >:: fun _ ->
           with_dir (fun dir ->
               let census =
                 mon ~shiny:true (fst ditto_at) (snd ditto_at) "ditto" :: census
               in
               ignore (B.store ~dir save [ ("ditto", B.Daycare) ]);
               assert_that
                 (Living_dex_file.store ~dir save ~from:"f" census)
                 is_ok;
               assert_that (B.load ~dir save) (is_ok_and_holds (entries []))) );
         ( "the borrowed file reads back" >:: fun _ ->
           let t = [ ("blastoise", B.Daycare); ("ditto", B.Party) ] in
           assert_that
             (B.of_json ~where:"" (B.to_json t))
             (is_ok_and_holds (entries t)) );
         ( "a shiny Machoke in Machamp's slot waits for a link trade"
         >:: fun _ ->
           assert_that
             (row (file census) 10 7)
             (holds ~there:(Some "machoke") ~shiny:(Some true)
                ~waits:(Some Living_dex_file.link_trade) ~status:Waiting
                "machamp") );
         ( "a plain one does not wait" >:: fun _ ->
           assert_that
             (row (file census) 8 15)
             (holds ~there:(Some "pidgey") ~shiny:(Some false) ~waits:None
                ~status:Other "pidgey") );
         ( "the ledger's trade evolutions, Boxes 5-7 too" >:: fun _ ->
           List.iter
             (fun pair -> assert_that (List.mem pair trades) (equal_to true))
             [
               ("machamp", "machoke");
               ("gengar", "haunter");
               ("kingdra", "seadra");
               ("scizor", "scyther");
               ("porygon2", "porygon");
             ] );
         ( "a pass storing an RNG catch in its slot keeps the census fresh"
         >:: fun _ ->
           with_dir (fun dir ->
               ignore (Census_cache.mark_pass ~dir save);
               Unix.sleepf 0.01;
               ignore (Census_cache.store ~dir save (L.to_census_json census));
               assert_that (update dir (catch_and_store "ekans")) is_ok;
               let ekans =
                 Result.map
                   (List.filter (fun (e : E.entry) -> e.species = Some "ekans"))
                   (kept_census dir)
               in
               assert_that
                 (Result.map
                    (List.map (fun (e : E.entry) ->
                         (e.box, e.position, e.shiny)))
                    ekans)
                 (is_ok_and_holds (equal_to [ (8, 22, Some true) ]));
               assert_that
                 (Result.map (field "stale_since") (living_dex_json dir))
                 (is_ok_and_holds (equal_to (Some `Null)))) );
         ( "a pass with a deposit to no slot marks both stale" >:: fun _ ->
           with_dir (fun dir ->
               ignore (Census_cache.store ~dir save (L.to_census_json census));
               ignore
                 (Living_dex_file.store
                    ~dir:(Filename.concat dir "dex")
                    save ~from:"f" census);
               let p =
                 plan
                   [
                     {|{"id": "d", "kind": "game_action", "action": "pc_deposit",
                        "args": {"species": ["ekans"]}}|};
                   ]
               in
               Census_after_pass.after_pass ~cache_dir:dir save ~id:"t"
                 ~partial:false ~options:Run_options.none p;
               assert_that (Census_cache.fresh ~dir save) (equal_to None);
               assert_that
                 (Result.map
                    (fun j ->
                      Option.is_some
                        (Option.bind (field "stale_since" j) (function
                          | `String s -> Some s
                          | _ -> None)))
                    (living_dex_json dir))
                 (is_ok_and_holds (equal_to true))) );
         ( "rounds of a plan that changes no box keep both" >:: fun _ ->
           let fresh, stale = after_rounds save_and_grind in
           assert_that fresh (equal_to true);
           assert_that stale (is_ok_and_holds (equal_to (Some `Null))) );
         ( "rounds that deposit mark both stale" >:: fun _ ->
           let fresh, stale = after_rounds (catch_and_store "ekans") in
           assert_that fresh (equal_to false);
           assert_that
             (Result.map (fun s -> s <> Some `Null) stale)
             (is_ok_and_holds (equal_to true)) );
         ( "rounds of a plan that withdraws mark both stale" >:: fun _ ->
           let fresh, _ =
             after_rounds
               (plan
                  [
                    {|{"id": "w", "kind": "game_action", "action": "pc_withdraw",
                       "args": {"species": "ekans"}}|};
                  ])
           in
           assert_that fresh (equal_to false) );
       ]

let () = run_test_tt_main suite
