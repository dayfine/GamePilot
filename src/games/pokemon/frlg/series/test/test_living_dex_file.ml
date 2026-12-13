(* Living_dex_file: the living dex a census shows, slot by slot, and
   Census_after_pass keeping it with the census after a pass whose deposits
   are known. Files go to a temporary folder. *)

open OUnit2
open Matchers
open Frlg_series
module E = Frlg_actions.Box_census_steps
module L = Frlg_actions.Census_ledger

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

let describe (r : Living_dex_file.row) =
  Printf.sprintf "%s: %s%s%s" r.species
    (Option.value r.there ~default:"empty")
    (match r.shiny with
    | Some true -> " shiny"
    | Some false -> " plain"
    | None -> "")
    (match r.waits with Some w -> ", waits " ^ w | None -> "")

let summary_text (s : Living_dex_file.summary) =
  Printf.sprintf "filled %d, waiting %d, empty %d, other %d, slots %d" s.filled
    s.waiting s.empty s.other s.slots

let text = equal_to ~printer:Fun.id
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

let suite =
  "living_dex_file"
  >::: [
         ( "one row per living-dex slot, Boxes 5-12" >:: fun _ ->
           assert_that
             (summary_text (Living_dex_file.summary (file census)))
             (text "filled 2, waiting 1, empty 211, other 1, slots 215") );
         ( "a shiny Machoke in Machamp's slot waits for a link trade"
         >:: fun _ ->
           assert_that
             (describe (row (file census) 10 7))
             (text "machamp: machoke shiny, waits link trade") );
         ( "a plain one does not wait" >:: fun _ ->
           assert_that
             (describe (row (file census) 8 15))
             (text "pidgey: pidgey plain") );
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
       ]

let () = run_test_tt_main suite
