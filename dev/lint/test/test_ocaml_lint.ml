(* Each case pins a bug class the checks exist to catch, with a fixture that
   must fail and, where the rule has a known false-positive risk, one that
   must pass. *)

open Ocaml_lint

let config = { Config.default with roots = [ "." ] }

let parse text =
  match Parsed_source.parse ~path:"lib/m.ml" text with
  | Ok src -> src
  | Error f -> failwith (Finding.to_string f)

let lines n make = String.concat "\n" (List.init n make) ^ "\n"
let checks findings = List.map (fun (f : Finding.t) -> f.check) findings
let failures = ref 0

let case name ~expect actual =
  if actual = expect then Printf.printf "ok %s\n" name
  else (
    incr failures;
    Printf.printf "FAIL %s: expected [%s], got [%s]\n" name
      (String.concat "; " expect)
      (String.concat "; " actual))

(* --- function length --- *)

let long_body = lines 55 (fun i -> Printf.sprintf "  ignore %d;" i) ^ "  x\n"

let () =
  case "function_length: a long function inside a submodule is caught"
    ~expect:[ "function_length" ]
    (checks
       (Function_length.check config
          (parse ("module M = struct\nlet f x =\n" ^ long_body ^ "end\n"))));
  case "function_length: a long data table is not a function" ~expect:[]
    (checks
       (Function_length.check config
          (parse
             ("let table = [\n"
             ^ lines 60 (fun i -> Printf.sprintf "  %d;" i)
             ^ "]\n"))))

(* --- nesting --- *)

let () =
  case "nesting: else -> let -> if is a nested else" ~expect:[ "nesting" ]
    (checks
       (Nesting.check config
          (parse
             "let f a b =\n\
             \  if a then 0\n\
             \  else\n\
             \    let c = b + 1 in\n\
             \    if c > b then 1 else 2\n")));
  case "nesting: a function in a functor is measured from its let" ~expect:[]
    (checks
       (Nesting.check config
          (parse
             "module Make (T : sig end) = struct\n\
             \  let f a =\n\
             \    match a with\n\
             \    | Some b ->\n\
             \        if b then\n\
             \          1\n\
             \        else 2\n\
             \    | None -> 0\n\
              end\n")));
  case "nesting: a functor's body counts from the functor, file-wide" ~expect:[]
    (checks
       (Nesting.check config
          (parse
             "module Make (T : sig end) = struct\n\
             \  let f a =\n\
             \    match a with\n\
             \    | Some b -> b\n\
             \    | None -> 0\n\
              end\n")));
  case "nesting: the same lines at the top level are too deep"
    ~expect:[ "nesting"; "nesting" ]
    (checks
       (Nesting.check config
          (parse
             "let f a =\n\
             \        match a with\n\
             \        | Some b -> b\n\
             \        | None -> 0\n")));
  case "nesting: an else-if chain is flat" ~expect:[]
    (checks
       (Nesting.check config
          (parse "let f a b =\n  if a then 0\n  else if b then 1\n  else 2\n")))

(* --- magic numbers --- *)

let () =
  case "magic_numbers: a bare literal in arithmetic is caught"
    ~expect:[ "magic_numbers"; "magic_numbers" ]
    (checks
       (Magic_numbers.check
          (parse "let f x = (x * 86400) + int_of_float 0.75\n")));
  case
    "magic_numbers: named constants, field defaults, optional defaults and \
     patterns pass"
    ~expect:[]
    (checks
       (Magic_numbers.check
          (parse
             "let seconds_per_day = 86400\n\
              let default = { timeout_ms = 3000; ratio = 0.75 }\n\
              let f ?(retries = 10) x =\n\
             \  match x with 42 -> retries | _ -> seconds_per_day\n")))

(* --- no exceptions --- *)

let () =
  case "no_exceptions: declaring, raising and catching are caught"
    ~expect:(List.init 7 (fun _ -> "no_exceptions"))
    (checks
       (No_exceptions.check
          (parse
             "exception Stop\n\
              let a () = raise Stop\n\
              let b () = failwith \"no\"\n\
              let c f = try f () with Stop -> 0\n\
              let d f = match f () with x -> x | exception Stop -> 0\n\
              let e () = Stdlib.invalid_arg \"x\"\n\
              let g = List.map raise_notrace\n")));
  case "no_exceptions: a local exception is caught" ~expect:[ "no_exceptions" ]
    (checks (No_exceptions.check (parse "let f () = let exception E in ()\n")));
  case
    "no_exceptions: comments, strings, Result and names containing raise pass"
    ~expect:[]
    (checks
       (No_exceptions.check
          (parse
             "(* raise Stop; try ... with; failwith *)\n\
              let raise_volume v = v + 1\n\
              let msg = \"failwith: exception, try with\"\n\
              let f x = match x with Ok v -> v | Error _ -> 0\n")))

(* --- complexity --- *)

let branches n =
  lines n (fun i -> Printf.sprintf "  if x = %d then print_int %d;" i i)

let complexity_severities ?(changed = Changed_lines.all) n =
  Complexity.check config ~changed
    (parse ("let f x =\n" ^ branches n ^ "  ()\n"))
  |> List.map (fun (f : Finding.t) ->
         f.check ^ if f.severity = Advisory then " advisory" else " error")

let changed_at text =
  match Changed_lines.parse text with Ok c -> c | Error e -> failwith e

