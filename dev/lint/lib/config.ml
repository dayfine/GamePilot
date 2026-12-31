type layer = { name : string; pattern : string list }
type family = { layer : string; var : string; members : string list }

type t = {
  roots : string list;
  skip_dirs : string list;
  test_dirs : string list;
  library_dir : string;
  exceptions_file : string option;
  max_waivers : (string * int) list;
  no_exceptions_roots : string list;
  interface_docs_roots : string list;
  max_function_lines : int;
  max_function_avg_depth : float;
  max_function_depth : int;
  max_file_avg_depth : float;
  max_file_lines : int;
  max_interface_lines : int;
  complexity_advisory : int;
  max_complexity : int;
  flat_constants_max : int;
  layers : layer list;
  allowed : (string * string list) list;
  families : family list;
  never_links : (string list * string list) list;
  doc_listing : string list;
  comment_provenance_roots : string list;
  provenance_phrases : string list;
  comment_length_roots : string list;
  max_comment_lines : int;
  max_module_doc_lines : int;
  max_item_doc_lines : int;
}

let default =
  {
    roots = [];
    skip_dirs = [];
    test_dirs = [];
    library_dir = "lib";
    exceptions_file = None;
    max_waivers = [];
    no_exceptions_roots = [];
    interface_docs_roots = [];
    max_function_lines = 50;
    max_function_avg_depth = 3.0;
    max_function_depth = 5;
    max_file_avg_depth = 2.5;
    max_file_lines = 300;
    max_interface_lines = 300;
    complexity_advisory = 10;
    max_complexity = 20;
    flat_constants_max = 15;
    layers = [];
    allowed = [];
    families = [];
    never_links = [];
    doc_listing = [];
    comment_provenance_roots = [];
    provenance_phrases = [];
    comment_length_roots = [];
    max_comment_lines = 8;
    max_module_doc_lines = 8;
    max_item_doc_lines = 4;
  }

let words line =
  String.split_on_char ' ' line
  |> List.concat_map (String.split_on_char '\t')
  |> List.filter (fun w -> w <> "")

let int_value key v =
  match int_of_string_opt v with
  | Some n -> Ok n
  | None -> Error (Printf.sprintf "%s: '%s' is not an integer" key v)

let float_value key v =
  match float_of_string_opt v with
  | Some f -> Ok f
  | None -> Error (Printf.sprintf "%s: '%s' is not a number" key v)

let set_threshold c key v =
  let ( let* ) = Result.bind in
  match key with
  | "max_function_lines" ->
      let* n = int_value key v in
      Ok { c with max_function_lines = n }
  | "max_function_avg_depth" ->
      let* f = float_value key v in
      Ok { c with max_function_avg_depth = f }
  | "max_function_depth" ->
      let* n = int_value key v in
      Ok { c with max_function_depth = n }
  | "max_file_avg_depth" ->
      let* f = float_value key v in
      Ok { c with max_file_avg_depth = f }
  | "max_file_lines" ->
      let* n = int_value key v in
      Ok { c with max_file_lines = n }
  | "max_interface_lines" ->
      let* n = int_value key v in
      Ok { c with max_interface_lines = n }
  | "complexity_advisory" ->
      let* n = int_value key v in
      Ok { c with complexity_advisory = n }
  | "max_complexity" ->
      let* n = int_value key v in
      Ok { c with max_complexity = n }
  | "flat_constants_max" ->
      let* n = int_value key v in
      Ok { c with flat_constants_max = n }
  | "max_comment_lines" ->
      let* n = int_value key v in
      Ok { c with max_comment_lines = n }
  | "max_module_doc_lines" ->
      let* n = int_value key v in
      Ok { c with max_module_doc_lines = n }
  | "max_item_doc_lines" ->
      let* n = int_value key v in
      Ok { c with max_item_doc_lines = n }
  | _ -> Error (Printf.sprintf "unknown key '%s'" key)

let set_max_waivers c check v =
  let ( let* ) = Result.bind in
  let* n = int_value ("max_waivers " ^ check) v in
  if n < 0 then
    Error (Printf.sprintf "max_waivers %s: '%s' must be non-negative" check v)
  else Ok { c with max_waivers = c.max_waivers @ [ (check, n) ] }

let apply_line c = function
  | [ "root"; dir ] -> Ok { c with roots = c.roots @ [ dir ] }
  | [ "skip_dir"; name ] -> Ok { c with skip_dirs = c.skip_dirs @ [ name ] }
  | [ "test_dir"; name ] -> Ok { c with test_dirs = c.test_dirs @ [ name ] }
  | [ "library_dir"; name ] -> Ok { c with library_dir = name }
  | [ "exceptions"; file ] -> Ok { c with exceptions_file = Some file }
  | [ "max_waivers"; check; v ] -> set_max_waivers c check v
  | [ "no_exceptions"; dir ] ->
      Ok { c with no_exceptions_roots = c.no_exceptions_roots @ [ dir ] }
  | [ "interface_docs"; dir ] ->
      Ok { c with interface_docs_roots = c.interface_docs_roots @ [ dir ] }
  | [ "layer"; name; pattern ] ->
      let layer = { name; pattern = String.split_on_char '/' pattern } in
      Ok { c with layers = c.layers @ [ layer ] }
  | "allow" :: name :: deps ->
      Ok { c with allowed = c.allowed @ [ (name, deps) ] }
  | "family" :: layer :: var :: members ->
      Ok { c with families = c.families @ [ { layer; var; members } ] }
  | "never_links" :: pattern :: (_ :: _ as libs) ->
      let rule = (String.split_on_char '/' pattern, libs) in
      Ok { c with never_links = c.never_links @ [ rule ] }
  | "doc_listing" :: (_ :: _ as values) ->
      Ok { c with doc_listing = c.doc_listing @ values }
  | [ "comment_provenance"; dir ] ->
      let roots = c.comment_provenance_roots @ [ dir ] in
      Ok { c with comment_provenance_roots = roots }
  | "provenance_phrase" :: (_ :: _ as phrase) ->
      let phrases = c.provenance_phrases @ [ String.concat " " phrase ] in
      Ok { c with provenance_phrases = phrases }
  | [ "comment_length"; dir ] ->
      Ok { c with comment_length_roots = c.comment_length_roots @ [ dir ] }
  | [ key; v ] -> set_threshold c key v
  | key :: _ -> Error (Printf.sprintf "malformed '%s' line" key)
  | [] -> Ok c

let check_layer_names c =
  let declared name = List.exists (fun l -> l.name = name) c.layers in
  let undeclared =
    List.concat_map (fun (name, deps) -> name :: deps) c.allowed
    @ List.map (fun (f : family) -> f.layer) c.families
    |> List.filter (fun n -> n <> "*" && not (declared n))
  in
  match (c.roots, undeclared) with
  | [], _ -> Error "no 'root' line"
  | _, n :: _ ->
      Error (Printf.sprintf "allow or family names undeclared layer '%s'" n)
  | _, [] -> Ok c

let apply_text_line c line =
  let trimmed = String.trim line in
  if trimmed = "" || trimmed.[0] = '#' then Ok c
  else apply_line c (words trimmed)

let parse text =
  let step (result, lineno) line =
    let located e = Printf.sprintf "line %d: %s" lineno e in
    let next c = Result.map_error located (apply_text_line c line) in
    (Result.bind result next, lineno + 1)
  in
  let result, _ =
    List.fold_left step (Ok default, 1) (String.split_on_char '\n' text)
  in
  Result.bind result check_layer_names
