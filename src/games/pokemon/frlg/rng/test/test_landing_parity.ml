(* Landing_parity: console B's wild Ditto misses (aimed at 2491, landed on
   2490 and 2492) lock the target search to even advances, a miss on the odd
   side frees it, the record's place in the calibration file (old files still
   read), and Wild_target.find keeping to the locked parity on the shiny Ekans
   seed table of test_wild_target. *)

open Frlg_rng
module C = Switch_rng_calibration
module P = Landing_parity

let show = function
  | None -> "none"
  | Some (r : P.t) ->
      Printf.sprintf "%s x%d, locked %s"
        (match r.parity with Even -> "even" | Odd -> "odd")
        r.misses
        (match P.locked (Some r) with
        | None -> "no"
        | Some Even -> "even"
        | Some Odd -> "odd")

let misses landings () =
  List.fold_left (fun r landed -> P.observe r ~aimed:2491 ~landed) None landings
  |> show

let json = Yojson.Safe.from_string

let decoded text () =
  match C.of_json (json text) with
  | Error e -> "error: " ^ e
  | Ok store -> (
      match C.find store ~console_id:"console-b" with
      | None -> "no console-b"
      | Some e ->
          Printf.sprintf "wild %s; static_talk %s"
            (show (C.landing_parity e Wild))
            (show (C.landing_parity e Static_talk)))

let v3_parity =
  {|{"version": 3, "consoles": {"console-b": {"boot_offset_ms": 754,
     "seed_shift": 0, "ingame_offsets": {"wild": -22},
     "landing_parity": {"wild": {"parity": "even", "misses": 13}},
     "updated_at": ""}}}|}

let round_trip () =
  match C.of_json (json v3_parity) with
  | Error e -> "error: " ^ e
  | Ok store ->
      Yojson.Safe.to_string (C.to_json store)
      |> json
      |> Yojson.Safe.Util.member "consoles"
      |> Yojson.Safe.Util.member "console-b"
      |> Yojson.Safe.Util.member "landing_parity"
      |> Yojson.Safe.to_string

let with_temp_path f =
  let path = Filename.temp_file "gp_landing_parity_" ".json" in
  Sys.remove path;
  let result = f path in
  if Sys.file_exists path then Sys.remove path;
  result

let recorded landings () =
  with_temp_path (fun path ->
      List.fold_left
        (fun acc landed ->
          Result.bind acc (fun _ ->
              C.record_landing ~path ~console_id:"console-b" Wild ~aimed:2491
                ~landed))
        (Ok C.empty_entry) landings
      |> Result.map (fun _ ->
             match C.load_console ~path ~console_id:"console-b" () with
             | Ok (Some e) -> show (C.landing_parity e Wild)
             | Ok None -> "no console-b"
             | Error e -> "error: " ^ e)
      |> Result.fold ~ok:Fun.id ~error:(fun e -> "error: " ^ e))

let route10 =
  {|{"grass": {"route_10": [
  {"species": "spearow", "minLevel": 16, "maxLevel": 16},
  {"species": "voltorb", "minLevel": 16, "maxLevel": 16},
  {"species": "ekans", "minLevel": 11, "maxLevel": 11},
  {"species": "ekans", "minLevel": 15, "maxLevel": 15},
  {"species": "spearow", "minLevel": 13, "maxLevel": 13},
  {"species": "voltorb", "minLevel": 14, "maxLevel": 14},
  {"species": "spearow", "minLevel": 17, "maxLevel": 17},
  {"species": "voltorb", "minLevel": 17, "maxLevel": 17},
  {"species": "voltorb", "minLevel": 14, "maxLevel": 14},
  {"species": "ekans", "minLevel": 13, "maxLevel": 13},
  {"species": "voltorb", "minLevel": 14, "maxLevel": 14},
  {"species": "ekans", "minLevel": 17, "maxLevel": 17}]}}|}

let sevii_table = "../../assets/rng_seeds_mgba_sevii_save.json"