let () =
  case "complexity: whole-tree mode keeps 11..max as advisory"
    ~expect:[ "complexity advisory" ]
    (complexity_severities ~changed:Changed_lines.all 11);
  case "complexity: whole-tree mode errors above max_complexity"
    ~expect:[ "complexity error" ]
    (complexity_severities ~changed:Changed_lines.all 20);
  case "complexity: untouched function in 11..max stays advisory"
    ~expect:[ "complexity advisory" ]
    (complexity_severities ~changed:(changed_at "lib/other.ml 1\n") 11);
  case "complexity: touched function above complexity_advisory is an error"
    ~expect:[ "complexity error" ]
    (complexity_severities ~changed:(changed_at "lib/m.ml 5\n") 11);
  case "complexity: untouched function above max_complexity is an error"
    ~expect:[ "complexity error" ]
    (complexity_severities ~changed:(changed_at "lib/other.ml 1\n") 20);
  case "complexity: a flat enum-to-string match adds nothing" ~expect:[]
    (checks
       (Complexity.check config
          ~changed:(changed_at "lib/m.ml 2\n")
          (parse
             ("let name = function\n"
             ^ lines 15 (fun i -> Printf.sprintf "  | C%d -> \"c%d\"" i i)))))

(* --- file length --- *)

let () =
  case "file_length: an .ml over the limit is caught" ~expect:[ "file_length" ]
    (checks
       (File_length.check config ~path:"lib/m.ml"
          (lines 301 (fun i -> Printf.sprintf "let v%d = ()" i))));
  case "file_length: .mli documentation does not count" ~expect:[]
    (checks
       (File_length.check config ~path:"lib/m.mli"
          ("(** Docs.\n"
          ^ lines 400 (fun _ -> "    more docs")
          ^ "*)\nval f : int\n")))

(* --- .mli coverage --- *)

let () =
  case "mli_coverage: a library module without an interface is caught"
    ~expect:[ "a/lib/no_intf.ml" ]
    (List.map
       (fun (f : Finding.t) -> f.path)
       (Mli_coverage.check config
          [
            "a/lib/no_intf.ml";
            "a/lib/intf.ml";
            "a/lib/intf.mli";
            "a/bin/main.ml";
          ]))

(* --- layers --- *)

let layered =
  match
    Config.parse
      "root .\n\
       layer base src/base/**\n\
       layer core src/core/**\n\
       layer pokemon src/pokemon/**\n\
       layer program src/games/{game}/programs/{program}/**\n\
       layer game src/games/{game}/**\n\
       allow base base\n\
       allow core core base\n\
       allow pokemon pokemon core base\n\
       allow game game pokemon core base\n\
       allow program program game pokemon core base\n\
       family pokemon game frlg\n"
  with
  | Ok c -> c
  | Error e -> failwith e

let library name deps =
  Printf.sprintf "(library\n (name %s)\n (public_name p.%s)\n (libraries %s))\n"
    name name (String.concat " " deps)

let tree extra =
  [
    ("src/base/wire/lib/dune", library "wire" [ "yojson" ]);
    ("src/core/effects/lib/dune", library "effects" [ "p.wire" ]);
    ("src/pokemon/party/lib/dune", library "party" [ "p.effects" ]);
    ("src/games/frlg/readers/lib/dune", library "frlg_readers" [ "p.effects" ]);
    ( "src/games/emerald/readers/lib/dune",
      library "emerald_readers" [ "p.effects" ] );
    ("src/games/frlg/programs/poc/lib/dune", library "poc" [ "p.frlg_readers" ]);
  ]
  @ extra

let layer_findings extra = checks (Layers.check layered (tree extra))

let () =
  case "layers: a program using its own game, and core using base, pass"
    ~expect:[] (layer_findings []);
  case "layers: a game linking another game is caught" ~expect:[ "layers" ]
    (layer_findings
       [
         ( "src/games/frlg/maps/lib/dune",
           library "frlg_maps" [ "p.emerald_readers" ] );
       ]);
  case "layers: a program linking another program is caught"
    ~expect:[ "layers" ]
    (layer_findings
       [
         ( "src/games/frlg/programs/other/test/dune",
           "(test (name t) (libraries p.poc))" );
       ]);
  case "layers: base linking core is caught" ~expect:[ "layers" ]
    (layer_findings
       [ ("src/base/codec/lib/dune", library "codec" [ "effects" ]) ]);
  case "layers: a game and its program in the family may link it" ~expect:[]
    (layer_findings
       [
         ("src/games/frlg/maps/lib/dune", library "frlg_maps" [ "p.party" ]);
         ( "src/games/frlg/programs/poc/test/dune",
           "(test (name t) (libraries p.party))" );
       ]);
  case "layers: a game outside the family linking it is caught"
    ~expect:[ "layers" ]
    (layer_findings
       [
         ( "src/games/emerald/maps/lib/dune",
           library "emerald_maps" [ "p.party" ] );
       ]);
  case "layers: a program of a game outside the family is caught"
    ~expect:[ "layers" ]
    (layer_findings
       [
         ( "src/games/emerald/programs/poc/test/dune",
           "(test (name t) (libraries p.party))" );
       ])

(* --- never_links --- *)

let pure =
  match Config.parse "root .\nnever_links src/engine/rules/lib yojson\n" with
  | Ok c -> c
  | Error e -> failwith e

let never_links_findings extra =
  checks
    (Never_links.check pure
       ([
          ("src/base/wire/lib/dune", library "wire" [ "yojson" ]);
          ("src/base/text/lib/dune", library "text" []);
          ("src/engine/codec/lib/dune", library "codec" [ "p.wire" ]);
        ]
       @ extra))

