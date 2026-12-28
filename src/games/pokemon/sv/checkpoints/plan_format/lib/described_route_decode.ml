open Sv_rules.Described_route
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )
let known_fields_only = Engine_plan_format.Plan_fields.known_fields_only
let half_turn_deg = 180.

let number_within ~where ~low ~high name json =
  match Stick_move_decode.num_of_json json with
  | Some n when n >= low && n <= high -> Ok n
  | _ -> F.error "%s%s must be a number from %g to %g." where name low high

let heading ~where =
  number_within ~where ~low:(-.half_turn_deg) ~high:half_turn_deg

(* The list must hold something. *)
let some_records ~where key obj read =
  let* items = F.required_records ~where key obj read in
  if items = [] then F.error "%s%s must not be empty." where key else Ok items

let headings ~where obj =
  let* go = Engine_plan_format.Plan_fields.object_field ~where "go" obj in
  let where = where ^ "go." in
  let* () = known_fields_only ~where [ "heading_deg" ] go in
  let* value = F.field ~where "heading_deg" go in
  match value with
  | `List (_ :: _ as items) ->
      F.mapi_list
        (fun i -> heading ~where (Printf.sprintf "heading_deg[%d]" i))
        items
  | _ -> F.error "%sheading_deg must be a list of one or more headings." where

let sides = [ ("left", Left); ("right", Right) ]
let slopes = [ ("down", Down); ("up", Up) ]
let grounds = [ ("grass", Grass); ("bare", Bare) ]

let one_of ~where key words said =
  match List.assoc_opt said words with
  | Some meant -> Ok meant
  | None ->
      F.error "%s%s must be %s, not %S." where key
        (String.concat " or " (List.map fst words))
        said

let word ~where key words obj =
  let* said = F.string ~where key obj in
  one_of ~where key words said

let word_opt ~where key words obj =
  if F.has key obj then Result.map Option.some (word ~where key words obj)
  else Ok None

let until ~where leg =
  let* obj = Engine_plan_format.Plan_fields.object_field ~where "until" leg in
  let where = where ^ "until." and whole = where ^ "until" in
  match obj with
  | [ ("ground", _) ] ->
      let+ ground = word ~where "ground" grounds obj in
      Until_ground ground
  | [ ("heading_deg", json) ] ->
      let+ deg = heading ~where "heading_deg" json in
      Until_heading deg
  | [ ("landmark", _) ] ->
      let+ name = F.string ~where "landmark" obj in
      Until_landmark name
  | [ ("sight", _) ] ->
      let+ name = F.string ~where "sight" obj in
      Until_sight name
  | _ ->
      F.error "%s must have one of ground, heading_deg, landmark and sight."
        whole

(* A list that may be left out. *)
let strings ~where key obj =
  match F.find key obj with
  | None -> Ok []
  | Some names -> F.strings (where ^ key) names

let leg_fields =
  [ "leg"; "note"; "go"; "keep"; "slope"; "drop"; "confirm"; "until" ]

let leg ~where obj : (leg, string) result =
  let* () = known_fields_only ~where leg_fields obj in
  let* name = F.string ~where "leg" obj in
  let* note = F.string_opt ~where "note" obj in
  let* headings_deg = headings ~where obj in
  let* keep = word_opt ~where "keep" sides obj in
  let* slope = word_opt ~where "slope" slopes obj in
  let* drop = strings ~where "drop" obj in
  let* drop = F.map_list (one_of ~where "drop" sides) drop in
  let* confirm = strings ~where "confirm" obj in
  let+ until = until ~where obj in
  { name; note; headings_deg; keep; slope; drop; confirm; until }

(* An empty [read_by] names no reader. *)
let read_by ~where obj =
  let+ reader = F.string_opt ~where "read_by" obj in
  Option.bind reader (fun r -> if String.trim r = "" then None else Some r)

(* A landmark or a sight; [kind] is also the field its name stands in. *)
let cue kind ~where obj : (cue, string) result =
  let* () = known_fields_only ~where [ kind; "looks"; "read_by" ] obj in
  let* name = F.string ~where kind obj in
  let* looks = F.string ~where "looks" obj in
  let+ read_by = read_by ~where obj in
  { name; looks; read_by }

let described ~where obj : (t, string) result =
  let* obj =
    Engine_plan_format.Plan_fields.object_field ~where "described" obj
  in
  let whole = where ^ "described: " and where = where ^ "described." in
  let* () = known_fields_only ~where [ "legs"; "landmarks"; "sights" ] obj in
  let* legs = some_records ~where "legs" obj leg in
  let* landmarks = F.required_records ~where "landmarks" obj (cue "landmark") in
  let* sights = F.required_records ~where "sights" obj (cue "sight") in
  let described = { legs; landmarks; sights } in
  match check described with
  | Ok () -> Ok described
  | Error detail -> F.error "%s%s." whole detail
