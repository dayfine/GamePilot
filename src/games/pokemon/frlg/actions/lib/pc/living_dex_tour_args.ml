module P = Living_dex_plan

let ( let* ) = Result.bind
let boxes_key = "boxes"
let per_slot_key = "per_slot_view"
let default_boxes = "1-14"
let default_per_slot = "8-12,5-7,unown"
let none = "none"
let letters = "unown"

type entry = Box of int | Letters

let never_opened = P.ace_slot.box :: P.reserved_boxes

let box_number text =
  match int_of_string_opt (String.trim text) with
  | Some n when n >= 1 && n <= Pc_box_walk.total_boxes -> Ok n
  | _ ->
      Error
        (Printf.sprintf "%S is not a box from 1 to %d" text
           Pc_box_walk.total_boxes)

let box_range text =
  match String.split_on_char '-' text with
  | [ one ] -> Result.map (fun n -> [ n ]) (box_number one)
  | [ first; last ] ->
      let* first = box_number first in
      let* last = box_number last in
      if first > last then Error (text ^ " runs backwards")
      else Ok (List.init (last - first + 1) (( + ) first))
  | _ -> Error (text ^ " is not a box or a range of boxes")

let entries_of text =
  if String.trim text = letters then Ok [ Letters ]
  else Result.map (List.map (fun n -> Box n)) (box_range text)

let rec collect read = function
  | [] -> Ok []
  | text :: rest ->
      let* first = read text in
      let* others = collect read rest in
      Ok (first @ others)

let list read text =
  if String.trim text = none then Ok []
  else collect read (String.split_on_char ',' text)

let boxes = list box_range

let openable = function
  | Box n when List.mem n never_opened ->
      Error (Printf.sprintf "Box %d is ACE's: its Pokemon are not opened" n)
  | entry -> Ok [ entry ]

let per_slot text =
  let* entries = list entries_of text in
  collect openable entries
