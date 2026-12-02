type box_obs = { walked : int; stars : bool; title : string option }

let total_boxes = Pc_box_walk.total_boxes
let box_numbers = List.init total_boxes (fun i -> i + 1)

let candidates presets =
  List.concat_map (Ace_presets.known_names presets) box_numbers
  |> List.sort_uniq compare

let boxes_named presets name =
  List.filter
    (fun b -> List.mem name (Ace_presets.known_names presets b))
    box_numbers

let abs_of_walked ~box1_walked walked =
  ((((walked - box1_walked) mod total_boxes) + total_boxes) mod total_boxes) + 1

let disagree_msg walked abs_box name title_box =
  Printf.sprintf
    "walked box %d is Box %d by Stars wallpaper, but its title %S belongs to \
     Box %d"
    (walked + 1) abs_box name title_box

let check_name presets abs_of walked name =
  let want = abs_of walked in
  match boxes_named presets name with
  | [ b ] when b <> want ->
      Error ("box_numbers_disagree", disagree_msg walked want name b)
  | _ -> Ok ()

let check_title presets abs_of obs =
  match obs.title with
  | None -> Ok ()
  | Some name -> check_name presets abs_of obs.walked name

let rec check_all presets abs_of = function
  | [] -> Ok ()
  | obs :: rest ->
      Result.bind (check_title presets abs_of obs) (fun () ->
          check_all presets abs_of rest)

let multiple_stars_msg many =
  let list =
    String.concat ", " (List.map (fun w -> string_of_int (w + 1)) many)
  in
  "multiple walked boxes showed the Stars wallpaper: " ^ list

let stars_walked obs_list =
  List.filter_map (fun o -> if o.stars then Some o.walked else None) obs_list

let resolve presets obs_list =
  match stars_walked obs_list with
  | [ w1 ] ->
      let abs_of = abs_of_walked ~box1_walked:w1 in
      Result.map (fun () -> abs_of) (check_all presets abs_of obs_list)
  | [] ->
      Error
        ( "box_one_unread",
          "no walked box showed the Stars wallpaper (expected Box 1)" )
  | many -> Error ("box_one_unread", multiple_stars_msg many)
