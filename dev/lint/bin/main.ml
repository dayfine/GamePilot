open Ocaml_lint

let usage =
  "usage: main CONFIG [CHANGED]\n\
  \       main --comment-only BEFORE AFTER\n\
   Runs every check configured in CONFIG; paths are relative to the working \
   directory. With CHANGED (dev/lint/changed_lines.sh's output), long comments \
   fail only where they hold a changed line. With --comment-only, exits 0 iff \
   BEFORE and AFTER have identical OCaml token streams outside comments."

let fail message =
  prerr_endline message;
  exit 2

let read file = In_channel.with_open_bin file In_channel.input_all

let load_config file =
  match Config.parse (read file) with
  | Ok c -> c
  | Error e -> fail (file ^ ": " ^ e)

let load_changed file =
  match Changed_lines.parse (read file) with
  | Ok changed -> changed
  | Error e -> fail (file ^ ": " ^ e)

let report findings =
  List.iter (fun f -> print_endline (Finding.to_string f)) findings;
  let is_error (f : Finding.t) = f.severity = Error in
  match List.length (List.filter is_error findings) with
  | 0 -> print_endline "ocaml_lint: ok"
  | n ->
      Printf.printf "ocaml_lint: %d finding(s)\n" n;
      exit 1

let lint ?changed file =
  match All_checks.run ?changed (load_config file) with
  | Ok findings -> report findings
  | Error e -> fail e

let comment_only before after =
  let ok =
    try Comment_only.equal_code (read before) (read after)
    with Sys_error _ -> false
  in
  if ok then exit 0 else exit 1

let () =
  match Sys.argv with
  | [| _; "--comment-only"; before; after |] -> comment_only before after
  | [| _; file |] -> lint file
  | [| _; file; changed |] -> lint ~changed:(load_changed changed) file
  | _ -> fail usage
