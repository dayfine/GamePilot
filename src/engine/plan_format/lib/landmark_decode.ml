open Plan_fields
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

let fields =
  [
    "template";
    "reader";
    "area";
    "target_x";
    "tolerance_px";
    "match";
    "max_score";
    "min_score";
    "scales";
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

(* A landmark 20% nearer or farther is still the same landmark; past twice or
   half its size the template is better cut again. *)
let min_scale = 0.5
let max_scale = 2.0

let scale ~where = function
  | (`Float _ | `Int _) as n ->
      let s = match n with `Float f -> f | `Int i -> float_of_int i in
      if s >= min_scale && s <= max_scale then Ok s
      else
        F.error "%sscales must be between %g and %g." where min_scale max_scale
  | _ -> F.error "%sscales must be numbers." where

let scales ~where args =
  match F.find "scales" args with
  | None -> Ok [ 1. ]
  | Some (`List (_ :: _ as items)) ->
      let* scales = F.map_list (scale ~where) items in
      if List.length (List.sort_uniq Float.compare scales) = List.length scales
      then Ok scales
      else F.error "%sscales must not repeat a scale." where
  | Some _ -> F.error "%sscales must be a non-empty list of numbers." where

let not_with ~where ~match_name name args =
  match F.find name args with
  | None -> Ok ()
  | Some _ -> F.error "%s%s does not go with match %s." where name match_name

(* Colour mean squared error by default; grey correlation needs its own
   threshold, as no default holds across landmarks, and may try several
   scales. *)
let matcher ~where args =
  let* name = F.string_opt ~where "match" args in
  match name with
  | None | Some "mse" ->
      let* () = not_with ~where ~match_name:"mse" "min_score" args in
      let* () = not_with ~where ~match_name:"mse" "scales" args in
      let+ max_score = positive_score ~where "max_score" args in
      Camera_aim.Colour_mse
        { max_score = Option.value max_score ~default:default_max_score }
  | Some "ncc" -> (
      let* () = not_with ~where ~match_name:"ncc" "max_score" args in
      let* min_score = positive_score ~where "min_score" args in
      let* scales = scales ~where args in
      match min_score with
      | Some min_score when min_score < 1. ->
          Ok (Camera_aim.Grey_ncc { min_score; scales })
      | _ -> F.error "%smatch ncc needs min_score, between 0 and 1." where)
  | Some _ -> F.error "%smatch must be mse or ncc." where

(* A colour reader stands in for the template and its matcher. *)
let template_only = [ "template"; "match"; "max_score"; "min_score"; "scales" ]

let reader_name ~where ~readers args =
  let* name = F.string ~where "reader" args in
  match List.find_opt (fun f -> F.find f args <> None) template_only with
  | Some f -> F.error "%s%s does not go with reader." where f
  | None when List.mem name readers -> Ok (name, Camera_aim.Colour_reader)
  | None ->
      F.error "%sreader must be one of the game's landmark readers: %s." where
        (match readers with [] -> "none" | _ -> String.concat ", " readers)

let source ~where ~readers args =
  match F.find "reader" args with
  | Some _ -> reader_name ~where ~readers args
  | None ->
      let* template = template_name ~where args in
      let+ matcher = matcher ~where args in
      (template, matcher)

let landmark ?(readers = []) ~where args =
  let* template, matcher = source ~where ~readers args in
  let* area = area ~where args in
  let* target_x = F.int ~where "target_x" args in
  let+ tolerance_px = F.int ~where "tolerance_px" args in
  ({ template; area; target_x; tolerance_px; matcher } : Camera_aim.landmark)
