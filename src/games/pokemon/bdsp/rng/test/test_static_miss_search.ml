(* The miss search and the offset estimate against three Latios calibration
   battles on console A (2026-11-29, static-rng-testing-15/16/17): each run's
   confirmed seed, the table it logged and, for 15 and 16, the advance a
   human read off the caught Latios's Summary (580 aimed, 581 hit; 471 aimed,
   471 hit). *)

open Bdsp_rng

let latios =
  List.find (fun (t : Static_targets.t) -> t.id = "latios") Static_targets.all

let searcher (s0, s1, s2, s3) =
  Static_encounter.searcher
    { Xorshift128.s0; s1; s2; s3 }
    latios.template ~tsv:0 ~synchronize_nature:None

let testing_15 = searcher (0xba5113e7, 0x60a3d8fe, 0x5d44de2c, 0x8855e4b6)
let testing_16 = searcher (0x8dc2dcc2, 0xe3908cc4, 0x343dfdcf, 0xb911b85d)
let testing_17 = searcher (0x57d0865b, 0xbf272639, 0xcc8a34e4, 0xfc534eaf)
let level = latios.template.level
let base_stats = latios.base_stats

(* Stats only, as the Summary reader gives them: no nature, gender or star. *)
let reading (hp, attack, defense, spatk, spdef, speed) :
    Rng_calibration.observed =
  {
    nature = None;
    gender = None;
    shiny = None;
    stats =
      {
        hp = Some hp;
        attack = Some attack;
        defense = Some defense;
        spatk = Some spatk;
        spdef = Some spdef;
        speed = Some speed;
      };
    base_stats;
    level;
  }

let verdict_text searcher ~aimed stats =
  Static_miss_search.verdict searcher ~aimed ~radius:10 (reading stats)
  |> Static_miss_search.verdict_to_string ~aimed

let expect name ~expected actual =
  Table_test.report name
    (if actual = expected then Ok ()
     else Error (Printf.sprintf "expected %S, got %S" expected actual))

let test_verdicts () =
  expect "testing-15: Modest 213/133/138/228/175/166 is +1"
    ~expected:"aimed 580, got 581 (+1)"
    (verdict_text testing_15 ~aimed:580 (213, 133, 138, 228, 175, 166));
  expect "testing-15: the aimed Bashful also shows at 579"
    ~expected:"aimed 580, got 579 or 580 (-1..+0)"
    (verdict_text testing_15 ~aimed:580 (213, 149, 138, 204, 180, 175));
  expect "testing-16: Adamant 206/144/135/187/180/180 is +0"
    ~expected:"aimed 471, got 471 (+0)"
    (verdict_text testing_16 ~aimed:471 (206, 144, 135, 187, 180, 180));
  expect "a reading nothing nearby gives"
    ~expected:"aimed 471, no advance within the search fits"
    (verdict_text testing_16 ~aimed:471 (1, 2, 3, 4, 5, 6))

let run_text (first, last) = Printf.sprintf "%d..%d" first last

let test_alike_runs () =
  let run searcher advance =
    Static_miss_search.alike_run searcher ~base_stats ~level ~radius:10 advance
    |> run_text
  in
  expect "testing-17: 550-553 log the same Docile" ~expected:"550..553"
    (run testing_17 551);
  expect "testing-17: 558-560 log the same Lonely" ~expected:"558..560"
    (run testing_17 560);
  expect "testing-15: 581 stands alone" ~expected:"581..581"
    (run testing_15 581);
  let distinct searcher advance =
    Static_miss_search.distinct searcher ~base_stats ~level ~radius:10 advance
    |> string_of_bool
  in
  expect "testing-15: 581 is distinct" ~expected:"true"
    (distinct testing_15 581);
  expect "testing-15: 580 is not" ~expected:"false" (distinct testing_15 580)

(* A run shares IVs and nature but not EC or PID: shininess is per advance. *)
let test_runs_differ_in_pid () =
  let at = Static_encounter.generate_at testing_17 in
  let same_looks = List.init 3 (fun i -> (at (550 + i), at (551 + i))) in
  let ok =
    List.for_all
      (fun ((a : Static_encounter.pokemon), (b : Static_encounter.pokemon)) ->
        a.ivs = b.ivs && a.nature = b.nature && a.pid <> b.pid && a.ec <> b.ec)
      same_looks
  in
  Table_test.report "testing-17: 550-553 differ in EC and PID"
    (if ok then Ok () else Error "a run shares a PID or differs in IVs")

let estimate_text t =
  match Static_offset_estimate.estimate t with
  | None -> "none"
  | Some o -> Printf.sprintf "%+d" o

let record_all misses =
  List.fold_left
    (fun t (used_offset, miss) ->
      Static_offset_estimate.record t ~used_offset ~miss)
    Static_offset_estimate.empty misses

let test_estimate () =
  expect "no catch, no estimate" ~expected:"none"
    (record_all [] |> estimate_text);
  expect "580 -> 581 and 471 -> 471 at offset 0" ~expected:"+0"
    (record_all [ (0, 1); (0, 0) ] |> estimate_text);
  expect "a later +1 catch at offset +1 implies +2" ~expected:"+1"
    (record_all [ (0, 1); (0, 0); (1, 1) ] |> estimate_text);
  expect "a misread beyond the table is dropped" ~expected:"+1"
    (record_all [ (0, 1); (0, 40) ] |> estimate_text);
  let long =
    record_all (List.init 15 (fun i -> (0, if i < 5 then 5 else -1)))
  in
  expect "only the last ten count" ~expected:"-1" (estimate_text long);
  expect "history is capped" ~expected:"10"
    (Static_offset_estimate.implied_offsets long |> List.length |> string_of_int)

let () =
  test_verdicts ();
  test_alike_runs ();
  test_runs_differ_in_pid ();
  test_estimate ();
  Table_test.finish ()
