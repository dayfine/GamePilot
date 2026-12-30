module C = Release_check
module M = Move_pokemon
module P = Living_dex_plan

let ( let* ) = Result.bind
let fail code detail = Error (Pokemon_engine.Failure.cause code detail)
let action = "tour_living_dex"
let default_choice = "all"

let by_choice =
  [
    (default_choice, P.dex_boxes @ P.later_boxes);
    ("kanto", P.dex_boxes);
    ("later", P.later_boxes);
  ]

let choices = List.map fst by_choice
let boxes_of choice = Option.value (List.assoc_opt choice by_choice) ~default:[]
let max_seconds = 5
let default_seconds = 2
let page_looks = 16

(* The letters of Unown follow each other under one name. *)
let one_name_in_a_row = "unown"
let when_ holds = if holds then Some () else None

(* The page showing a species other than [last]; the star is read a look after
   the name, once the page is drawn. *)
let page_after (steps : C.game_steps) last () =
  match steps.read_summary () with
  | Some { species = Some s; _ } when Some s <> last ->
      steps.wait ();
      Option.map (fun (p : C.summary) -> (s, p.shiny)) (steps.read_summary ())
  | _ -> None

(* SUMMARY is the row under MOVE, where the menu's cursor starts. *)
let open_summary (steps : C.game_steps) ~where =
  let menu () = when_ (steps.box.move.read_menu_row0 () = Some "MOVE") in
  let summary_row () = when_ (steps.menu_label () = Some "SUMMARY") in
  let on_box () = menu () = None && steps.panel_occupied () = Some true in
  let press button ~still read =
    C.press_to steps button ~looks:C.menu_looks ~still read
  in
  let opened =
    let ( let* ) = Option.bind in
    let* () = press Wire.A ~still:on_box menu in
    let* () =
      press Wire.Down ~still:(fun () -> summary_row () = None) summary_row
    in
    C.press_to steps Wire.A ~looks:page_looks
      ~still:(fun () -> summary_row () <> None)
      (page_after steps None)
  in
  match opened with
  | Some page -> Ok page
  | None -> fail "tour_no_summary" (where ^ ": its summary did not show")

let next_page (steps : C.game_steps) last =
  if last = one_name_in_a_row then (
    steps.box.move.press Wire.Down;
    steps.wait ();
    C.until steps ~looks:page_looks (page_after steps None))
  else
    C.press_to steps Wire.Down ~looks:C.menu_looks
      ~still:(fun () -> steps.read_summary () <> None)
      (page_after steps (Some last))

(* [left] more pages by DOWN, or fewer when the page stops changing; how many
   showed. *)
let rec page_through ~log ~dwell steps ~box ~left ~seen (species, shiny) =
  log
    (Printf.sprintf "Tour: Box %d: %s%s." box species
       (if shiny then ", shiny" else ""));
  dwell ();
  if left = 0 then seen
  else
    match next_page steps species with
    | None -> seen
    | Some page ->
        page_through ~log ~dwell steps ~box ~left:(left - 1) ~seen:(seen + 1)
          page

let leave_summary (steps : C.game_steps) =
  let still () = steps.read_summary () <> None in
  let on_box () =
    when_ (steps.panel_occupied () = Some true && not (still ()))
  in
  match C.press_to steps Wire.B ~looks:page_looks ~still on_box with
  | Some () -> Ok ()
  | None -> fail "tour_no_summary" "the summary did not close"

let tour_slots ~log ~dwell steps ~box first count =
  let* () = Release_box.hand_onto steps ~box first in
  let where = Printf.sprintf "Box %d pos %d" box (first + 1) in
  let* page = open_summary steps ~where in
  let seen =
    page_through ~log ~dwell steps ~box ~left:(count - 1) ~seen:1 page
  in
  let* () = leave_summary steps in
  if seen = count then Ok seen
  else
    fail "tour_cut_short"
      (Printf.sprintf "Box %d: %d of its %d Pokémon showed" box seen count)

(* With the hand on the title before and after. *)
let tour_box ~log ~dwell (steps : C.game_steps) ~from box =
  M.scroll_title steps.box.move ~from ~to_:box;
  let* () = Release_box.to_title steps box in
  let* slots = Release_box.occupied steps box in
  match List.sort compare slots with
  | [] ->
      log (Printf.sprintf "Tour: Box %d is empty." box);
      Ok 0
  | first :: _ ->
      let* seen = tour_slots ~log ~dwell steps ~box first (List.length slots) in
      let* () = Release_box.to_title steps box in
      Ok seen

let rec tour_boxes ~log ~dwell steps ~from ~seen = function
  | [] -> Ok seen
  | box :: rest ->
      let* more = tour_box ~log ~dwell steps ~from box in
      tour_boxes ~log ~dwell steps ~from:box ~seen:(seen + more) rest

let run ~log ~dwell (steps : C.game_steps) boxes =
  let move = steps.box.move in
  move.open_move_pokemon ();
  move.press Wire.Up;
  let result =
    let* () = M.find_box1 move (Pc_box_walk.total_boxes - 1) in
    tour_boxes ~log ~dwell steps ~from:1 ~seen:0 boxes
  in
  (match result with
  | Ok seen -> log (Printf.sprintf "Tour: %d Pokémon shown." seen)
  | Error c -> log ("Tour: stopped: " ^ Pokemon_engine.Failure.cause_to_string c));
  Release_box.close steps;
  result

let ms_per_second = 1000

let tour ~log ~options (_ : Pokemon_engine.Plan.event) _ =
  let choice =
    Option.value (Run_options.find options "boxes") ~default:default_choice
  in
  let seconds =
    Option.bind (Run_options.find options "seconds") int_of_string_opt
    |> Option.value ~default:default_seconds
  in
  let dwell () = Switch.Switch_presses.wait (seconds * ms_per_second) in
  Menu_input.run (fun () ->
      ignore
        (Menu_input.raise_error
           (run ~log ~dwell (Release_box_steps.make ~log) (boxes_of choice))))

let handlers ~log ~options = [ (action, tour ~log ~options) ]
