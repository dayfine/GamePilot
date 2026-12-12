open Home_dex_plan

let in_range (sync : Dex_layout.odd_box_sync) n =
  sync.first <= n && n <= sync.last

let wanted (layout : Dex_layout.t) game =
  let own =
    match game with
    | Slot_audit.Scarlet | Violet -> "sv_only"
    | Sword | Shield -> "swsh_only"
  in
  let species name =
    List.concat_map
      (fun (s : Dex_layout.section) -> if s.name = name then s.species else [])
      layout.sections
  in
  let listed =
    List.concat_map (fun (s : Dex_layout.section) -> s.species) layout.sections
  in
  let ranges =
    List.filter
      (fun (s : Dex_layout.odd_box_sync) -> s.synced_section = own)
      layout.odd_box_sync
  in
  let from_odd_boxes =
    List.filter
      (fun n ->
        List.exists (fun r -> in_range r n) ranges && not (List.mem n listed))
      (List.init Living_index.last_national succ)
  in
  List.sort_uniq Int.compare
    (species "swsh_sv_overlap" @ species own @ from_odd_boxes)

type box = {
  home_box : int;
  unread : int list;
  staying : int list;
  moving : int list;
  move : Sync_time.box_move;
}

type overflow = {
  national : int;
  place : Home_box.place;
  why : Slot_audit.outcome;
}

type t = {
  game : Slot_audit.game;
  wanted : int;
  registered : int;
  boxes : box list;
  ranges : int list list;
  seconds : float;
  passes : int list list;
  pass_seconds : float;
  overflow : overflow list;
}

let view slot : Pokemon_home.Box_view.slot =
  {
    pane = Home_box;
    row = (slot - 1) / Home_box.columns;
    col = (slot - 1) mod Home_box.columns;
  }

let move_of ~staying ~moving =
  if staying = [] then Sync_time.Whole
  else
    let areas =
      Pokemon_home.Partial_box.areas ~stay:(List.map view staying)
        ~move:(List.map view moving)
    in
    Groups (List.length areas)

let plan_box audit game home_box unread =
  let seen slot = Slot_audit.outcome audit game { box = home_box; slot } in
  let stays slot =
    match seen slot with Some (Marked | Refused) -> true | _ -> false
  in
  let slots = Living_index.slots home_box in
  let staying = List.filter stays slots in
  let moving =
    List.filter (fun s -> (not (stays s)) && seen s <> Some Empty) slots
  in
  { home_box; unread; staying; moving; move = move_of ~staying ~moving }

(* The odd boxes holding an unread wanted species, with those slots. *)
let boxes_of audit game unread =
  let boxes =
    List.sort_uniq Int.compare
      (List.map (fun n -> (Living_index.place n).box) unread)
  in
  let slots_in box =
    List.filter_map
      (fun n ->
        let place = Living_index.place n in
        if place.box = box then Some place.slot else None)
      unread
  in
  List.map (fun box -> plan_box audit game box (slots_in box)) boxes

let rec chunks size = function
  | [] -> []
  | items ->
      let head = List.filteri (fun i _ -> i < size) items in
      let rest = List.filteri (fun i _ -> i >= size) items in
      head :: chunks size rest

let seconds boxes ranges =
  let moves =
    List.map (fun planned -> (planned.home_box, planned.move)) boxes
  in
  let move box = List.assoc_opt box moves in
  Sync_time.session Sync_time.measured (List.map (List.filter_map move) ranges)

let range_boxes (range : Pokemon_home.Box_sync.config) =
  List.init range.box_count (fun i -> range.home_start + i)

let overflow_of audit game national =
  let place = Living_index.place national in
  match Slot_audit.outcome audit game place with
  | Some ((Marked | Refused | Empty) as why) -> Some { national; place; why }
  | Some Moved | None -> None

let make layout audit game ~pass_boxes =
  let species = wanted layout game in
  let seen n = Slot_audit.outcome audit game (Living_index.place n) in
  let unread = List.filter (fun n -> seen n = None) species in
  let boxes = boxes_of audit game unread in
  let numbers = List.map (fun box -> box.home_box) boxes in
  let ranges =
    List.map range_boxes
      (Pokemon_home.Box_sync_options.ranges_of_boxes ~game_boxes:pass_boxes
         numbers)
  in
  let passes = chunks (max 1 pass_boxes) numbers in
  {
    game;
    wanted = List.length species;
    registered =
      List.length (List.filter (fun n -> seen n = Some Moved) species);
    boxes;
    ranges;
    seconds = seconds boxes ranges;
    passes;
    pass_seconds = seconds boxes passes;
    overflow = List.filter_map (overflow_of audit game) species;
  }
