open Parsetree

let check_name = "comment_length"

(* Lines with text; a doc's leading [*] is a delimiter, not text. *)
let text_lines text =
  let body =
    if String.starts_with ~prefix:"*" text then
      String.sub text 1 (String.length text - 1)
    else text
  in
  String.split_on_char '\n' body
  |> List.filter (fun l -> String.trim l <> "")
  |> List.length

let doc_offsets attrs =
  List.filter_map
    (fun (a : attribute) ->
      if a.attr_name.txt = "ocaml.doc" then Some a.attr_loc.loc_start.pos_cnum
      else None)
    attrs

(* [visit], noting the docs [attrs_of] finds on the node first. *)
let noting note attrs_of visit self x =
  note (attrs_of x);
  visit self x

(* The offsets of the docs on a type, value, constructor or field. *)
let item_doc_offsets text =
  let found = ref [] in
  let note attrs = found := doc_offsets attrs @ !found in
  let d = Ast_iterator.default_iterator in
  let it =
    {
      d with
      value_description =
        noting note (fun x -> x.pval_attributes) d.value_description;
      type_declaration =
        noting note (fun x -> x.ptype_attributes) d.type_declaration;
      constructor_declaration =
        noting note (fun x -> x.pcd_attributes) d.constructor_declaration;
      label_declaration =
        noting note (fun x -> x.pld_attributes) d.label_declaration;
      extension_constructor =
        noting note (fun x -> x.pext_attributes) d.extension_constructor;
    }
  in
  match Parse.interface (Lexing.from_string text) with
  | sg ->
      it.signature it sg;
      !found
  | exception _ -> []

type over = { line : int; lines : int; limit : int; what : string }

let blank_before text offset = String.trim (String.sub text 0 offset) = ""

let limit_of (c : Config.t) ~path text =
  if Filename.check_suffix path ".ml" then fun _ ->
    (c.max_comment_lines, "comment")
  else
    let items = item_doc_offsets text in
    fun (cm : Lexed_comments.t) ->
      if List.mem cm.offset items && not (blank_before text cm.offset) then
        ( c.max_item_doc_lines,
          "doc comment of a type, value, constructor or field" )
      else (c.max_module_doc_lines, "interface comment")

let hint path =
  if Filename.check_suffix path ".ml" then "say why, briefly; the code says how"
  else "an interface says what and why, briefly; the how goes in the .ml"

let over_finding ~path o =
  Finding.error ~check:check_name ~path ~line:o.line
    (Printf.sprintf "%s of %d lines (limit %d): %s (R35)" o.what o.lines o.limit
       (hint path))

let in_scope (c : Config.t) path =
  (Filename.check_suffix path ".ml" || Filename.check_suffix path ".mli")
  && Source_tree.under_comment_length_root c path

(* The comment's lines, first to last, in the file. *)
let span (cm : Lexed_comments.t) =
  let breaks = List.length (String.split_on_char '\n' cm.text) - 1 in
  (cm.line, cm.line + breaks)

let overs c ~changed ~path text =
  let limit = limit_of c ~path text in
  List.filter_map
    (fun (cm : Lexed_comments.t) ->
      let max, what = limit cm and lines = text_lines cm.text in
      let first, last = span cm in
      if lines > max && Changed_lines.touches changed ~path ~first ~last then
        Some { line = cm.line; lines; limit = max; what }
      else None)
    (Lexed_comments.read text)

let check c ~changed ~path text =
  if not (in_scope c path) then []
  else List.map (over_finding ~path) (overs c ~changed ~path text)
