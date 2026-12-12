module M = Menu_input

let fallbacks = [ "max-repel"; "super-repel"; "repel" ]

let choices = function
  | None -> fallbacks
  | Some named -> named :: List.filter (fun r -> r <> named) fallbacks

let of_args args =
  Result.map choices (Json_field.string_opt ~where:"" "repel" args)

let roams ~options args =
  match
    ( Static_targets.arg ~options ~where:"" args,
      Static_encounter_presses.read_trigger ~where:"" args )
  with
  | Ok (_, Some trigger), _ | Ok (_, None), Ok trigger ->
      Static_encounter_presses.roaming trigger
  | Error _, _ | Ok (_, None), Error _ -> false

(* Each Repel looked up from the list's top; the first found is selected. *)
let held repels =
  List.find_opt
    (fun repel ->
      Bag_items.to_top ();
      Option.is_some (Bag_items.list_row repel))
    repels

(* The bag keeps the pocket's cursor: after the first use it rests on the
   Repel, which is used again with no search. *)
let at_cursor repels =
  List.find_opt
    (fun repel -> Option.is_some (Bag_items.row_at_cursor repel))
    repels

let found repels =
  match at_cursor repels with
  | Some repel -> Some repel
  | None -> (
      match held repels with
      | None -> None
      | Some repel ->
          Bag_items.to_top ();
          Bag_items.select repel;
          Some repel)

let use ~log repels =
  Bag_items.open_pocket Frlg_readers.Bag_screen.Items;
  match found repels with
  | None ->
      M.fail "no_repel" ("the bag holds none of " ^ String.concat ", " repels)
  | Some repel ->
      Bag_items.use_selected repel 0;
      log ("Roamer: using " ^ repel ^ ".");
      repel
