open Engine_plan_format
open Plan_fields
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

let fields =
  [
    "template";
    "area";
    "target_x";
    "tolerance_px";
    "match";
    "max_score";
    "min_score";
  ]

(* The template-match score the station clock showed on its runs was
   0.001-0.006, frames facing elsewhere 0.02 or more. *)
let default_max_score = 0.012

let template_name ~where args =
  let* name = F.string ~where "template" args in
  if
    Filename.check_suffix name ".png"
    && (not (String.contains name '/'))
    && not (String.contains name '\\')
  then Ok name
  else F.error "%stemplate must be a .png file name in the game's assets." where

let area ~where args =
  match F.find "area" args with
  | Some (`Assoc box) ->
      let where = where ^ "area." in
      let* () = known_fields_only ~where [ "x"; "y"; "w"; "h" ] box in
      let* x = F.int ~where "x" box in
      let* y = F.int ~where "y" box in
      let* w = F.int ~where "w" box in
      let+ h = F.int ~where "h" box in
      ({ x; y; w; h } : Camera_aim.box)
  | _ -> F.error "%sarea must be an object {x, y, w, h}." where

let positive_score ~where name args =
  match F.find name args with
  | None -> Ok None
  | Some (`Float s) when s > 0. -> Ok (Some s)
  | Some _ -> F.error "%s%s must be a positive number." where name

let not_with ~where ~match_name name args =
  match F.find name args with
  | None -> Ok ()
  | Some _ -> F.error "%s%s does not go with match %s." where name match_name

(* Colour mean squared error by default; grey correlation needs its own
   threshold, as no default holds across landmarks. *)
let matcher ~where args =
  let* name = F.string_opt ~where "match" args in
  match name with
  | None | Some "mse" ->
      let* () = not_with ~where ~match_name:"mse" "min_score" args in
      let+ max_score = positive_score ~where "max_score" args in
      Camera_aim.Colour_mse
        { max_score = Option.value max_score ~default:default_max_score }
  | Some "ncc" -> (
      let* () = not_with ~where ~match_name:"ncc" "max_score" args in
      let* min_score = positive_score ~where "min_score" args in
      match min_score with
      | Some min_score when min_score < 1. ->
          Ok (Camera_aim.Grey_ncc { min_score })
      | _ -> F.error "%smatch ncc needs min_score, between 0 and 1." where)
  | Some _ -> F.error "%smatch must be mse or ncc." where

let landmark ~where args =
  let* template = template_name ~where args in
  let* area = area ~where args in
  let* target_x = F.int ~where "target_x" args in
  let* tolerance_px = F.int ~where "tolerance_px" args in
  let+ matcher = matcher ~where args in
  ({ template; area; target_x; tolerance_px; matcher } : Camera_aim.landmark)
