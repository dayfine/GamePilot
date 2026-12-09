open Engine_plan_format.Plan_fields
module F = Json_field
module Step = Sv_rules.Barrage_step

let ( let* ) = F.( let* )

(* The fork's waits after each Let's Go and after the script
   (checkpoint 33 in PokemonSV_AutoStory_Segment_15.cpp). *)
let default_lets_go_wait_ms = 6000
let default_end_wait_ms = 20_000

let step_of_json = function
  | `List [ `String "hold"; `Int ms ] when ms > 0 -> Some (Step.Hold ms)
  | `List [ `String "face"; `Int d ] -> Some (Step.Face (float_of_int d))
  | `List [ `String "face"; `Float d ] when Float.is_finite d ->
      Some (Step.Face d)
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

let wait_or ~where ~default key args =
  match List.assoc_opt key args with
  | None -> Ok default
  | Some (`Int n) when n >= 0 -> Ok n
  | Some _ -> F.error "%s%s must be a non-negative integer." where key

let star_barrage ~where args =
  let* () =
    known_fields_only ~where [ "steps"; "lets_go_wait_ms"; "end_wait_ms" ] args
  in
  let* steps = steps ~where args in
  let* lets_go_wait_ms =
    wait_or ~where ~default:default_lets_go_wait_ms "lets_go_wait_ms" args
  in
  let* end_wait_ms =
    wait_or ~where ~default:default_end_wait_ms "end_wait_ms" args
  in
  Ok (Sv_rules.Action.Star_barrage { steps; lets_go_wait_ms; end_wait_ms })