let () =
  case "never_links: a rules library linking only pure libraries passes"
    ~expect:[]
    (never_links_findings
       [ ("src/engine/rules/lib/dune", library "rules" [ "p.text" ]) ]);
  case "never_links: linking the library directly is caught"
    ~expect:[ "never_links" ]
    (never_links_findings
       [ ("src/engine/rules/lib/dune", library "rules" [ "yojson" ]) ]);
  case "never_links: linking it through two libraries is caught"
    ~expect:[ "never_links" ]
    (never_links_findings
       [ ("src/engine/rules/lib/dune", library "rules" [ "codec" ]) ]);
  case "never_links: another directory may link it" ~expect:[]
    (never_links_findings
       [ ("src/engine/other/lib/dune", library "other" [ "p.codec" ]) ])

(* --- exceptions file, parse failures, config --- *)

let () =
  case "exceptions: an entry without a reason is rejected" ~expect:[ "error" ]
    (match Lint_exceptions.parse "nesting src/a.ml\n" with
    | Ok _ -> [ "ok" ]
    | Error _ -> [ "error" ]);
  let entries =
    match
      Lint_exceptions.parse
        "nesting src/a reworked elsewhere\n\
         file_length src/gone.ml split long ago\n"
    with
    | Ok e -> e
    | Error e -> failwith e
  in
  let finding =
    Finding.error ~check:"nesting" ~path:"src/a/lib/x.ml" ~line:3 "deep"
  in
  case "exceptions: a directory entry waives, a stale entry is reported"
    ~expect:[ "exceptions" ]
    (checks (Lint_exceptions.apply ~file:"exc" entries [ finding ]));
  case "parse: a file that does not parse is a finding, not a pass"
    ~expect:[ "parse" ]
    (match Parsed_source.parse ~path:"lib/m.ml" "let f x = (x +\n" with
    | Ok _ -> []
    | Error f -> [ f.check ]);
  case "config: a missing root is an error, not an empty scan"
    ~expect:[ "error" ]
    (match
       Source_tree.files { Config.default with roots = [ "no/such/dir" ] }
     with
    | Ok _ -> [ "ok" ]
    | Error _ -> [ "error" ]);
  case "config: allow naming an undeclared layer is rejected"
    ~expect:[ "error" ]
    (match Config.parse "root .\nlayer base src/base/**\nallow base bsae\n" with
    | Ok _ -> [ "ok" ]
    | Error _ -> [ "error" ]);
  case "config: family naming an undeclared layer is rejected"
    ~expect:[ "error" ]
    (match
       Config.parse "root .\nlayer base src/base/**\nfamily bsae game a\n"
     with
    | Ok _ -> [ "ok" ]
    | Error _ -> [ "error" ])

let () =
  case "config: max_complexity is read" ~expect:[ "25" ]
    (match Config.parse "root .\nmax_complexity 25\n" with
    | Ok c -> [ string_of_int c.max_complexity ]
    | Error e -> [ e ]);
  case "config: no_exceptions roots are read" ~expect:[ "src"; "tools" ]
    (match Config.parse "root .\nno_exceptions src\nno_exceptions tools\n" with
    | Ok c -> c.no_exceptions_roots
    | Error e -> [ e ]);
  case "config: max_waivers caps are read"
    ~expect:[ "no_exceptions=54"; "comment_provenance=0" ]
    (match
       Config.parse
         "root .\n\
          max_waivers no_exceptions 54\n\
          max_waivers comment_provenance 0\n"
     with
    | Ok c -> List.map (fun (k, n) -> Printf.sprintf "%s=%d" k n) c.max_waivers
    | Error e -> [ e ]);
  case "config: negative max_waivers is rejected" ~expect:[ "error" ]
    (match Config.parse "root .\nmax_waivers no_exceptions -1\n" with
    | Ok _ -> [ "ok" ]
    | Error _ -> [ "error" ]);
  let ratchet_entries =
    match
      Lint_exceptions.parse
        "no_exceptions src/a.ml debt\nno_exceptions src/b.ml debt\n"
    with
    | Ok e -> e
    | Error e -> failwith e
  in
  let ratchet_findings =
    [
      Finding.error ~check:"no_exceptions" ~path:"src/a.ml" ~line:1 "raise";
      Finding.error ~check:"no_exceptions" ~path:"src/b.ml" ~line:1 "raise";
    ]
  in
  case "exceptions: max_waivers passes at ceiling" ~expect:[]
    (checks
       (Lint_exceptions.apply ~file:"exc"
          ~max_waivers:[ ("no_exceptions", 2) ]
          ratchet_entries ratchet_findings));
  case "exceptions: max_waivers fails when exceeded" ~expect:[ "exceptions" ]
    (checks
       (Lint_exceptions.apply ~file:"exc"
          ~max_waivers:[ ("no_exceptions", 1) ]
          ratchet_entries ratchet_findings));
  let doc_entries =
    match Lint_exceptions.parse "interface_docs src/lib/m.mli debt\n" with
    | Ok e -> e
    | Error e -> failwith e
  in
  let doc_findings =
    [
      Finding.error ~check:"interface_docs" ~path:"src/lib/m.mli" ~line:3
        "untouched";
      Finding.error ~check:"interface_docs" ~path:"src/lib/m.mli" ~line:10
        "touched";
    ]
  in
  let touched_line_10 =
    match Changed_lines.parse "src/lib/m.mli 10\n" with
    | Ok c -> c
    | Error e -> failwith e
  in
  case
    "exceptions: touched interface_docs in waived .mli fails while untouched \
     stays waived"
    ~expect:[ "10" ]
    (List.map
       (fun (f : Finding.t) -> string_of_int f.line)
       (Lint_exceptions.apply ~changed:touched_line_10 ~file:"exc" doc_entries
          doc_findings));
  case
    "exceptions: waived .mli with only a touched interface_docs finding is not \
     stale"
    ~expect:[ "interface_docs" ]
    (checks
       (Lint_exceptions.apply ~changed:touched_line_10 ~file:"exc" doc_entries
          [
            Finding.error ~check:"interface_docs" ~path:"src/lib/m.mli" ~line:10
              "touched";
          ]));
  case "exceptions: whole-tree mode still waives interface_docs" ~expect:[]
    (checks
       (Lint_exceptions.apply ~changed:Changed_lines.all ~file:"exc" doc_entries
          doc_findings))

