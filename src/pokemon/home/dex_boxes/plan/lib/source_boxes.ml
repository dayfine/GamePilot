let ( let* ) = Result.bind
let default = "241-260,22-88/2"

let range first last step =
  List.init (max 0 (((last - first) / step) + 1)) (fun i -> first + (i * step))

let int_part text = int_of_string_opt (String.trim text)

let parse_item item =
  let bounds, step =
    match String.split_on_char '/' item with
    | [ bounds; step ] -> (bounds, int_part step)
    | _ -> (item, Some 1)
  in
  match (String.split_on_char '-' bounds, step) with
  | [ box ], Some 1 -> Option.map (fun box -> [ box ]) (int_part box)
  | [ first; last ], Some step when step > 0 -> (
      match (int_part first, int_part last) with
      | Some first, Some last when first <= last -> Some (range first last step)
      | _ -> None)
  | _ -> None

let rec parse_items = function
  | [] -> Ok []
  | item :: rest -> (
      match parse_item item with
      | None -> Error ("bad source box item " ^ item)
      | Some boxes ->
          let* more = parse_items rest in
          Ok (boxes @ more))

let check boxes =
  let outside box = box < 1 || box > Home_box.box_count in
  match List.find_opt outside boxes with
  | Some box -> Error (Printf.sprintf "source box %d is not a HOME box" box)
  | None ->
      if List.length (List.sort_uniq Int.compare boxes) <> List.length boxes
      then Error "a source box is listed twice"
      else Ok boxes

let parse text =
  let* boxes = parse_items (String.split_on_char ',' text) in
  check boxes
