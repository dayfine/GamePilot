(* Program sequences dry-run tests: decoding the shipped PLZA language sweep,
   its CLI options interface (own selects + pass-through), expansion, static
   console-state handoff verification across steps and iterations, and state /
   resume tracking. Pure: no daemon or console. *)

module F = Program_sequence.Sequence_format
module E = Program_sequence.Sequence_expand
module C = Program_sequence.Sequence_check
module S = Program_sequence.Sequence_state
module R = Program_registry

let case name input expectation = { Table_test.name; input; expectation }

let sweep_path =
  "../../games/pokemon/plza/sequences/language-sweep.sequence.json"

let sweep = Result.get_ok (F.load sweep_path)

let expand_text options () =
  match E.expand sweep ~options with
  | Error e -> "error: " ^ e
  | Ok exp -> (
      match C.check ~check_wrap:true exp with
      | Error e -> "check_error: " ^ e
      | Ok checked ->
          Printf.sprintf "ok: %d steps (%d iterations)" (List.length checked)
            (match checked with
            | [] -> 0
            | first :: _ -> first.step.total_iterations))

let declared_keys () =
  match E.declared_options sweep with
  | Error e -> "error: " ^ e
  | Ok decls ->
      List.map (fun (d : Run_options.declared) -> d.key) decls
      |> String.concat ", "

let passthrough_routing () =
  let exp =
    Result.get_ok
      (E.expand sweep
         ~options:
           [
             ("languages", "en");
             ("name", "Difan");
             ("starter", "water");
             ("look", "3");
           ])
  in
  let checked = Result.get_ok (C.check ~check_wrap:true exp) in
  List.map
    (fun (c : C.checked_step) ->
      Printf.sprintf "%s(%s)" c.program.id
        (Run_options.to_text c.checked_options))
    checked
  |> String.concat "; "

let check_modified name edit () =
  let seq = edit sweep in
  let exp = Result.get_ok (E.expand seq ~options:[]) in
  match C.check ~check_wrap:true exp with
  | Ok _ -> "ok: " ^ name
  | Error e -> "error: " ^ e

let drop_delete_save (seq : F.t) =
  {
    seq with
    steps =
      List.filter
        (fun (s : F.step_spec) -> s.program <> "switch.delete-save")
        seq.steps;
  }

let swap_claim_and_bank (seq : F.t) =
  match seq.steps with
  | [ a; b; c; d ] -> { seq with steps = [ a; c; b; d ] }
  | _ -> seq

let wrong_delete_game (seq : F.t) =
  {
    seq with
    steps =
      List.map
        (fun (s : F.step_spec) ->
          if s.program = "switch.delete-save" then
            { s with options = [ ("game", "firered") ] }
          else s)
        seq.steps;
  }

let state_resume_flow () =
  let exp =
    Result.get_ok (E.expand sweep ~options:[ ("languages", "en,fr") ])
  in
  let st = S.init ~seq_id:"sweep-001" exp in
  let st = S.mark_step st ~index:1 Passed in
  let st = S.mark_step st ~index:2 (Failed "gift_failed") in
  let r1 = Option.value ~default:0 (S.resume_point st) in
  let st = Result.get_ok (S.mark_done_by_hand st ~step:2) in
  let r2 = Option.value ~default:0 (S.resume_point st) in
  let st = S.mark_step st ~index:3 Running in
  let r3 = Option.value ~default:0 (S.resume_point st) in
  let roundtrip = Result.get_ok (S.of_json (S.to_json st)) in
  let r4 = Option.value ~default:0 (S.resume_point roundtrip) in
  let abandoned = S.abandon roundtrip in
  let r5 = Option.value ~default:0 (S.resume_point abandoned) in
  Printf.sprintf "r1=%d r2=%d r3=%d r4=%d r5=%d" r1 r2 r3 r4 r5

let unique_series_ids () =
  let exp = Result.get_ok (E.expand sweep ~options:[]) in
  let st = S.init ~seq_id:"seq42" exp in
  let ids = List.map (fun (r : S.step_record) -> r.series_id) st.steps in
  let uniq = List.sort_uniq String.compare ids in
  Printf.sprintf "%d/%d first=%s last=%s" (List.length uniq) (List.length ids)
    (List.hd ids)
    (List.nth ids (List.length ids - 1))