(* --- doc_listing --- *)

let listing_config = { config with doc_listing = [ "handlers" ] }
let listing text = Doc_listing.check listing_config ~path:"lib/m.mli" text

let () =
  case "doc_listing: a doc naming two modules' handlers is caught"
    ~expect:[ "doc_listing" ]
    (checks
       (listing
          "val handlers : t\n\
           (** Ours, then {!A.handlers} and\n\
          \    {!B.C.handlers}. *)\n"));
  case "doc_listing: one other module's handlers is a pointer, not a list"
    ~expect:[]
    (checks (listing "(** Built like {!A.handlers}. *)\nval handlers : t\n"));
  case "doc_listing: other values of several modules pass" ~expect:[]
    (checks (listing "(** The {!A.game_steps} and {!B.game_steps} in it. *)\n"));
  case "doc_listing: the finding is at the comment's first line" ~expect:[ "2" ]
    (List.map
       (fun (f : Finding.t) -> string_of_int f.line)
       (listing "type t\n(** {!A.handlers},\n {!B.handlers} *)\n"));
  case "doc_listing: an .ml file is not checked" ~expect:[]
    (checks
       (Doc_listing.check listing_config ~path:"lib/m.ml"
          "(** {!A.handlers} {!B.handlers} *)\n"));
  case "config: doc_listing values are read" ~expect:[ "handlers"; "checks" ]
    (match Config.parse "root .\ndoc_listing handlers checks\n" with
    | Ok c -> c.doc_listing
    | Error e -> [ e ])

(* --- comment_provenance --- *)

let provenance_config =
  {
    config with
    comment_provenance_roots = [ "src" ];
    provenance_phrases = [ "console A"; "(user," ];
  }

let touched text =
  match Changed_lines.parse text with Ok c -> c | Error e -> failwith e

let provenance ?(changed = Changed_lines.all) ?(path = "src/lib/m.ml") text =
  Comment_provenance.check ~changed provenance_config ~path text

