open Sv_rules.Route_legs
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )
let known_fields_only = Engine_plan_format.Plan_fields.known_fields_only
let object_field = Engine_plan_format.Plan_fields.object_field
let ways = [ ("ahead", Ahead); ("left", To_the Left); ("right", To_the Right) ]

let neighbours =
  [ ("wall", Wall); ("drop", Drop); ("fence", Fence); ("river", River) ]

let scenes = [ ("dialog", Dialog); ("fade", Fade) ]

let pass ~where obj =
  let* obj = object_field ~where "pass" obj in
  let where = where ^ "pass." in
  let* () = known_fields_only ~where [ "landmark"; "on" ] obj in
  let* landmark = F.string ~where "landmark" obj in
  let+ on = Leg_words.(word ~where "on" sides obj) in
  Pass { landmark; on }

let toward ~where obj =
  match (F.has "to" obj, F.has "pass" obj) with
  | true, true -> F.error "%sto and pass are not for one leg." where
  | true, false ->
      let+ name = F.string ~where "to" obj in
      Some (To name)
  | false, true -> Result.map Option.some (pass ~where obj)
  | false, false -> Ok None

let beside ~where obj =
  let* sides = F.object_opt ~where "beside" obj in
  match sides with
  | None -> Ok Sv_rules.Route_legs.nothing_beside
  | Some [] -> F.error "%sbeside must name a side." where
  | Some sides ->
      let where = where ^ "beside." in
      let* () = known_fields_only ~where [ "left"; "right" ] sides in
      let* left = Leg_words.word_opt ~where "left" neighbours sides in
      let+ right = Leg_words.word_opt ~where "right" neighbours sides in
      { left; right }

let until ~where leg =
  let* obj = object_field ~where "until" leg in
  let whole = where ^ "until" and where = where ^ "until." in
  match List.sort compare (List.map fst obj) with
  | [ "in_sight" ] ->
      let+ name = F.string ~where "in_sight" obj in
      In_sight name
  | [ "passed" ] ->
      let+ name = F.string ~where "passed" obj in
      Passed name
  | [ "ground" ] | [ "after"; "ground" ] ->
      let* ground = Leg_words.(word ~where "ground" grounds obj) in
      let+ after = Leg_words.(word_opt ~where "after" grounds obj) in
      On_ground { ground; after }
  | [ "scene" ] ->
      let+ scene = Leg_words.word ~where "scene" scenes obj in
      Scene scene
  | _ ->
      F.error
        "%s must have one of in_sight, passed, ground (which may have after) \
         and scene."
        whole

let leg_fields =
  [ "leg"; "note"; "go"; "to"; "pass"; "keep"; "slope"; "beside"; "until" ]

let leg ~where obj : (leg, string) result =
  let* () = known_fields_only ~where leg_fields obj in
  let* name = F.string ~where "leg" obj in
  let* note = F.string_opt ~where "note" obj in
  let* go = Leg_words.word ~where "go" ways obj in
  let* toward = toward ~where obj in
  let* keep = Leg_words.(word_opt ~where "keep" sides obj) in
  let* slope = Leg_words.(word_opt ~where "slope" slopes obj) in
  let* beside = beside ~where obj in
  let+ until = until ~where obj in
  { name; note; go; toward; keep; slope; beside; until }

let landmark ~where (name, json) : (landmark, string) result =
  let where = where ^ "landmarks." ^ name in
  let* obj = F.as_object where json in
  let where = where ^ "." in
  let* () = known_fields_only ~where [ "looks"; "read_by" ] obj in
  let* looks = F.string ~where "looks" obj in
  let* read_by = F.string ~where "read_by" obj in
  if String.trim read_by = "" then F.error "%sread_by names no reader." where
  else Ok { name; looks; read_by }

let route ~where json =
  let* obj = F.as_object (where ^ "the file") json in
  let* () =
    known_fields_only ~where [ "legs"; "landmarks"; "companions" ] obj
  in
  let* companions = F.bool_or ~where "companions" ~default:false obj in
  let* legs = F.required_records ~where "legs" obj leg in
  let* landmarks = F.entries ~where "landmarks" obj in
  let* landmarks = F.map_list (landmark ~where) landmarks in
  match make ~legs ~landmarks with
  | Ok route -> Ok (with_companions companions route)
  | Error detail -> F.error "%s%s." where detail
