(** The linter's settings, read from a file of [key value...] lines ([#] starts
    a comment) so the code names no project. Each field below is set by the key
    of its name, or the singular for a list; a list's key may repeat. Paths are
    relative to the working directory. *)

type layer = { name : string; pattern : string list }
(** A [layer NAME PATTERN] line: dune directories matching the pattern belong to
    the layer, first match wins. A pattern is [/]-separated segments: a literal,
    [{var}] (one segment, bound to [var]) or a final [**]. *)

type family = { layer : string; var : string; members : string list }
(** A [family LAYER VAR VALUE...] line: a placement binding [var] may link
    [layer] only when its value is a member. *)

type t = {
  roots : string list;  (** [root DIR]: the trees to scan. *)
  skip_dirs : string list;
      (** [skip_dir NAME]: never entered ([_build] and dot names never are). *)
  test_dirs : string list;
      (** [test_dir NAME]: its OCaml files skip the code checks. *)
  library_dir : string;
      (** [library_dir NAME] (default [lib]): where [.mli] coverage and magic
          numbers apply. *)
  exceptions_file : string option;
      (** [exceptions FILE]: the waivers ({!Lint_exceptions}). *)
  max_waivers : (string * int) list;
      (** [max_waivers CHECK N]: at most [N] active waivers for [CHECK]. *)
  no_exceptions_roots : string list;
      (** [no_exceptions DIR]: no raising or catching ({!No_exceptions}). *)
  interface_docs_roots : string list;
      (** [interface_docs DIR]: every library item documented
          ({!Interface_docs}). *)
  max_function_lines : int;  (** Threshold of {!Function_length}. *)
  max_function_avg_depth : float;  (** Threshold of {!Nesting}. *)
  max_function_depth : int;  (** Threshold of {!Nesting}. *)
  max_file_avg_depth : float;  (** Threshold of {!Nesting}. *)
  max_file_lines : int;  (** Threshold of {!File_length} for an [.ml]. *)
  max_interface_lines : int;  (** Threshold of {!File_length} for an [.mli]. *)
  complexity_advisory : int;
      (** {!Complexity} above it is advisory, or an error when touched. *)
  max_complexity : int;
      (** Hard ceiling of {!Complexity}: always an error above it. *)
  flat_constants_max : int;  (** Threshold of {!Flat_constants}. *)
  layers : layer list;  (** The [layer] lines, in order. *)
  allowed : (string * string list) list;
      (** [allow NAME DEP...]: the layers [NAME] may use ([*] = any), when every
          variable both bind has the same value. *)
  families : family list;  (** The [family] lines. *)
  never_links : (string list * string list) list;
      (** [never_links PATTERN LIB...]: directories matching it link none of the
          libraries, even indirectly ({!Never_links}). *)
  doc_listing : string list;
      (** Registration values a doc comment may not list ({!Doc_listing}). *)
  comment_provenance_roots : string list;
      (** Trees {!Comment_provenance} checks. *)
  provenance_phrases : string list;
      (** [provenance_phrase WORD...]: words a comment there may not hold. *)
  comment_length_roots : string list;  (** Trees {!Comment_length} checks. *)
  max_comment_lines : int;  (** The most lines of an [.ml] comment. *)
  max_module_doc_lines : int;
      (** The most lines of an [.mli] comment not on an item. *)
  max_item_doc_lines : int;
      (** The most lines of a doc on a type, value, constructor or field. *)
}
(** Every setting of a config file. *)

val default : t
(** Thresholds from [dayfine/trading]; no roots, no layers. *)

val parse : string -> (t, string) result
(** [parse text] reads a config file's contents. Unknown keys, malformed
    numbers, [allow] and [family] lines naming an undeclared layer and an empty
    root list are errors. *)
