open Parsetree
module SMap = Map.Make (String)

let min_lines = 12
let min_ast_nodes = 25
let initial_groups = 128

type occurrence = {
  path : string;
  name : string;
  start_line : int;
  end_line : int;
}

let fresh counter =
  let n = !counter in
  incr counter;
  "v" ^ string_of_int n

let count_ast_nodes expr =
  let count = ref 0 in
  let default = Ast_iterator.default_iterator in
  let expr_fn self e =
    incr count;
    default.expr self e
  in
  let pat_fn self p =
    incr count;
    default.pat self p
  in
  let iter = { default with expr = expr_fn; pat = pat_fn } in
  iter.expr iter expr;
  !count

let rename_pat env pat =
  let pat_fn (self : Ast_mapper.mapper) p =
    let p = { p with ppat_attributes = [] } in
    match p.ppat_desc with
    | Ppat_var { txt; loc } ->
        let v = Option.value ~default:txt (SMap.find_opt txt env) in
        { p with ppat_desc = Ppat_var { txt = v; loc } }
    | Ppat_alias (inner, { txt; loc }) ->
        let inner = self.pat self inner in
        let v = Option.value ~default:txt (SMap.find_opt txt env) in
        { p with ppat_desc = Ppat_alias (inner, { txt = v; loc }) }
    | _ -> Ast_mapper.default_mapper.pat self p
  in
  let mapper =
    {
      Ast_mapper.default_mapper with
      pat = pat_fn;
      attributes = (fun _ _ -> []);
      location = (fun _ _ -> Location.none);
    }
  in
  mapper.pat mapper pat