let () =
  case "comment_provenance: a dated measurement in a doc comment is caught"
    ~expect:[ "comment_provenance" ]
    (checks
       (provenance ~path:"src/lib/m.mli"
          "val speed : float\n(** Measured 2026-12-01 on Poco Path. *)\n"));
  case "comment_provenance: a date in a plain comment of an .ml is caught"
    ~expect:[ "comment_provenance" ]
    (checks (provenance "(* seen 2026-12-01 *)\nlet x = 1\n"));
  case "comment_provenance: a phrase split over two lines is caught"
    ~expect:[ "comment_provenance" ]
    (checks (provenance "(* as read on console\n   A's frames *)\nlet x = 1\n"));
  case "comment_provenance: one finding per comment, at its first line"
    ~expect:[ "2" ]
    (List.map
       (fun (f : Finding.t) -> string_of_int f.line)
       (provenance "let x = 1\n(* console A,\n   2026-12-01 (user, said) *)\n"));
  case "comment_provenance: a quoted example date passes" ~expect:[]
    (checks (provenance "(* Today, local: [\"2026-11-23\"]. *)\nlet x = 1\n"));
  case "comment_provenance: a longer word is not the phrase" ~expect:[]
    (checks
       (provenance "(* the console API and a subconsole A *)\nlet x = 1\n"));
  case "comment_provenance: dates and phrases in code and strings pass"
    ~expect:[]
    (checks (provenance "let day = \"2026-12-01 on console A\"\n"));
  case "comment_provenance: a file outside the trees passes" ~expect:[]
    (checks (provenance ~path:"tools/lib/m.ml" "(* 2026-12-01 *)\n"));
  case "config: comment_provenance trees and phrases are read"
    ~expect:[ "src"; "console A"; "(user," ]
    (match
       Config.parse
         "root .\n\
          comment_provenance src\n\
          provenance_phrase console A\n\
          provenance_phrase (user,\n"
     with
    | Ok c -> c.comment_provenance_roots @ c.provenance_phrases
    | Error e -> [ e ]);
  case "comment_provenance: diff-scoped R32 extras are caught when touched"
    ~expect:
      [
        "comment_provenance";
        "comment_provenance";
        "comment_provenance";
        "comment_provenance";
        "comment_provenance";
        "comment_provenance";
        "comment_provenance";
      ]
    (let lines = touched "src/lib/m.ml 1\n" in
     List.concat_map
       (fun s -> checks (provenance ~changed:lines s))
       [
         "(* Fixed in PR #44 *)\n";
         "(* Seen in (#123) *)\n";
         "(* Measured on 640p frames *)\n";
         "(* From a console run *)\n";
         "(* Verified with 3/3 passes *)\n";
         "(* Clean across 10/10 runs *)\n";
         "(* Needed by 01.20-treasure-hunt *)\n";
       ]);
  case "comment_provenance: TODO issue links and non-matching text pass"
    ~expect:[]
    (let lines = touched "src/lib/m.ml 1\n" in
     List.concat_map
       (fun s -> checks (provenance ~changed:lines s))
       [
         "(* TODO (#123) clean up *)\n";
         "(* TODO(scope): (#123) clean up *)\n";
         "(* TODO(scope) (#123) clean up *)\n";
         "(* TODO: (#123) clean up *)\n";
         "(* Refused to match 3/3 items or PR #abc or 101.20-foo *)\n";
       ]);
  case "comment_provenance: R34 changelog wording is caught when touched"
    ~expect:
      [
        "comment_provenance";
        "comment_provenance";
        "comment_provenance";
        "comment_provenance";
        "comment_provenance";
      ]
    (let lines = touched "src/lib/m.ml 1\n" in
     List.concat_map
       (fun s -> checks (provenance ~changed:lines s))
       [
         "(* No longer needed *)\n";
         "(* This used to retry *)\n";
         "(* Not required anymore *)\n";
         "(* Previously capped at 4 *)\n";
         "(* Changed before #99 *)\n";
       ]);
  case "comment_provenance: R9 retired lab scripts are caught when touched"
    ~expect:[ "comment_provenance"; "comment_provenance"; "comment_provenance" ]
    (let lines = touched "src/lib/m.ml 1\n" in
     List.concat_map
       (fun s -> checks (provenance ~changed:lines s))
       [
         "(* Mirrors plza_claim_and_bank.sh *)\n";
         "(* Replaces delete_save.sh *)\n";
         "(* From BDSPLab *)\n";
       ]);
  case "comment_provenance: untouched diff-scoped comments pass" ~expect:[]
    (let lines = touched "src/lib/m.ml 9\n" in
     List.concat_map
       (fun s -> checks (provenance ~changed:lines s))
       [
         "(* Fixed in PR #44 *)\n";
         "(* Measured on 640p frames *)\n";
         "(* Needed by 01.20-treasure-hunt *)\n";
         "(* No longer needed *)\n";
         "(* From BDSPLab *)\n";
       ]);
  case "comment_provenance: dates and configured phrases fail even untouched"
    ~expect:[ "comment_provenance"; "comment_provenance" ]
    (let lines = touched "src/lib/m.ml 9\n" in
     checks (provenance ~changed:lines "(* seen 2026-12-01 *)\n")
     @ checks (provenance ~changed:lines "(* seen on console A *)\n"));
  case "comment_provenance: multi-line touched comment reports first line"
    ~expect:[ "2" ]
    (List.map
       (fun (f : Finding.t) -> string_of_int f.line)
       (provenance
          ~changed:(touched "src/lib/m.ml 3\n")
          "let x = 1\n(* line one\n   no longer used *)\n"))

(* --- interface_docs --- *)

let docs text = Interface_docs.check ~path:"lib/m.mli" text
let messages findings = List.map (fun (f : Finding.t) -> f.message) findings

let () =
  case "interface_docs: a val with no doc is caught"
    ~expect:[ "interface_docs" ]
    (checks (docs "(** The module. *)\n\nval f : int -> int\n"));
  case "interface_docs: a doc right after or right before counts" ~expect:[]
    (checks
       (docs "val f : int\n(** After. *)\n\n(** Before. *)\nval g : int\n"));
  case "interface_docs: the first val of a group has no doc" ~expect:[ "1" ]
    (List.map
       (fun (f : Finding.t) -> string_of_int f.line)
       (docs "val f : int\nval g : int\n(** g only. *)\n"));
  case "interface_docs: a record documented only by its fields is caught"
    ~expect:[ "type t documents only its fields: say what the whole is (R11)" ]
    (messages (docs "type t = {\n  a : int;  (** The a. *)\n}\n"));
  case
    "interface_docs: a constructor needs its own doc or its name in the type's"
    ~expect:[ "constructor B has no doc comment (R11)" ]
    (messages
       (docs
          "(** [A] or the other. *)\n\
           type t =\n\
          \  | A\n\
          \  | B\n\
          \  | C  (** Its own. *)\n"));
  case "interface_docs: a re-export's constructors are documented at the source"
    ~expect:[]
    (checks (docs "(** M's, re-exported. *)\ntype t = M.t = A | B\n"));
  case "interface_docs: a longer word does not name a constructor"
    ~expect:[ "constructor Time has no doc comment (R11)" ]
    (messages (docs "(** Timeouts. *)\ntype t = Time\n"));
  case "interface_docs: items inside a module signature are checked"
    ~expect:[ "val g has no doc comment (R11)" ]
    (messages (docs "module M : sig\n  val g : int\nend\n"));
  case "interface_docs: exceptions and added constructors are checked"
    ~expect:
      [
        "exception E has no doc comment (R11)";
        "constructor X has no doc comment (R11)";
      ]
    (messages (docs "exception E\n\ntype t += X\n"));
  case "interface_docs: a blank doc does not count" ~expect:[ "interface_docs" ]
    (checks (docs "val f : int\n(** *)\n"));
  case "interface_docs: a file that does not parse is a finding"
    ~expect:[ "parse" ]
    (checks (docs "val f :\n"));
  case "config: interface_docs roots are read" ~expect:[ "src"; "tools" ]
    (match
       Config.parse "root .\ninterface_docs src\ninterface_docs tools\n"
     with
    | Ok c -> c.interface_docs_roots
    | Error e -> [ e ])

