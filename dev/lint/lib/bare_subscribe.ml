open Parsetree

let in_scope path =
  match String.split_on_char '/' path with
  | "src" :: "core" :: _ -> false
  | "src" :: _ -> true
  | _ -> false

let is_effects_subscribe (lid : Longident.t) =
  match lid with
  | Ldot (Lident "Effects", "subscribe") -> true
  | Ldot (Ldot (_, "Effects"), "subscribe") -> true
  | _ -> false

let finding (src : Parsed_source.t) (loc : Location.t) =
  Finding.error ~check:"bare_subscribe" ~path:src.path
    ~line:loc.loc_start.pos_lnum
    "bare Effects.subscribe outside src/core/; use Effects.with_probes so \
     probes are always unsubscribed"

let default = Ast_iterator.default_iterator

let check (src : Parsed_source.t) =
  let found = ref [] in
  let expr self e =
    (match e.pexp_desc with
    | Pexp_ident { txt; _ } when is_effects_subscribe txt ->
        found := finding src e.pexp_loc :: !found
    | _ -> ());
    default.expr self e
  in
  let iterator = { default with expr } in
  iterator.structure iterator src.structure;
  List.rev !found
