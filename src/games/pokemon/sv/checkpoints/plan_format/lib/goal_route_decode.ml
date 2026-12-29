open Sv_rules.Goal_route
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )
let known_fields_only = Engine_plan_format.Plan_fields.known_fields_only
let ms_per_s = 1000.

let the_file ~where = function
  | `Assoc fields -> Ok fields
  | _ -> F.error "%sthe file is not a JSON object." where

let from ~where obj : (pose, string) result =
  let* obj = Engine_plan_format.Plan_fields.object_field ~where "from" obj in
  let where = where ^ "from." in
  let* () = known_fields_only ~where [ "right"; "ahead"; "heading" ] obj in
  let* x = F.number ~where "right" obj in
  let* y = F.number ~where "ahead" obj in
  let+ heading = F.number ~where "heading" obj in
  ({ x; y; heading } : pose)

type place = { at : point; level_after : bool }

let place ~where obj =
  let* () = known_fields_only ~where [ "right"; "ahead"; "level_after" ] obj in
  let* x = F.number ~where "right" obj in
  let* y = F.number ~where "ahead" obj in
  let+ level_after = F.bool_or ~where ~default:false "level_after" obj in
  { at = { x; y }; level_after }

(* So many places are behind from the marked one on. *)
let level_ground ~where places =
  let marked =
    List.mapi (fun i place -> (i + 1, place.level_after)) places
    |> List.filter snd
  in
  match marked with
  | [] -> Ok Nowhere
  | [ (behind, _) ] -> Ok (After behind)
  | _ -> F.error "%slevel_after is on one place at most." where

let point where = function
  | `List [ right; ahead ] ->
      let* x = F.number_value (where ^ "[0]") right in
      let+ y = F.number_value (where ^ "[1]") ahead in
      { x; y }
  | _ -> F.error "%s is not [right, ahead]." where

let points ~where obj =
  let* items = F.list_opt ~where "points" obj in
  match items with
  | None | Some ([] | [ _ ]) -> F.error "%spoints are two at least." where
  | Some items ->
      F.mapi_list (fun i -> point (Printf.sprintf "%spoints[%d]" where i)) items

let hazard ~where obj =
  let* () = known_fields_only ~where [ "id"; "kind"; "points" ] obj in
  let* id = F.string ~where "id" obj in
  let* name = F.string ~where "kind" obj in
  match hazard_kind_of_name name with
  | None -> F.error "%skind is \"rock\", \"drop\" or \"wall\"." where
  | Some kind ->
      let+ points = points ~where obj in
      { id; kind; points }

let floor ~where obj =
  let* name = F.string_opt ~where "floor" obj in
  match name with
  | None -> Ok Lawn
  | Some name ->
      Option.to_result (floor_of_name name)
        ~none:(where ^ "floor is \"lawn\" or \"cave\".")

type ground = { set : string; floor : floor; hazards : hazard list }

let ground ~where json =
  let* obj = the_file ~where json in
  let* () = known_fields_only ~where [ "maps"; "floor"; "hazards" ] obj in
  let* set = F.string ~where "maps" obj in
  let* floor = floor ~where obj in
  let+ hazards = F.required_records ~where "hazards" obj hazard in
  { set; floor; hazards }

let is_file_name name =
  name <> ""
  && String.for_all
       (function 'a' .. 'z' | '0' .. '9' | '-' -> true | _ -> false)
       name

let ground_named ~where ~ground obj =
  let* name = F.string ~where "ground" obj in
  if is_file_name name then ground name
  else F.error "%sground is a name of small letters, digits and \"-\"." where

let read_by ~where obj ~set =
  let* reader = F.string ~where "read_by" obj in
  match reader with
  | "maps" -> Ok (Maps { set })
  | _ -> F.error "%sread_by is \"maps\"." where

let route_fields =
  [ "read_by"; "ground"; "from"; "via"; "goal"; "unplaced_s"; "described" ]

let route ~where ~ground json =
  let* obj = the_file ~where json in
  let* () = known_fields_only ~where route_fields obj in
  let* { set; floor; hazards } = ground_named ~where ~ground obj in
  let* read_by = read_by ~where obj ~set in
  let* from = from ~where obj in
  let* via = F.required_records ~where "via" obj place in
  let* goal = Engine_plan_format.Plan_fields.object_field ~where "goal" obj in
  let* goal = place ~where:(where ^ "goal.") goal in
  let* level_ground = level_ground ~where (via @ [ goal ]) in
  let* unplaced_s = F.number ~where "unplaced_s" obj in
  let+ described = Described_route_decode.described ~where obj in
  let via = List.map (fun place -> place.at) via and goal = goal.at in
  let unplaced_ms = unplaced_s *. ms_per_s in
  {
    read_by;
    from;
    via;
    goal;
    floor;
    hazards;
    level_ground;
    unplaced_ms;
    described;
  }
