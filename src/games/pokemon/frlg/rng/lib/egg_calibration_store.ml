(* GamePilot's own: the fork keeps EggCalibrationHistories in memory for one
   program run (PokemonFRLG_EggRng.cpp); a console keeps them here per egg
   target and side. *)

module H = Rng_calibration_history
module EH = Egg_calibration_histories
module J = Json_field

type side = {
  calibrations : H.calibrations;
  wild_uncertain : H.uncertain;
  egg_uncertain : H.uncertain;
  wild : H.t;
  history : H.t;
}

type target = {
  held : H.state;
  pickup : H.state;
  compatibility : Egg_search.compatibility;
}

type saved = {
  target : target;
  held_side : side option;
  pickup_side : side option;
}

type t = saved list

let ( let* ) = Result.bind
let max_targets = 4

let side_of (h : EH.t) f =
  {
    calibrations = h.calibrations;
    wild_uncertain = h.wild_uncertain;
    egg_uncertain = h.egg_uncertain;
    wild = h.wild;
    history = EH.frame h f;
  }

let restore s f ~initial =
  let h : EH.t =
    {
      (EH.make initial) with
      calibrations = s.calibrations;
      wild_uncertain = s.wild_uncertain;
      egg_uncertain = s.egg_uncertain;
      wild = s.wild;
    }
  in
  EH.with_frame h f s.history

let side_in s : EH.frame -> side option = function
  | Held -> s.held_side
  | Pickup -> s.pickup_side

let find t target f =
  List.find_opt (fun s -> s.target = target) t
  |> Fun.flip Option.bind (fun s -> side_in s f)

let with_side t target (f : EH.frame) side =
  let old =
    List.find_opt (fun s -> s.target = target) t
    |> Option.value ~default:{ target; held_side = None; pickup_side = None }
  in
  let updated =
    match f with
    | Held -> { old with held_side = Some side }
    | Pickup -> { old with pickup_side = Some side }
  in
  let rest = List.filter (fun s -> s.target <> target) t in
  List.filteri (fun i _ -> i < max_targets) (updated :: rest)

let calibrations_json (c : H.calibrations) =
  `Assoc
    [
      ("seed_offset", `Float c.seed_offset);
      ("csf_offset", `Float c.csf_offset);
      ("ingame_offset", `Float c.ingame_offset);
    ]

let state_fields (s : H.state) =
  [ ("seed", `Int s.seed); ("advance", `Int s.advance) ]

let state_json s = `Assoc (state_fields s)

let history_json (h : H.t) =
  `List
    (List.map
       (fun (c, s) ->
         `Assoc (("calibrations", calibrations_json c) :: state_fields s))
       h.entries)

let attempt_json (c, hits) =
  `Assoc
    [
      ("calibrations", calibrations_json c);
      ("hits", `List (List.map state_json hits));
    ]

let uncertain_json (u : H.uncertain) = `List (List.map attempt_json u.attempts)

let side_json s =
  `Assoc
    [
      ("calibrations", calibrations_json s.calibrations);
      ("wild", history_json s.wild);
      ("wild_uncertain", uncertain_json s.wild_uncertain);
      ("egg_uncertain", uncertain_json s.egg_uncertain);
      ("history", history_json s.history);
    ]

let saved_json s =
  let side name =
    Option.fold ~none:[] ~some:(fun v -> [ (name, side_json v) ])
  in
  `Assoc
    ([
       ("held", state_json s.target.held);
       ("pickup", state_json s.target.pickup);
       ( "compatibility",
         `String (Egg_search.compatibility_name s.target.compatibility) );
     ]
    @ side "held_side" s.held_side
    @ side "pickup_side" s.pickup_side)

let to_json t = `List (List.map saved_json t)

let number ~where name fields =
  match J.find name fields with
  | Some (`Float f) -> Ok f
  | Some (`Int n) -> Ok (Float.of_int n)
  | Some _ -> J.error "%s%s must be a number." where name
  | None -> J.error "%s%s is missing." where name

let calibrations_of ~where fields : (H.calibrations, string) result =
  let* o = J.field ~where "calibrations" fields in
  let* o = J.as_object (where ^ "calibrations") o in
  let where = where ^ "calibrations." in
  let* seed_offset = number ~where "seed_offset" o in
  let* csf_offset = number ~where "csf_offset" o in
  let* ingame_offset = number ~where "ingame_offset" o in
  Ok { Rng_timings.seed_offset; csf_offset; ingame_offset }

let state_of ~where fields : (H.state, string) result =
  let* seed = J.int ~where "seed" fields in
  let* advance = J.int ~where "advance" fields in
  Ok { H.seed; advance }

let entry_of ~where fields =
  let* c = calibrations_of ~where fields in
  let* s = state_of ~where fields in
  Ok (c, s)

let attempt_of ~where fields =
  let* c = calibrations_of ~where fields in
  let* hits = J.records ~where "hits" fields state_of in
  Ok (c, hits)

let side_of_json ~where fields =
  let* calibrations = calibrations_of ~where fields in
  let* wild = J.records ~where "wild" fields entry_of in
  let* wild_uncertain = J.records ~where "wild_uncertain" fields attempt_of in
  let* egg_uncertain = J.records ~where "egg_uncertain" fields attempt_of in
  let* history = J.records ~where "history" fields entry_of in
  Ok
    {
      calibrations;
      wild_uncertain = { attempts = wild_uncertain };
      egg_uncertain = { attempts = egg_uncertain };
      wild = { entries = wild };
      history = { entries = history };
    }

let side_opt ~where name fields =
  let* o = J.object_opt ~where name fields in
  J.map_option (side_of_json ~where:(where ^ name ^ ".")) o

let frame_of ~where name fields =
  let* o = J.field ~where name fields in
  let* o = J.as_object (where ^ name) o in
  state_of ~where:(where ^ name ^ ".") o

let saved_at ~where fields compatibility =
  let* held = frame_of ~where "held" fields in
  let* pickup = frame_of ~where "pickup" fields in
  let* held_side = side_opt ~where "held_side" fields in
  let* pickup_side = side_opt ~where "pickup_side" fields in
  Ok { target = { held; pickup; compatibility }; held_side; pickup_side }

(* None for a record from before the compatibility was kept: its hits may have
   been read at another one. *)
let saved_of ~where fields =
  let* name = J.string_opt ~where "compatibility" fields in
  J.map_option
    (fun name ->
      let* compatibility =
        Egg_search.compatibility_of_name name
        |> Result.map_error (fun e -> where ^ "compatibility: " ^ e)
      in
      saved_at ~where fields compatibility)
    name

let item_of ~where i item =
  let item_where = Printf.sprintf "%s[%d]" where i in
  let* o = J.as_object item_where item in
  saved_of ~where:(item_where ^ ".") o

let of_json ~where = function
  | `List items ->
      J.mapi_list (item_of ~where) items |> Result.map (List.filter_map Fun.id)
  | _ -> J.error "%s must be a JSON array." where