(* --- flat_constants (R27) --- *)

let () =
  case "flat_constants: more than max top-level numeric constants is caught"
    ~expect:[ "flat_constants" ]
    (checks
       (Flat_constants.check
          { config with flat_constants_max = 3 }
          (parse "let a = 1\nlet b = -2\nlet c = 3.5\nlet d = -. 4.0\n")));
  case "flat_constants: records, strings and counts within limit pass"
    ~expect:[]
    (checks
       (Flat_constants.check
          { config with flat_constants_max = 3 }
          (parse
             "let a = 1\n\
              let b = 2\n\
              let label = \"ok\"\n\
              let cfg = { x = 10; y = 20; z = 30; w = 40 }\n")));
  case "config: flat_constants_max is read" ~expect:[ "20" ]
    (match Config.parse "root .\nflat_constants_max 20\n" with
    | Ok c -> [ string_of_int c.flat_constants_max ]
    | Error e -> [ e ])

(* --- text_assertions (R28) --- *)

let () =
  let findings =
    Text_assertions.check
      (parse
         "let () =\n\
         \  assert (Printf.sprintf \"%d\" 1 = \"1\");\n\
         \  assert (String.equal \"x\" (item_to_string y));\n\
         \  assert (status_text s <> \"bad\");\n\
         \  assert (x = 1)\n")
  in
  case "text_assertions: formatted text vs string literal is error"
    ~expect:
      [
        "text_assertions error";
        "text_assertions error";
        "text_assertions error";
      ]
    (List.map
       (fun (f : Finding.t) ->
         f.check ^ if f.severity = Advisory then " advisory" else " error")
       findings);
  case "text_assertions: structural and non-formatter checks pass" ~expect:[]
    (checks
       (Text_assertions.check
          (parse "let () = assert (name = \"pikachu\"); assert (a = b)\n")))

(* --- variant_with_suffix (R17) --- *)

let () =
  case "variant_with_suffix: *_with_* constructor in .ml is caught"
    ~expect:[ "variant_with_suffix"; "variant_with_suffix" ]
    (checks
       (Variant_with_suffix.check_implementation
          (parse "type t = Plain | Walk_with_timeout of int | Run_With_Retry\n")));
  case "variant_with_suffix: *_with_* constructor in .mli is caught"
    ~expect:[ "variant_with_suffix" ]
    (checks
       (Variant_with_suffix.check_interface ~path:"lib/m.mli"
          "type t = Ok_state | Retry_with_backoff\n"));
  case "variant_with_suffix: plain constructors and re-exports pass" ~expect:[]
    (checks
       (Variant_with_suffix.check_interface ~path:"lib/m.mli"
          "type a = With_lead | Plain\ntype b = M.t = Reexport_with_other\n"))

(* --- ambiguous_return (R19) --- *)

let () =
  case "ambiguous_return: result option, option option, bool * bool are caught"
    ~expect:[ "ambiguous_return"; "ambiguous_return"; "ambiguous_return" ]
    (checks
       (Ambiguous_return.check ~path:"lib/m.mli"
          "val a : int -> (int, string) result option\n\
           val b : string -> int option option\n\
           val c : unit -> bool * bool\n"));
  case "ambiguous_return: option result, plain result and named types pass"
    ~expect:[]
    (checks
       (Ambiguous_return.check ~path:"lib/m.mli"
          "val a : int -> (int option, string) result\n\
           val b : (bool * bool) -> int\n\
           val c : unit -> bool\n"))

(* --- direct_io (A1) --- *)

let () =
  case "direct_io: Unix, In_channel and open Out_channel are caught"
    ~expect:[ "direct_io"; "direct_io"; "direct_io" ]
    (checks
       (Direct_io.check
          (parse
             "open Out_channel\n\
              let f () = Unix.sleep 1; ignore (In_channel.open_bin \"x\")\n")));
  case "direct_io: effect calls and Stdlib pass" ~expect:[]
    (checks
       (Direct_io.check
          (parse "let f () = Effects.now (); List.length [ 1; 2 ]\n")));
  case "direct_io: in_scope matches game programs and actions only"
    ~expect:[ "true"; "true"; "true"; "false"; "false" ]
    (List.map string_of_bool
       [
         Direct_io.in_scope
           "src/games/pokemon/frlg/programs/glitch/ace/run/lib/a.ml";
         Direct_io.in_scope "src/games/pokemon/plza/actions/story/lib/a.ml";
         Direct_io.in_scope "src/games/other/programs/p/lib/a.ml";
         Direct_io.in_scope "src/core/live/lib/a.ml";
         Direct_io.in_scope "src/games/pokemon/frlg/series/lib/a.ml";
       ])

(* --- comment_length --- *)

let length_config =
  {
    config with
    comment_length_roots = [ "src" ];
    max_comment_lines = 3;
    max_module_doc_lines = 3;
    max_item_doc_lines = 2;
  }

let comment n =
  "(* " ^ String.concat "\n   " (List.init n string_of_int) ^ " *)"

let doc n = "(** " ^ String.concat "\n    " (List.init n string_of_int) ^ " *)"

let length ?(changed = Changed_lines.all) ?(path = "src/lib/m.ml") text =
  Comment_length.check length_config ~changed ~path text

let lines_of findings =
  List.map (fun (f : Finding.t) -> string_of_int f.line) findings

let changed text =
  match Changed_lines.parse text with Ok c -> c | Error e -> failwith e

