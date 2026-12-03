module J = Json_field
module Level_up_policy = Pokemon_battle.Level_up_policy

type use = { member : Action_args.member; policy : Level_up_policy.policy }

type goal = {
  use : use;
  target_level : int;
  species : string option;
  moves : string list;
  max_candies : int;
}

let max_level = 100
let min_target = 2
let default_max_candies = max_level - 1
let ( let* ) = Result.bind
let ( let+ ) = J.( let+ )

(* Decoding is in two steps. The Json_field reads fail on a field missing or
   of the wrong type, and Action_args.decode turns that into [bad_args]; what
   they cannot check is checked after, here. *)
let bad_args fmt =
  Printf.ksprintf
    (fun e -> Error (Pokemon_engine.Failure.cause ~repeats:true "bad_args" e))
    fmt

(* The fields as read, before the checks; [where] names each in a message. *)
type rule_read = { rule_where : string; learn : string; replacing : string }

type use_read = {
  use_where : string;
  member_read : Action_args.member;
  rules : rule_read list;
  evolve : Yojson.Safe.t option;
  keep_read : string list;
}

type goal_read = {
  use_read : use_read;
  target_read : int;
  species_read : string option;
  moves_read : string list;
  max_candies_read : int option;
}

(* Each record's fields are read last field first, the order in which the
   decoder that raised read them, so args with two bad fields report the same
   one. *)
let read_rule ~where args =
  let* replacing = J.string ~where "replacing" args in
  let+ learn = J.string ~where "move" args in
  { rule_where = where; learn; replacing }

let strings_or_none ~where name args =
  match J.find name args with
  | None -> Ok []
  | Some v -> J.strings (where ^ name) v

let read_use ~where args =
  let* keep_read = strings_or_none ~where "keep_moves" args in
  let* rules = J.records ~where "learn" args read_rule in
  let+ member_read = Action_args.member ~where args in
  let evolve = J.find "evolve" args in
  { use_where = where; member_read; rules; evolve; keep_read }

let max_candies ~where args =
  if J.has "max_candies" args then
    Result.map Option.some (J.int ~where "max_candies" args)
  else Ok None

let read_goal ~where args =
  let* max_candies_read = max_candies ~where args in
  let* moves_read = strings_or_none ~where "expect_moves" args in
  let* species_read = J.string_opt ~where "expect_species" args in
  let* target_read = J.int ~where "target_level" args in
  let+ use_read = read_use ~where args in
  { use_read; target_read; species_read; moves_read; max_candies_read }

let check_rule ~keep (r : rule_read) =
  if r.learn = r.replacing then
    bad_args "%sreplacing is the move itself, %s" r.rule_where r.learn
  else if List.mem r.replacing keep then
    bad_args "%sreplacing is %s, a kept move" r.rule_where r.replacing
  else
    Ok
      {
        Level_up_policy.learn = r.learn;
        replacing = Level_up_policy.Named r.replacing;
      }

let check_rules ~keep rules =
  List.fold_left
    (fun checked r ->
      let* checked = checked in
      let* rule = check_rule ~keep r in
      Ok (checked @ [ rule ]))
    (Ok []) rules

let check_evolve ~where = function
  | Some (`Bool b) -> Ok b
  | Some _ -> bad_args "%sevolve is not true or false" where
  | None -> bad_args "%sevolve is missing" where

let check_use (u : use_read) =
  let keep = u.keep_read in
  let* rules = check_rules ~keep u.rules in
  let* evolve = check_evolve ~where:u.use_where u.evolve in
  Ok { member = u.member_read; policy = { rules; evolve; keep } }

let in_range ~where name ~low ~high n =
  if n < low || n > high then
    bad_args "%s%s is %d, not %d..%d" where name n low high
  else Ok n

let check_max_candies ~where = function
  | None -> Ok default_max_candies
  | Some n -> in_range ~where "max_candies" ~low:1 ~high:default_max_candies n

let check_goal (g : goal_read) =
  let where = g.use_read.use_where in
  let* use = check_use g.use_read in
  let* target_level =
    in_range ~where "target_level" ~low:min_target ~high:max_level g.target_read
  in
  let* max_candies = check_max_candies ~where g.max_candies_read in
  Ok
    {
      use;
      target_level;
      species = g.species_read;
      moves = g.moves_read;
      max_candies;
    }

let decode_use args =
  let* u = Action_args.decode ~action:"use_rare_candy" read_use args in
  check_use u

let decode_goal args =
  let* g = Action_args.decode ~action:"candy_level" read_goal args in
  check_goal g

let describe_use u =
  Printf.sprintf "%s, learn %s, %s"
    (Action_args.member_to_string u.member)
    (match u.policy.rules with
    | [] -> "nothing offered"
    | rules -> String.concat ", " (List.map Level_up_policy.describe_rule rules))
    (if u.policy.evolve then "evolve" else "no evolution")
  ^
  match u.policy.keep with
  | [] -> ""
  | keep -> ", keeping " ^ String.concat ", " keep

let describe_goal g =
  Printf.sprintf "%s to Lv %d (at most %d candies)%s%s" (describe_use g.use)
    g.target_level g.max_candies
    (match g.species with Some s -> ", then a " ^ s | None -> "")
    (match g.moves with
    | [] -> ""
    | moves -> ", knowing " ^ String.concat ", " moves)

let names (use : use) (m : Room_policy.member) =
  match use.member with
  | Action_args.Species s -> m.species = s
  | Slot n -> m.slot = n

let knows_kept keep (m : Room_policy.member) =
  match m.moves with
  | Some moves -> List.for_all (fun k -> List.mem k moves) keep
  | None -> false

let no_member_keeping (use : use) =
  Pokemon_engine.Failure.cause ~repeats:true "no_member_keeping"
    (Printf.sprintf "no %s knowing %s in the party as read"
       (Action_args.member_to_string use.member)
       (String.concat ", " use.policy.keep))

let keeping_slot (use : use) members =
  let keeping m = names use m && knows_kept use.policy.keep m in
  Option.to_result ~none:(no_member_keeping use)
    (Option.map
       (fun (m : Room_policy.member) -> m.slot)
       (List.find_opt keeping members))