(* The soonest shiny Ekans of the Route 10 save's seed table (its seeds are
   the Sevii table's plus 8), as in test_wild_target. *)
let ekans ?advance_parity () =
  match
    ( Encounters_database.of_json (json route10),
      Seeds_database.of_json (Yojson.Safe.from_file sevii_table) )
  with
  | Error e, _ | _, Error e -> "error: " ^ e
  | Ok db, Ok seeds -> (
      let c = List.hd seeds.columns in
      let shifted = Array.map (fun s -> (s + 8) land 0xffff) c.seeds in
      match Encounters_database.slots db ~kind:"grass" ~location:"route_10" with
      | None -> "no route_10"
      | Some slots ->
          Wild_target.find ?advance_parity Rng_timings.mgba ~delays:seeds.delays
            ~seeds:shifted slots ~species:"ekans" ~tid_xor_sid:(33002 lxor 9011)
            ~min_advance:900 ~max_advance:4000
          |> Option.fold ~none:"none" ~some:(fun t ->
                 Printf.sprintf "seed %04X, advance %d" t.Wild_target.seed
                   t.advance))

let () =
  Table_test.run "landing_parity"
    [
      {
        name = "one even landing off an odd aim: recorded, not locked";
        input = misses [ 2490 ];
        expectation = "even x1, locked no";
      };
      {
        name = "two even landings off an odd aim lock even";
        input = misses [ 2490; 2492 ];
        expectation = "even x2, locked even";
      };
      {
        name = "an odd landing after them clears the record";
        input = misses [ 2490; 2492; 2489 ];
        expectation = "none";
      };
      {
        name = "an odd landing after them on another aim restarts it";
        input =
          (fun () ->
            show
              (P.observe
                 (Some { parity = Even; misses = 2 })
                 ~aimed:2490 ~landed:2493));
        expectation = "odd x1, locked no";
      };
      {
        name = "a landing on the aim's parity records nothing";
        input = misses [ 2493 ];
        expectation = "none";
      };
      {
        name = "a version 3 file's landing_parity";
        input = decoded v3_parity;
        expectation = "wild even x13, locked even; static_talk none";
      };
      {
        name = "landing_parity re-encodes";
        input = round_trip;
        expectation = {|{"wild":{"parity":"even","misses":13}}|};
      };
      {
        name = "a version 3 file without landing_parity still reads";
        input =
          decoded
            {|{"version": 3, "consoles": {"console-b": {"boot_offset_ms": 754,
               "seed_shift": 0, "ingame_offsets": {"wild": -22},
               "updated_at": ""}}}|};
        expectation = "wild none; static_talk none";
      };
      {
        name = "a version 2 file still reads";
        input =
          decoded
            {|{"version": 2, "consoles": {"console-b": {"boot_offset_ms": 754,
               "seed_shift": 0, "ingame_offsets": {}, "updated_at": ""}}}|};
        expectation = "wild none; static_talk none";
      };
      {
        name = "a bad parity";
        input =
          decoded
            {|{"version": 3, "consoles": {"console-b": {"boot_offset_ms": 0,
               "seed_shift": 0, "ingame_offsets": {}, "updated_at": "",
               "landing_parity": {"wild": {"parity": "both", "misses": 1}}}}}|};
        expectation =
          {|error: consoles.console-b.landing_parity.wild.parity must be "even" or "odd"|};
      };
      {
        name = "two misses saved to the file lock even";
        input = recorded [ 2490; 2492 ];
        expectation = "even x2, locked even";
      };
      {
        name = "a third, odd, miss saved to the file clears it";
        input = recorded [ 2490; 2492; 2491 ];
        expectation = "none";
      };
      {
        name = "no parity: the soonest, an even advance";
        input = ekans;
        expectation = "seed 08F5, advance 988";
      };
      {
        name = "even locked: the same target";
        input = ekans ~advance_parity:Even;
        expectation = "seed 08F5, advance 988";
      };
      {
        name = "odd locked: the soonest odd advance";
        input = ekans ~advance_parity:Odd;
        expectation = "seed 578E, advance 1257";
      };
    ]
