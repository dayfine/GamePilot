(* A stop is one paragraph of the fork's script, in its order: ahead_ms (a
   walk before any turn), walk ([heading, ms]: change_direction, then
   pbf_move_left_joystick), aim (change_direction and the fork's 80 ms step
   that turns the body), then R (one Let's Go; lets_go_at: one per heading,
   the camera turned first; lets_go false: none) and pbf_wait (wait_ms, at
   least lets_go_wait_ms, which Lets_go already waits: the difference is a
   Wait after it; with no Let's Go, a Wait). *)
open Engine_plan_format.Plan_fields
module F = Json_field
module Step = Sv_rules.Barrage_step

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

(* The fork's waits after each Let's Go and after the script
   (checkpoint 33 in PokemonSV_AutoStory_Segment_15.cpp). *)
let default_lets_go_wait_ms = 6000
let default_end_wait_ms = 20_000

(* A heading as a plan writes it: whole or decimal degrees. *)
let degrees = function
  | `Int d -> Some (float_of_int d)
  | `Float d when Float.is_finite d -> Some d
  | _ -> None

let step_of_json = function
  | `List [ `String "hold"; `Int ms ] when ms > 0 -> Some (Step.Hold ms)
  | `List [ `String "face"; d ] -> Option.map (fun d -> Step.Face d) (degrees d)
  | `List [ `String "lets_go" ] -> Some Step.Lets_go
  | `List [ `String "wait"; `Int ms ] when ms > 0 -> Some (Step.Wait ms)
  | _ -> None

let bad_step ~where =
  F.error
    "%ssteps must be [\"hold\", ms], [\"face\", degrees], [\"lets_go\"] or \
     [\"wait\", ms]."
    where

let all_steps ~where items =
  let steps = List.filter_map step_of_json items in
  if List.length steps = List.length items then Ok steps else bad_step ~where

let steps ~where args =
  match List.assoc_opt "steps" args with
  | Some (`List (_ :: _ as items)) -> all_steps ~where items
  | _ -> F.error "%ssteps must be a list of at least one step." where

let non_negative ~where key fields =
  match List.assoc_opt key fields with
  | None -> Ok None
  | Some (`Int n) when n >= 0 -> Ok (Some n)
  | Some _ -> F.error "%s%s must be a non-negative integer." where key

let wait_or ~where ~default key args =
  let+ n = non_negative ~where key args in
  Option.value n ~default

let headings items =
  let ds = List.filter_map degrees items in
  if List.length ds = List.length items then Some ds else None

(* Each Let's Go's heading, [None] straight ahead; [[]] for none. *)
let shots ~where stop =
  match (List.assoc_opt "lets_go_at" stop, List.assoc_opt "lets_go" stop) with
  | None, (None | Some (`Bool true)) -> Ok [ None ]
  | None, Some (`Bool false) -> Ok []
  | Some (`List (_ :: _ as items)), None -> (
      match headings items with
      | Some ds -> Ok (List.map Option.some ds)
      | None -> F.error "%slets_go_at must be a list of headings." where)
  | Some _, None ->
      F.error "%slets_go_at must be a list of at least one heading." where
  | None, Some _ -> F.error "%slets_go must be false when given." where
  | Some _, Some _ ->
      F.error "%slets_go_at and lets_go do not go together." where

(* [Lets_go] already waits the barrage's [lets_go_wait_ms]; a stop's longer
   [wait_ms] adds the difference after it. *)
let after_lets_go ~where ~lets_go_wait_ms = function
  | None -> Ok []
  | Some ms when ms = lets_go_wait_ms -> Ok []
  | Some ms when ms > lets_go_wait_ms -> Ok [ Step.Wait (ms - lets_go_wait_ms) ]
  | Some _ ->
      F.error "%swait_ms must be at least the barrage's lets_go_wait_ms (%d)."
        where lets_go_wait_ms

let shot ~after heading =
  Option.to_list (Option.map (fun d -> Step.Face d) heading)
  @ (Step.Lets_go :: after)

let action_steps ~where ~lets_go_wait_ms ~wait_ms = function
  | [] -> (
      match wait_ms with
      | Some ms when ms > 0 -> Ok [ Step.Wait ms ]
      | _ -> Ok [])
  | shots ->
      let+ after = after_lets_go ~where ~lets_go_wait_ms wait_ms in
      List.concat_map (shot ~after) shots

(* The fork's step after a turn, which turns the body to the camera before R
   (PokemonSV_AutoStory_Segment_15.cpp). *)
let aim_step_ms = 80

let move_steps ~where = function
  | `List [ d; `Int ms ] when ms > 0 -> (
      match degrees d with
      | Some d -> Ok [ Step.Face d; Step.Hold ms ]
      | None -> F.error "%swalk moves must be [heading, ms]." where)
  | _ -> F.error "%swalk moves must be [heading, ms]." where

let walk_steps ~where stop =
  match List.assoc_opt "walk" stop with
  | None -> Ok []
  | Some (`List (_ :: _ as moves)) ->
      let+ per_move = F.map_list (move_steps ~where) moves in
      List.concat per_move
  | Some _ -> F.error "%swalk must be a list of at least one move." where

let ahead_steps ~where stop =
  match List.assoc_opt "ahead_ms" stop with
  | None -> Ok []
  | Some (`Int ms) when ms > 0 -> Ok [ Step.Hold ms ]
  | Some _ -> F.error "%sahead_ms must be a positive integer." where

let aim_steps ~where stop =
  let aims_otherwise = F.has "lets_go_at" stop || F.has "lets_go" stop in
  match List.assoc_opt "aim" stop with
  | None -> Ok []
  | Some _ when aims_otherwise ->
      F.error "%saim does not go with lets_go_at or lets_go." where
  | Some v -> (
      match degrees v with
      | Some d -> Ok [ Step.Face d; Step.Hold aim_step_ms ]
      | None -> F.error "%saim must be a heading in degrees." where)

let stop_fields =
  [ "ahead_ms"; "walk"; "aim"; "lets_go_at"; "lets_go"; "wait_ms" ]

let stop_steps ~lets_go_wait_ms ~where stop =
  let* () = known_fields_only ~where stop_fields stop in
  let* ahead = ahead_steps ~where stop in
  let* walk = walk_steps ~where stop in
  let* aim = aim_steps ~where stop in
  let* shots = shots ~where stop in
  let* wait_ms = non_negative ~where "wait_ms" stop in
  let* action = action_steps ~where ~lets_go_wait_ms ~wait_ms shots in
  match List.concat [ ahead; walk; aim; action ] with
  | [] -> F.error "%sa stop must walk, Let's Go or wait." where
  | steps -> Ok steps

let stops ~where ~lets_go_wait_ms args =
  let* per_stop = F.records ~where "stops" args (stop_steps ~lets_go_wait_ms) in
  match per_stop with
  | [] -> F.error "%sstops must be a list of at least one stop." where
  | _ -> Ok (List.concat per_stop)

let script ~where ~lets_go_wait_ms args =
  match (F.has "steps" args, F.has "stops" args) with
  | true, false -> steps ~where args
  | false, true -> stops ~where ~lets_go_wait_ms args
  | true, true -> F.error "%ssteps and stops do not go together." where
  | false, false -> F.error "%sa barrage needs steps or stops." where

let star_barrage ~where args =
  let* () =
    known_fields_only ~where
      [ "steps"; "stops"; "lets_go_wait_ms"; "end_wait_ms" ]
      args
  in
  let* lets_go_wait_ms =
    wait_or ~where ~default:default_lets_go_wait_ms "lets_go_wait_ms" args
  in
  let* end_wait_ms =
    wait_or ~where ~default:default_end_wait_ms "end_wait_ms" args
  in
  let* steps = script ~where ~lets_go_wait_ms args in
  Ok (Sv_rules.Action.Star_barrage { steps; lets_go_wait_ms; end_wait_ms })
