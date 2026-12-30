module C = Release_check
module M = Move_pokemon
module P = Living_dex_plan

let ( let* ) = Result.bind
let fail code detail = Error (Pokemon_engine.Failure.cause code detail)
let action = "tour_living_dex"
let default_choice = "all"
let last_pos = 29
let a_box = 5

type stop = { box : int; slots : int list; one_species : bool }
type part = Pages of int list | Pokemon of stop list

let slots_from first last = List.init (last - first + 1) (( + ) first)
let whole box = { box; slots = slots_from 0 last_pos; one_species = false }

(* Box 7's last slots are Unown B to Z, which have their own part. *)
let later_stop box =
  let stop = whole box in
  let lettered pos = box <> a_box && Unown_slots.letter_at ~box ~pos <> None in
  { stop with slots = List.filter (fun pos -> not (lettered pos)) stop.slots }

(* The letters in order, those side by side in one box as one stop. *)
let unown_stops =
  let add stops (box, pos) =
    match stops with
    | stop :: rest when stop.box = box ->
        { stop with slots = stop.slots @ [ pos ] } :: rest
    | _ -> { box; slots = [ pos ]; one_species = true } :: stops
  in
  List.filter_map Unown_slots.slot Frlg_rng.Unown_letter.all
  |> List.fold_left add [] |> List.rev

let pages = Pages (slots_from 1 Pc_box_walk.total_boxes)
let kanto = Pokemon (List.map whole P.dex_boxes)
let later = Pokemon (List.map later_stop P.later_boxes)
let unown = Pokemon unown_stops

let by_choice =
  [
    (default_choice, [ pages; kanto; later; unown ]);
    ("pages", [ pages ]);
    ("kanto", [ kanto ]);
    ("later", [ later ]);
    ("unown", [ unown ]);
  ]

let choices = List.map fst by_choice
let parts_of choice = Option.value (List.assoc_opt choice by_choice) ~default:[]
let max_seconds = 5
let default_seconds = 2
let page_looks = 16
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

let leave_summary (steps : C.game_steps) =
  let still () = steps.read_summary () <> None in
  let on_box () =
    when_ (steps.panel_occupied () = Some true && not (still ()))
  in
  match C.press_to steps Wire.B ~looks:page_looks ~still on_box with
  | Some () -> Ok ()
  | None -> fail "tour_no_summary" "the summary did not close"

let open_at steps ~box pos =
  let* () = Release_box.hand_onto steps ~box pos in
  open_summary steps ~where:(Printf.sprintf "Box %d pos %d" box (pos + 1))

(* DOWN once among Pokémon of one species, whose pages the name cannot tell
   apart: the page is read once it has had time to be drawn. *)
let next_of_one_species (steps : C.game_steps) =
  steps.box.move.press Wire.Down;
  steps.wait ();
  steps.wait ();
  match C.until steps ~looks:page_looks steps.read_summary with
  | Some p -> Ok (Option.value p.species ~default:"unread", p.shiny)
  | None -> fail "tour_no_summary" "the summary closed on DOWN"

(* DOWN once. A page naming the same species is a missed press or two of one
   species in a row (Unown's letters, a shiny kept in its evolution's slot), and
   a second DOWN could pass one by: [pos] is then opened from the box. *)
let next_page (steps : C.game_steps) ~box ~last pos =
  steps.box.move.press Wire.Down;
  match C.until steps ~looks:page_looks (page_after steps (Some last)) with
  | Some page -> Ok page
  | None ->
      let* () = leave_summary steps in
      open_at steps ~box pos

(* This page, then one for each of the slots [rest]. *)
let rec page_through ~log ~dwell steps ~stop ~rest (species, shiny) =
  let box = stop.box in
  log
    (Printf.sprintf "Tour: Box %d: %s%s." box species
       (if shiny then ", shiny" else ""));
  dwell ();
  match rest with
  | [] -> leave_summary steps
  | pos :: rest ->
      let* page =
        if stop.one_species then next_of_one_species steps
        else next_page steps ~box ~last:species pos
      in
      page_through ~log ~dwell steps ~stop ~rest page

(* With the hand on the title before and after. *)
let tour_stop ~log ~dwell (steps : C.game_steps) ~from stop =
  let box = stop.box in
  M.scroll_title steps.box.move ~from ~to_:box;
  let* () = Release_box.to_title steps box in
  let* held = Release_box.occupied steps box in
  match List.filter (fun pos -> List.mem pos held) stop.slots with
  | [] ->
      log (Printf.sprintf "Tour: Box %d has none to show." box);
      Ok 0
  | first :: rest as shown ->
      let* page = open_at steps ~box first in
      let* () = page_through ~log ~dwell steps ~stop ~rest page in
      let* () = Release_box.to_title steps box in
      Ok (List.length shown)

(* The box's page with the hand on its title. Any name will do, and a grid that
   does not read only leaves the count out. *)
let show_page ~log ~dwell (steps : C.game_steps) ~from box =
  M.scroll_title steps.box.move ~from ~to_:box;
  let count =
    match Release_box.occupied steps box with
    | Ok held -> Printf.sprintf "%d Pokémon" (List.length held)
    | Error _ -> "count unread"
  in
  log (Printf.sprintf "Tour: Box %d: %s." box count);
  dwell ();
  Ok 0

(* [visit] on each item in turn, [box_of] saying which box it leaves shown. *)
let rec each ~from ~seen ~box_of visit = function
  | [] -> Ok (from, seen)
  | item :: rest ->
      let* more = visit ~from item in
      each ~from:(box_of item) ~seen:(seen + more) ~box_of visit rest

let tour_part ~log ~dwell steps ~from ~seen = function
  | Pages boxes ->
      each ~from ~seen ~box_of:Fun.id (show_page ~log ~dwell steps) boxes
  | Pokemon stops ->
      let box_of stop = stop.box in
      each ~from ~seen ~box_of (tour_stop ~log ~dwell steps) stops

let rec tour_parts ~log ~dwell steps ~from ~seen = function
  | [] -> Ok seen
  | part :: rest ->
      let* from, seen = tour_part ~log ~dwell steps ~from ~seen part in
      tour_parts ~log ~dwell steps ~from ~seen rest

let run ~log ~dwell (steps : C.game_steps) parts =
  let move = steps.box.move in
  move.open_move_pokemon ();
  move.press Wire.Up;
  let result =
    let* () = M.find_box1 move (Pc_box_walk.total_boxes - 1) in
    tour_parts ~log ~dwell steps ~from:1 ~seen:0 parts
  in
  (match result with
  | Ok seen -> log (Printf.sprintf "Tour: %d Pokémon shown." seen)
  | Error c -> log ("Tour: stopped: " ^ Pokemon_engine.Failure.cause_to_string c));
  Release_box.close steps;
  result

let ms_per_second = 1000

let tour ~log ~options (_ : Pokemon_engine.Plan.event) _ =
  let choice =
    Option.value (Run_options.find options "show") ~default:default_choice
  in
  let seconds =
    Option.bind (Run_options.find options "seconds") int_of_string_opt
    |> Option.value ~default:default_seconds
  in
  let dwell () = Switch.Switch_presses.wait (seconds * ms_per_second) in
  Menu_input.run (fun () ->
      ignore
        (Menu_input.raise_error
           (run ~log ~dwell (Release_box_steps.make ~log) (parts_of choice))))

let handlers ~log ~options = [ (action, tour ~log ~options) ]
