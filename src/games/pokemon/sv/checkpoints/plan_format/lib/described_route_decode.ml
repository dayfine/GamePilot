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

(* The only surface a described route takes; the program reads others too. *)
let grass ~where obj =
  let* () = known_fields_only ~where [ "surface"; "at_least"; "at_most" ] obj in
  let* surface = F.string ~where "surface" obj in
  let share key = number_within ~where ~low:0. ~high:1. key in
  match (surface, F.find "at_least" obj, F.find "at_most" obj) with
  | "grass", Some least, None ->
      let+ least = share "at_least" least in
      At_least least
  | "grass", None, Some most ->
      let+ most = share "at_most" most in
      At_most most
  | "grass", _, _ ->
      F.error "%ssurface needs one of at_least and at_most." where
  | other, _, _ ->
      F.error "%ssurface: a described route takes only grass, not %S." where
        other

let shows ~where leg =
  let* obj = Engine_plan_format.Plan_fields.object_field ~where "shows" leg in
  let where = where ^ "shows." in
  if F.has "surface" obj then
    let+ share = grass ~where obj in
    Shows_grass share
  else
    let* () = known_fields_only ~where [ "landmark" ] obj in
    let+ name = F.string ~where "landmark" obj in
    Shows_landmark name

let until ~where leg =
  let* obj = Engine_plan_format.Plan_fields.object_field ~where "until" leg in
  let where = where ^ "until." in
  match F.find "heading_deg" obj with
  | _ when F.has "surface" obj ->
      let+ share = grass ~where obj in
      Until_grass share
  | Some json ->
      let* () = known_fields_only ~where [ "heading_deg" ] obj in
      let+ deg = heading ~where "heading_deg" json in
      Until_heading deg
  | None ->
      let* () = known_fields_only ~where [ "sight" ] obj in
      let+ name = F.string ~where "sight" obj in
      Until_sight name

let leg ~where obj : (leg, string) result =
  let* () =
    known_fields_only ~where [ "leg"; "note"; "go"; "shows"; "until" ] obj
  in
  let* name = F.string ~where "leg" obj in
  let* note = F.string_opt ~where "note" obj in
  let* headings_deg = headings ~where obj in
  let* shows = shows ~where obj in
  let+ until = until ~where obj in
  { name; note; headings_deg; shows; until }

(* An empty [read_by] names no reader. *)
let read_by ~where obj =
  let+ reader = F.string_opt ~where "read_by" obj in
  Option.bind reader (fun r -> if String.trim r = "" then None else Some r)

let landmark ~where obj : (landmark, string) result =
  let* () =
    known_fields_only ~where [ "landmark"; "looks"; "read_by"; "on_legs" ] obj
  in
  let* name = F.string ~where "landmark" obj in
  let* looks = F.string ~where "looks" obj in
  let* read_by = read_by ~where obj in
  let* on_legs = F.field ~where "on_legs" obj in
  let+ on_legs = F.strings (where ^ "on_legs") on_legs in
  { name; looks; read_by; on_legs }

let sight ~where obj : (sight, string) result =
  let* () = known_fields_only ~where [ "sight"; "looks"; "read_by" ] obj in
  let* name = F.string ~where "sight" obj in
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
  let* landmarks = F.required_records ~where "landmarks" obj landmark in
  let* sights = F.required_records ~where "sights" obj sight in
  let described = { legs; landmarks; sights } in
  match check described with
  | Ok () -> Ok described
  | Error detail -> F.error "%s%s." whole detail
