module M = Menu_input
module E = Box_census_steps

type game_steps = { read_all : unit -> E.entry list }

let place (e : E.entry) = (e.box, e.position)

let place_text (box, position) =
  if box < 0 then Printf.sprintf "party %d" (position + 1)
  else Printf.sprintf "Box %d slot %d" box (position + 1)

let mon_text (e : E.entry) =
  Printf.sprintf "%s Lv %s%s"
    (Option.value ~default:"unread" e.species)
    (Option.fold ~none:"?" ~some:string_of_int e.level)
    (match e.shiny with
    | Some true -> " shiny"
    | Some false -> " not shiny"
    | None -> " star unread")

let same (a : E.entry) (b : E.entry) =
  a.species = b.species && a.level = b.level && a.shiny = b.shiny

let at entries p = List.find_opt (fun e -> place e = p) entries

let difference ~before ~after p =
  let line was is =
    Some (Printf.sprintf "%s: %s, now %s" (place_text p) was is)
  in
  match (at before p, at after p) with
  | Some a, Some b when same a b -> None
  | Some a, Some b -> line (mon_text a) (mon_text b)
  | Some a, None -> line (mon_text a) "empty"
  | None, Some b -> line "empty" (mon_text b)
  | None, None -> None

let differences ~before ~after =
  List.sort_uniq compare (List.map place (before @ after))
  |> List.filter_map (difference ~before ~after)

let read_before steps ~kept = kept := Some (steps.read_all ())

let compare_readings ~log ~before ~after =
  match differences ~before ~after with
  | [] ->
      log
        (Printf.sprintf "ACE: all %d Pokemon read as before the code."
           (List.length after))
  | l -> M.fail "ace_pokemon_changed" (String.concat "; " l)

let check_after steps ~log ~kept =
  match !kept with
  | None ->
      M.fail "ace_no_reading_before" "the Pokemon were not read before the code"
  | Some before -> compare_readings ~log ~before ~after:(steps.read_all ())

let handlers ~log =
  let steps =
    { read_all = (fun () -> Box_census.census ~log ~check:(fun _ -> true)) }
  in
  let kept = ref None in
  let action f (_ : Pokemon_engine.Plan.event) (_ : Json_field.obj) = M.run f in
  [
    ("ace_read_pokemon", action (fun () -> read_before steps ~kept));
    ("ace_check_pokemon", action (fun () -> check_after steps ~log ~kept));
  ]