let () =
  case "comment_length: a long .ml comment fails, at its first line"
    ~expect:[ "2" ]
    (lines_of (length ("let x = 1\n" ^ comment 4 ^ "\nlet y = 2\n")));
  case "comment_length: an .ml comment at the limit passes" ~expect:[]
    (checks (length (comment 3 ^ "\nlet x = 1\n")));
  case "comment_length: blank lines and a lone closing line do not count"
    ~expect:[]
    (checks (length "(* one\n\n   two\n\n   three\n*)\nlet x = 1\n"));
  case "comment_length: an .mli doc on a val is held to the item limit"
    ~expect:[ "comment_length" ]
    (checks
       (length ~path:"src/lib/m.mli"
          ("(** M. *)\n\nval x : int\n" ^ doc 3 ^ "\n")));
  case "comment_length: a doc on a record field is an item doc"
    ~expect:[ "comment_length" ]
    (checks
       (length ~path:"src/lib/m.mli"
          ("(** M. *)\n\ntype t = {\n  a : int;  " ^ doc 3 ^ "\n}\n(** T. *)\n")));
  case "comment_length: the file's own doc is held to the module limit"
    ~expect:[]
    (checks (length ~path:"src/lib/m.mli" (doc 3 ^ "\nval x : int\n")));
  case "comment_length: a long file doc fails" ~expect:[ "1" ]
    (lines_of
       (length ~path:"src/lib/m.mli" (doc 4 ^ "\n\nval x : int\n(** X. *)\n")));
  case "comment_length: tests and files outside the trees pass" ~expect:[]
    (checks (length ~path:"tools/lib/m.ml" (comment 9)));
  case "comment_length: an untouched long comment passes in a diff" ~expect:[]
    (checks
       (length
          ~changed:(changed "src/lib/m.ml 1\nsrc/lib/n.ml 3\n")
          ("let x = 1\n" ^ comment 4 ^ "\n")));
  case "comment_length: a long comment with a changed line fails"
    ~expect:[ "comment_length" ]
    (checks
       (length
          ~changed:(changed "src/lib/m.ml 4\n")
          ("let x = 1\n" ^ comment 4 ^ "\n")));
  case "comment_length: a malformed changed line is an error"
    ~expect:[ "expected 'PATH LINE', got 'src/lib/m.ml'" ]
    (match Changed_lines.parse "src/lib/m.ml\n" with
    | Ok _ -> []
    | Error e -> [ e ]);
  case "config: comment_length trees and limits are read"
    ~expect:[ "src"; "8"; "8"; "4" ]
    (match
       Config.parse
         "root .\n\
          comment_length src\n\
          max_comment_lines 8\n\
          max_module_doc_lines 8\n\
          max_item_doc_lines 4\n"
     with
    | Ok c ->
        c.comment_length_roots
        @ List.map string_of_int
            [
              c.max_comment_lines; c.max_module_doc_lines; c.max_item_doc_lines;
            ]
    | Error e -> [ e ])

let () =
  let classify path =
    if Source_tree.in_library_dir Config.default path then [ "library" ] else []
  in
  case "library checks reach files in nested source directories"
    ~expect:[ "library" ]
    (classify "src/games/pokemon/frlg/actions/lib/rng/static_rng.ml");
  case "library checks do not reach a sibling test directory" ~expect:[]
    (classify "src/games/pokemon/frlg/actions/test/rng/test_static_rng.ml")

let () =
  let check before after =
    [ string_of_bool (Comment_only.equal_code before after) ]
  in
  case "comment_only: single-line comment edit is equal" ~expect:[ "true" ]
    (check "(* old *)\nlet x = 1\n" "(* new *)\nlet x = 1\n");
  case "comment_only: multi-line comment shifting string lines is equal"
    ~expect:[ "true" ]
    (check "let s = \"hello\"\n"
       "(* line 1\n   line 2\n   line 3 *)\nlet s = \"hello\"\n");
  case "comment_only: nested comment edit is equal" ~expect:[ "true" ]
    (check "(* outer (* inner *) *)\nlet x = 1\n" "let x = 1\n");
  case "comment_only: doc comment edit is equal" ~expect:[ "true" ]
    (check "(** old doc *)\nlet x = 1\n" "(** new doc *)\nlet x = 1\n");
  case "comment_only: comment edit beside string containing comment delimiters"
    ~expect:[ "true" ]
    (check "(* a *)\nlet s = \"(* not a comment *)\"\n"
       "(* b *)\nlet s = \"(* not a comment *)\"\n");
  case "comment_only: editing inside string containing comment delimiters"
    ~expect:[ "false" ]
    (check "let s = \"(* old *)\"\n" "let s = \"(* new *)\"\n");
  case "comment_only: comment edit beside raw string containing delimiters"
    ~expect:[ "true" ]
    (check "(* a *)\nlet s = {|(* raw *)|}\nlet t = {id|(* raw2 *)|id}\n"
       "(* b *)\nlet s = {|(* raw *)|}\nlet t = {id|(* raw2 *)|id}\n");
  case "comment_only: editing inside raw string" ~expect:[ "false" ]
    (check "let s = {|(* old *)|}\n" "let s = {|(* new *)|}\n");
  case "comment_only: comment edit beside quote char literal" ~expect:[ "true" ]
    (check "(* a *)\nlet c = '\"'\nlet d = '\\\\'\n"
       "(* b *)\nlet c = '\"'\nlet d = '\\\\'\n");
  case "comment_only: attribute change is not comment-only" ~expect:[ "false" ]
    (check "let x = 1 [@@warning \"-32\"]\n" "let x = 1\n");
  case "comment_only: expression attribute change is not comment-only"
    ~expect:[ "false" ]
    (check "let f x = (x [@warning \"-32\"])\n" "let f x = (x)\n");
  case "comment_only: code and comment change is not comment-only"
    ~expect:[ "false" ]
    (check "(* old *)\nlet x = 1\n" "(* new *)\nlet x = 2\n");
  case "comment_only: lex error in before returns false" ~expect:[ "false" ]
    (check "(* unclosed\nlet x = 1\n" "(* unclosed\nlet x = 1\n");
  case "comment_only: lex error in after returns false" ~expect:[ "false" ]
    (check "let s = \"ok\"\n" "let s = \"unclosed\n")