let () =
  Table_test.run "program_sequence"
    [
      case "shipped sweep round-trips JSON"
        (fun () ->
          match F.of_json (F.to_json sweep) with
          | Ok s -> s.id
          | Error e -> "error: " ^ e)
        "plza-language-sweep";
      case "shipped sweep CLI options interface (own + pass-through)"
        declared_keys "languages, repeat, look, name, starter";
      case "shipped sweep full dry run (10 languages, 40 steps)"
        (expand_text []) "ok: 40 steps (10 iterations)";
      case "languages=en,fr filters to 2 iterations (8 steps)"
        (expand_text [ ("languages", "en,fr") ])
        "ok: 8 steps (2 iterations)";
      case "languages=en with repeat=3 runs 3 iterations (12 steps)"
        (expand_text [ ("languages", "en"); ("repeat", "3") ])
        "ok: 12 steps (3 iterations)";
      case "languages=en,fr with repeat=2 runs 4 iterations (16 steps)"
        (expand_text [ ("languages", "en,fr"); ("repeat", "2") ])
        "ok: 16 steps (4 iterations)";
      case "refuses repeat=0"
        (expand_text [ ("repeat", "0") ])
        "error: --options repeat=0: repeat is 1 to 100";
      case "pass-through options route only to declaring steps"
        passthrough_routing
        "plza.autostory(language=en look=3 name=Difan starter=water); \
         plza.claim-gifts(language=en); pokemon_home.bank-plza(); \
         switch.delete-save(game=plza)";
      case "refuses unknown option"
        (expand_text [ ("foo", "bar") ])
        "error: --options foo: neither an option of sequence \
         plza-language-sweep nor of any of its steps";
      case "refuses option already set by a step (language)"
        (expand_text [ ("language", "fr") ])
        "error: --options language: already set by a step in sequence \
         plza-language-sweep";
      case "refuses option already set by a step (game)"
        (expand_text [ ("game", "firered") ])
        "error: --options game: already set by a step in sequence \
         plza-language-sweep";
      case "refuses duplicate value in Some_of"
        (expand_text [ ("languages", "en,en") ])
        "error: --options languages=en,en: languages is some of en | ja | fr | \
         es-ES | es-419 | de | it | ko | zh-Hans | zh-Hant";
      case "refuses unlisted language in Some_of"
        (expand_text [ ("languages", "xx") ])
        "error: --options languages=xx: languages is some of en | ja | fr | \
         es-ES | es-419 | de | it | ko | zh-Hans | zh-Hant";
      case "refuses invalid pass-through value (look=9)"
        (expand_text [ ("look", "9") ])
        "check_error: step 1 (plza.autostory): --options look=9: look is 1 to 8";
      case "missing delete-save fails console-state handoff across iterations"
        (check_modified "drop" drop_delete_save)
        "error: step 3 (pokemon_home.bank-plza) -> step 4 (plza.autostory): \
         previous step leaves Switch HOME, next step starts on Switch HOME (no \
         plza save)";
      case "bank before claim-gifts fails console-state handoff"
        (check_modified "swap" swap_claim_and_bank)
        "error: step 2 (pokemon_home.bank-plza) -> step 3 (plza.claim-gifts): \
         previous step leaves Switch HOME, next step starts on in game";
      case "deleting wrong game fails wrap-around handoff"
        (check_modified "wrong_game" wrong_delete_game)
        "error: step 4 (switch.delete-save) -> step 5 (plza.autostory): \
         previous step leaves Switch HOME (no firered save), next step starts \
         on Switch HOME (no plza save)";
      case "state resume point, done_by_hand, crash-running, json, abandon"
        state_resume_flow "r1=2 r2=3 r3=3 r4=3 r5=0";
      case "every step gets a unique series ID" unique_series_ids
        "40/40 first=seq42-1 last=seq42-40";
    ]
