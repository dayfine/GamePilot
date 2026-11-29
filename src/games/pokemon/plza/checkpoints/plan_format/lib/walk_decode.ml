open Plza_rules.Walk_args
open Engine_plan_format.Plan_fields
module F = Json_field

(* The "end" that holds the last leg until a scene takes control. *)
let until_scene = "scene"
let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

(* Each record's fields are read last field first, the order in which the
   decoder that raised read them, so args with two bad fields report the same
   one. *)

(* [[angle degrees, walk ms], ...] *)
let leg ~where i : Yojson.Safe.t -> (leg, string) result = function
  | `List [ `Int angle; `Int walk_ms ] ->
      Ok { angle_deg = float_of_int angle; walk_ms }
  | _ -> F.error "%slegs[%d] is not [angle degrees, walk ms]." where i

let legs ~where args =
  let* legs = F.field ~where "legs" args in
  match legs with
  | `List rows -> F.mapi_list (leg ~where) rows
  | _ -> F.error "%slegs is not a list of legs." where

let not_an_end where =
  F.error
    "%send must be \"fade_white\", \"fade_black\", \"dialog\", \"prompt\", \
     \"talk\", \"talk_after_legs\" or \"scene\"."
    where

let until_of_word ~where word =
  if word = until_scene then Ok Scene
  else if word = "talk" then Ok (Talk { after_legs = false })
  else if word = "talk_after_legs" then Ok (Talk { after_legs = true })
  else
    match end_event_of_name word with
    | Some event -> Ok (Event event)
    | None -> not_an_end where

let until ~where args =
  let* word = F.string_opt ~where "end" args in
  F.map_option (until_of_word ~where) word

let earliest_end_ms ~where args until =
  let* ms = optional ~where "earliest_end_ms" args F.int in
  match (ms, until) with
  | None, _ -> Ok 0
  | Some _, (None | Some (Talk _)) ->
      F.error "%searliest_end_ms needs an \"end\" other than a talk." where
  | Some ms, Some _ -> Ok ms

let style ~where args =
  let* name = F.string_opt ~where "style" args in
  match name with
  | None -> Ok Face_then_walk
  | Some name -> (
      match style_of_name name with
      | Some style -> Ok style
      | None -> F.error "%sstyle must be \"face_then_walk\" or \"steer\"." where
      )

(* The fork's check: the legs are the starter's with no walk of its own. *)
let to_starter ~where args move =
  let* flagged = F.bool_or ~where ~default:false "to_starter" args in
  if flagged && move.legs = [] then
    F.error
      "%sto_starter needs the legs of the starter with no walk of its own."
      where
  else Ok flagged

let move ~where args =
  let* wait_before_ms = optional ~where "wait_before_ms" args F.int in
  let* style = style ~where args in
  let+ legs = legs ~where args in
  { legs; style; wait_before_ms = Option.value ~default:0 wait_before_ms }

let walk ~where args =
  let* () =
    known_fields_only ~where
      [
        "legs";
        "end";
        "style";
        "wait_before_ms";
        "earliest_end_ms";
        "heading";
        "to_starter";
      ]
      args
  in
  let* move = move ~where args in
  let* until = until ~where args in
  let* to_starter = to_starter ~where args move in
  let* heading = optional ~where "heading" args F.int in
  let+ earliest_end_ms = earliest_end_ms ~where args until in
  {
    move;
    until;
    earliest_end_ms;
    heading_deg = Option.map float_of_int heading;
    to_starter;
  }
