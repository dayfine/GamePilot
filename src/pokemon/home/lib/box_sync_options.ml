let ( let* ) = Result.bind
let home_box_total = 300
let home_start_key = "home_start"
let box_count_key = "box_count"
let home_boxes_key = "home_boxes"
let default_home_start = 241
let default_box_count = 10

let home_start_doc =
  Printf.sprintf
    "First Pokémon HOME box (1..300) of the contiguous range to sync (%d when \
     not given)."
    default_home_start

let box_count_doc ~game_boxes =
  Printf.sprintf
    "Number of consecutive HOME boxes to move into game boxes %d downwards and \
     return (%d when not given)."
    game_boxes default_box_count

let home_boxes_doc =
  "HOME boxes to sync in one HOME session, increasing and comma separated \
   (61,63,65): each run of consecutive boxes is one range; not with home_start \
   or box_count."

let decls ~game_boxes : Run_options.declared list =
  [
    {
      key = home_start_key;
      value = Run_options.Int_range (1, home_box_total);
      presence = Run_options.Optional;
      doc = home_start_doc;
    };
    {
      key = box_count_key;
      value = Run_options.Int_range (1, game_boxes);
      presence = Run_options.Optional;
      doc = box_count_doc ~game_boxes;
    };
    {
      key = home_boxes_key;
      value = Run_options.Text;
      presence = Run_options.Optional;
      doc = home_boxes_doc;
    };
  ]

let parse_box text =
  match int_of_string_opt (String.trim text) with
  | Some n when n >= 1 && n <= home_box_total -> Ok n
  | _ ->
      Error
        (Printf.sprintf "%s: %S is not a HOME box (1..%d)" home_boxes_key text
           home_box_total)

let rec increasing = function
  | a :: (b :: _ as rest) -> a < b && increasing rest
  | [] | [ _ ] -> true

let parse_boxes text =
  let* boxes =
    List.fold_right
      (fun part acc ->
        let* rest = acc in
        let* box = parse_box part in
        Ok (box :: rest))
      (String.split_on_char ',' text)
      (Ok [])
  in
  if increasing boxes then Ok boxes
  else Error (home_boxes_key ^ ": list each HOME box once, in increasing order")

let ranges_of_boxes ~game_boxes boxes =
  let add (ranges : Box_sync.config list) box =
    match ranges with
    | last :: rest
      when last.home_start + last.box_count = box && last.box_count < game_boxes
      ->
        { last with box_count = last.box_count + 1 } :: rest
    | _ -> { Box_sync.home_start = box; box_count = 1; game_boxes } :: ranges
  in
  List.rev (List.fold_left add [] boxes)

let one_range ~game_boxes options =
  let home_start =
    Option.value ~default:default_home_start
      (Run_options.int options home_start_key)
  in
  let box_count =
    Option.value ~default:default_box_count
      (Run_options.int options box_count_key)
  in
  [ { Box_sync.home_start; box_count; game_boxes } ]

let of_options ~game_boxes options =
  let given key = Run_options.find options key <> None in
  let* ranges =
    match Run_options.find options home_boxes_key with
    | None -> Ok (one_range ~game_boxes options)
    | Some _ when given home_start_key || given box_count_key ->
        Error
          (home_boxes_key ^ " lists the boxes: give it without "
         ^ home_start_key ^ " or " ^ box_count_key)
    | Some text -> Result.map (ranges_of_boxes ~game_boxes) (parse_boxes text)
  in
  let* () = Box_sync.validate_ranges ranges in
  Ok ranges
