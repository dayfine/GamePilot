module P = Living_dex_plan

type t = { box : int; throwaway : string list }

let ( let* ) = Result.bind
let action = "release_box"
let boxes = List.sort compare (P.holding_boxes @ P.intake_boxes)
let default_box = 4

let box_of ~where options =
  let given = Run_options.find options "box" in
  let box =
    Option.fold given ~none:(Some default_box) ~some:int_of_string_opt
  in
  match box with
  | Some box when List.mem box boxes -> Ok box
  | _ ->
      let allowed = String.concat ", " (List.map string_of_int boxes) in
      Json_field.error "%sbox %s may not be emptied, only %s" where
        (Option.value given ~default:"")
        allowed

let throwaway_of ~where args =
  let key = "throwaway" in
  let* value = Json_field.field ~where key args in
  match Json_field.strings (where ^ key) value with
  | Ok [] -> Json_field.error "%s%s names no species" where key
  | result -> result

let decode ~options args =
  let read ~where args =
    let* box = box_of ~where options in
    let* throwaway = throwaway_of ~where args in
    Ok { box; throwaway }
  in
  Action_args.decode ~action read args