let bind_pat counter env pat =
  let env_ref = ref env in
  let pat_fn (self : Ast_mapper.mapper) p =
    let p = { p with ppat_attributes = [] } in
    match p.ppat_desc with
    | Ppat_var { txt; loc } ->
        let v = fresh counter in
        env_ref := SMap.add txt v !env_ref;
        { p with ppat_desc = Ppat_var { txt = v; loc } }
    | Ppat_alias (inner, { txt; loc }) ->
        let inner = self.pat self inner in
        let v = fresh counter in
        env_ref := SMap.add txt v !env_ref;
        { p with ppat_desc = Ppat_alias (inner, { txt = v; loc }) }
    | Ppat_or (p1, p2) ->
        let p1 = self.pat self p1 in
        let p2 = rename_pat !env_ref p2 in
        { p with ppat_desc = Ppat_or (p1, p2) }
    | _ -> Ast_mapper.default_mapper.pat self p
  in
  let mapper =
    {
      Ast_mapper.default_mapper with
      pat = pat_fn;
      attributes = (fun _ _ -> []);
      location = (fun _ _ -> Location.none);
    }
  in
  let pat' = mapper.pat mapper pat in
  (pat', !env_ref)

let norm_ident env (lid : Longident.t Location.loc) =
  match lid.txt with
  | Longident.Lident name -> (
      match SMap.find_opt name env with
      | Some v -> { Location.txt = Longident.Lident v; loc = Location.none }
      | None -> { lid with loc = Location.none })
  | _ -> { lid with loc = Location.none }

let rec norm_expr counter env expr =
  let mapper =
    {
      Ast_mapper.default_mapper with
      expr = (fun self e -> norm_expr_node counter env self e);
      attributes = (fun _ _ -> []);
      location = (fun _ _ -> Location.none);
    }
  in
  mapper.expr mapper expr

and norm_expr_node counter env self e =
  let e = { e with pexp_attributes = []; pexp_loc = Location.none } in
  match e.pexp_desc with
  | Pexp_ident lid -> { e with pexp_desc = Pexp_ident (norm_ident env lid) }
  | Pexp_function (params, constraint_, body) ->
      { e with pexp_desc = norm_function counter env params constraint_ body }
  | Pexp_let (rec_flag, vbs, body) ->
      { e with pexp_desc = norm_let counter env rec_flag vbs body }
  | Pexp_letop letop -> { e with pexp_desc = norm_letop counter env letop }
  | Pexp_match (scrutinee, cases) ->
      let s = norm_expr counter env scrutinee in
      let cs = List.map (norm_case counter env) cases in
      { e with pexp_desc = Pexp_match (s, cs) }
  | Pexp_try (scrutinee, cases) ->
      let s = norm_expr counter env scrutinee in
      let cs = List.map (norm_case counter env) cases in
      { e with pexp_desc = Pexp_try (s, cs) }
  | Pexp_for (pat, lo, hi, dir, body) ->
      let lo = norm_expr counter env lo in
      let hi = norm_expr counter env hi in
      let pat, env' = bind_pat counter env pat in
      let body = norm_expr counter env' body in
      { e with pexp_desc = Pexp_for (pat, lo, hi, dir, body) }
  | _ -> Ast_mapper.default_mapper.expr self e

and norm_param counter env p =
  let mk desc = { pparam_loc = Location.none; pparam_desc = desc } in
  match p.pparam_desc with
  | Pparam_val (lbl, default, pat) ->
      let default = Option.map (norm_expr counter env) default in
      let pat, env' = bind_pat counter env pat in
      (mk (Pparam_val (lbl, default, pat)), env')
  | Pparam_newtype name ->
      (mk (Pparam_newtype { name with loc = Location.none }), env)

and norm_params counter env params =
  let step (acc, cur_env) p =
    let p', next_env = norm_param counter cur_env p in
    (p' :: acc, next_env)
  in
  let rev_params, env' = List.fold_left step ([], env) params in
  (List.rev rev_params, env')

and norm_case counter env c =
  let pc_lhs, env' = bind_pat counter env c.pc_lhs in
  let pc_guard = Option.map (norm_expr counter env') c.pc_guard in
  let pc_rhs = norm_expr counter env' c.pc_rhs in
  { pc_lhs; pc_guard; pc_rhs }

and norm_function counter env params constraint_ body =
  let params, env' = norm_params counter env params in
  let body =
    match body with
    | Pfunction_body e -> Pfunction_body (norm_expr counter env' e)
    | Pfunction_cases (cases, _, _) ->
        Pfunction_cases
          (List.map (norm_case counter env') cases, Location.none, [])
  in
  Pexp_function (params, constraint_, body)

and norm_let counter env rec_flag vbs body =
  let bind_vb (acc, cur_env) vb =
    let pat, next_env = bind_pat counter cur_env vb.pvb_pat in
    ( { vb with pvb_pat = pat; pvb_attributes = []; pvb_loc = Location.none }
      :: acc,
      next_env )
  in
  let rev_vbs, env' = List.fold_left bind_vb ([], env) vbs in
  let expr_env =
    match rec_flag with Asttypes.Recursive -> env' | Nonrecursive -> env
  in
  let vbs =
    List.rev rev_vbs
    |> List.map (fun vb ->
           { vb with pvb_expr = norm_expr counter expr_env vb.pvb_expr })
  in
  Pexp_let (rec_flag, vbs, norm_expr counter env' body)

and norm_letop counter env { let_; ands; body } =
  let norm_bop (acc, cur_env) bop =
    let pbop_exp = norm_expr counter env bop.pbop_exp in
    let pbop_pat, next_env = bind_pat counter cur_env bop.pbop_pat in
    let bop' =
      {
        pbop_op = { bop.pbop_op with loc = Location.none };
        pbop_pat;
        pbop_exp;
        pbop_loc = Location.none;
      }
    in
    (bop' :: acc, next_env)
  in
  let rev_bops, env' = List.fold_left norm_bop ([], env) (let_ :: ands) in
  match List.rev rev_bops with
  | let_' :: ands' ->
      Pexp_letop
        { let_ = let_'; ands = ands'; body = norm_expr counter env' body }
  | [] -> Pexp_letop { let_; ands; body = norm_expr counter env' body }

let normalize expr =
  let counter = ref 0 in
  let normalized = norm_expr counter SMap.empty expr in
  Format.asprintf "%a" Pprintast.expression normalized

let is_non_trivial (fb : Parsed_source.function_binding) =
  let lines = fb.end_line - fb.start_line + 1 in
  lines >= min_lines && count_ast_nodes fb.body >= min_ast_nodes

let collect_groups sources =
  let table = Hashtbl.create initial_groups in
  let add_binding (src : Parsed_source.t) (fb : Parsed_source.function_binding)
      =
    if is_non_trivial fb then
      let key = normalize fb.body in
      let occ =
        {
          path = src.path;
          name = fb.name;
          start_line = fb.start_line;
          end_line = fb.end_line;
        }
      in
      let prev = Option.value ~default:[] (Hashtbl.find_opt table key) in
      Hashtbl.replace table key (occ :: prev)
  in
  List.iter
    (fun src ->
      List.iter (add_binding src) (Parsed_source.function_bindings src))
    sources;
  Hashtbl.fold (fun _ occs acc -> occs :: acc) table []

let make_finding ~make ~anchor dup =
  let message =
    Printf.sprintf "'%s' duplicates '%s' at %s:%d (identical normalised AST)"
      dup.name anchor.name anchor.path anchor.start_line
  in
  make ~check:"duplicate_functions" ~path:dup.path ~line:dup.start_line message

let is_touched changed occ =
  Changed_lines.touches changed ~path:occ.path ~first:occ.start_line
    ~last:occ.end_line

let diff_group_findings changed sorted =
  match List.partition (is_touched changed) sorted with
  | [], _ -> []
  | dups, anchor :: _ ->
      List.map (make_finding ~make:Finding.error ~anchor) dups
  | anchor :: dups, [] ->
      List.map (make_finding ~make:Finding.error ~anchor) dups

let group_findings ~changed occs =
  let by_loc a b = compare (a.path, a.start_line) (b.path, b.start_line) in
  match List.sort by_loc occs with
  | [] | [ _ ] -> []
  | first :: rest when Changed_lines.is_all changed ->
      List.map (make_finding ~make:Finding.advisory ~anchor:first) rest
  | sorted -> diff_group_findings changed sorted

let check ~changed sources =
  collect_groups sources |> List.concat_map (group_findings ~changed)