(* --- duplicate_functions --- *)

let parse_at path text =
  match Parsed_source.parse ~path text with
  | Ok src -> src
  | Error f -> failwith (Finding.to_string f)

let clone_a =
  "let compute_alpha x y =\n\
  \  let step1 = x + 1 in\n\
  \  let step2 = y + 2 in\n\
  \  let step3 = step1 * step2 in\n\
  \  let step4 = step3 - x in\n\
  \  let step5 = step4 + y in\n\
  \  let step6 = if step5 > 10 then step5 else step5 + 3 in\n\
  \  let step7 = step6 * 2 in\n\
  \  let step8 = step7 - 1 in\n\
  \  let step9 = step8 + step1 in\n\
  \  let step10 = step9 + step2 in\n\
  \  (step10, step6)\n"

let clone_b =
  "let compute_beta a b =\n\
  \  let s1 = a + 1 in\n\
  \  let s2 = b + 2 in\n\
  \  let s3 = s1 * s2 in\n\
  \  let s4 = s3 - a in\n\
  \  let s5 = s4 + b in\n\
  \  let s6 = if s5 > 10 then s5 else s5 + 3 in\n\
  \  let s7 = s6 * 2 in\n\
  \  let s8 = s7 - 1 in\n\
  \  let s9 = s8 + s1 in\n\
  \  let s10 = s9 + s2 in\n\
  \  (s10, s6)\n"

let different_fn =
  "let compute_gamma a b =\n\
  \  let s1 = a + 1 in\n\
  \  let s2 = b + 2 in\n\
  \  let s3 = s1 + s2 in\n\
  \  let s4 = s3 - a in\n\
  \  let s5 = s4 + b in\n\
  \  let s6 = if s5 > 10 then s5 else s5 + 3 in\n\
  \  let s7 = s6 * 2 in\n\
  \  let s8 = s7 - 1 in\n\
  \  let s9 = s8 + s1 in\n\
  \  let s10 = s9 + s2 in\n\
  \  (s10, s6)\n"

let small_fn_a = "let small_a x y =\n  let z = x + y in\n  z * 2\n"
let small_fn_b = "let small_b a b =\n  let c = a + b in\n  c * 2\n"

let dup_severities ~changed sources =
  Duplicate_functions.check ~changed sources
  |> List.map (fun (f : Finding.t) ->
         f.check ^ if f.severity = Advisory then " advisory" else " error")

let () =
  let pair =
    [ parse_at "src/a/lib/a.ml" clone_a; parse_at "src/b/lib/b.ml" clone_b ]
  in
  case "duplicate_functions: alpha-equivalent clones are advisory in whole-tree"
    ~expect:[ "duplicate_functions advisory" ]
    (dup_severities ~changed:Changed_lines.all pair);
  case "duplicate_functions: touched clone is an error in diff mode"
    ~expect:[ "duplicate_functions error" ]
    (dup_severities ~changed:(changed_at "src/b/lib/b.ml 5\n") pair);
  case "duplicate_functions: untouched clone pair is ignored in diff mode"
    ~expect:[]
    (dup_severities ~changed:(changed_at "src/other/lib/c.ml 1\n") pair);
  case "duplicate_functions: small identical functions are ignored" ~expect:[]
    (dup_severities ~changed:Changed_lines.all
       [
         parse_at "src/a/lib/a.ml" small_fn_a;
         parse_at "src/b/lib/b.ml" small_fn_b;
       ]);
  case "duplicate_functions: structurally different functions are ignored"
    ~expect:[]
    (dup_severities ~changed:Changed_lines.all
       [
         parse_at "src/a/lib/a.ml" clone_a;
         parse_at "src/b/lib/b.ml" different_fn;
       ])

let () =
  let bad =
    parse_at "src/games/pokemon/bdsp/actions/lib/a.ml"
      "let f p = ignore (Effects.subscribe p : string list)\n"
  in
  let ok =
    parse_at "src/games/pokemon/bdsp/actions/lib/b.ml"
      "let f p = Effects.with_probes p (fun () -> ())\n"
  in
  case "bare_subscribe: flags Effects.subscribe" ~expect:[ "bare_subscribe" ]
    (Bare_subscribe.check bad |> List.map (fun (f : Finding.t) -> f.check));
  case "bare_subscribe: allows Effects.with_probes" ~expect:[]
    (Bare_subscribe.check ok |> List.map (fun (f : Finding.t) -> f.check));
  case "bare_subscribe: in_scope excludes src/core/" ~expect:[ "false" ]
    [
      string_of_bool (Bare_subscribe.in_scope "src/core/effects/lib/effects.ml");
    ];
  case "bare_subscribe: in_scope includes src/games/" ~expect:[ "true" ]
    [
      string_of_bool
        (Bare_subscribe.in_scope "src/games/pokemon/bdsp/actions/lib/a.ml");
    ]

let () = if !failures > 0 then exit 1
