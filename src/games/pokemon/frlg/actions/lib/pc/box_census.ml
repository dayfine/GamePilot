open Frlg_readers
module Steps = Box_census_steps

type count = {
  species : string;
  total : int;
  shiny : int;
  unchecked : int;
  boxes : int list;
}

let nothing : Pc_box_walk.look =
  {
    view = { screen = Other; cursor = None };
    label = None;
    species = None;
    panel_empty = None;
    holds_item = None;
  }

let summary_shown m : Steps.summary =
  { species = Party_species.read_shown (); shiny = Shiny_star.shiny m }

let look () : Steps.look =
  match Effects.read () with
  | Some m when Summary_screen.page m <> None ->
      { box = nothing; summary = Some (summary_shown m) }
  | _ -> { box = Pc_box_look.look (); summary = None }

let describe (l : Steps.look) =
  match l.summary with
  | Some s ->
      Printf.sprintf "summary (%s%s)"
        (Option.value ~default:"unread" s.species)
        (if s.shiny then ", shiny" else "")
  | None -> Pc_box_look.describe l.box

(* The box grid as each box's walk starts, its title on it: the box's name,
   which no reader reads as free text. *)
let keep_title ~log before steps =
  match Steps.box steps with
  | Some b when Some b <> Steps.box before ->
      Option.iter
        (fun path ->
          log (Printf.sprintf "Census: walked box %d's title: %s." (b + 1) path))
        (Effects.keep_run_frame (Printf.sprintf "box-%d" (b + 1)))
  | _ -> ()

let rec run ~log steps used =
  if used >= Steps.max_looks steps then
    Menu_input.fail "box_census" "not back on the overworld in time"
  else
    let l = look () in
    let before = steps in
    let steps, p = Steps.next steps l in
    keep_title ~log before steps;
    log
      (Printf.sprintf "Census: %s: %s." (describe l)
         (Pc_deposit_steps.press_to_string p));
    match p with
    | Done -> Steps.entries steps
    | Fail why -> Menu_input.fail "box_census" why
    | p ->
        Pc_deposit.press p;
        run ~log steps (used + 1)

let boxes ~log ~check =
  Effects.with_probes
    (Pc_screen.probes @ Pc_box_screen.probes @ Summary_screen.probes
   @ Shiny_star.probes)
    (fun () -> run ~log (Steps.start ~check) 0)

(* A party member: [box] -1, its slot from 0. *)
let party_box = -1

let member slot : Steps.entry =
  let species = Summary_paging.settled Party_species.read_shown in
  let shiny = Option.map Shiny_star.shiny (Effects.read ()) in
  { box = party_box; slot = slot - 1; species; shiny }

let party ~log =
  Effects.with_probes Shiny_star.probes (fun () ->
      Summary_paging.each_member ~label:"census party" ~log member)

let box_name b =
  if b = party_box then "party" else "walked box " ^ string_of_int (b + 1)

let entry_text (e : Steps.entry) =
  Printf.sprintf "%s %d: %s%s" (box_name e.box) (e.slot + 1)
    (Option.value ~default:"unread" e.species)
    (match e.shiny with
    | Some true -> " (shiny)"
    | Some false -> " (not shiny)"
    | None -> "")

let count_of entries species =
  let mine =
    List.filter (fun (e : Steps.entry) -> e.species = Some species) entries
  in
  let where =
    List.sort_uniq compare (List.map (fun (e : Steps.entry) -> e.box) mine)
  in
  {
    species;
    total = List.length mine;
    shiny =
      List.length
        (List.filter (fun (e : Steps.entry) -> e.shiny = Some true) mine);
    unchecked =
      List.length (List.filter (fun (e : Steps.entry) -> e.shiny = None) mine);
    boxes = where;
  }

let counts entries =
  List.filter_map (fun (e : Steps.entry) -> e.species) entries
  |> List.sort_uniq compare
  |> List.map (count_of entries)

let shiny_text c =
  let unread =
    if c.unchecked > 0 then Printf.sprintf ", %d not read" c.unchecked else ""
  in
  if c.unchecked = c.total then "shiny not read"
  else Printf.sprintf "%d shiny%s" c.shiny unread

let count_text c =
  Printf.sprintf "%s: %d (%s), in %s" c.species c.total (shiny_text c)
    (String.concat ", " (List.map box_name c.boxes))

let census ~log ~check =
  let entries = party ~log @ boxes ~log ~check in
  List.iter (fun e -> log ("Census: " ^ entry_text e ^ ".")) entries;
  let counts = counts entries in
  List.iter (fun c -> log ("Census count: " ^ count_text c ^ ".")) counts;
  (match Census_ledger.unread entries with
  | 0 -> ()
  | n -> log ("Census count: " ^ Census_ledger.unread_text n ^ "."));
  log
    (Printf.sprintf "Census: %d Pokemon (%d in the party)."
       (List.length entries)
       (List.length
          (List.filter (fun (e : Steps.entry) -> e.box = party_box) entries)));
  entries

(* The ledger's lines against the census, then each Pokémon as a line the
   series reads back from the run's log (Census_ledger.entries_of_log). *)
let report ~log lines entries =
  List.iter
    (fun h -> log ("Census have: " ^ Census_ledger.have_text h ^ "."))
    (Census_ledger.tally lines entries);
  List.iter (fun e -> log (Census_ledger.entry_line e)) entries

let bad_check =
  Error
    (Pokemon_engine.Failure.cause ~repeats:true "bad_args"
       "box_census's \"shiny_check\" is \"all\" or a list of species")

let string_of = function `String s -> Some s | _ -> None

let names_check l =
  let names = List.filter_map string_of l in
  if List.length names = List.length l then Ok (fun s -> List.mem s names)
  else bad_check

let check_of_args (fields : Json_field.obj) =
  match List.assoc_opt "shiny_check" fields with
  | None -> Ok (fun _ -> false)
  | Some (`String "all") -> Ok (fun _ -> true)
  | Some (`List l) -> names_check l
  | Some _ -> bad_check

let lines_of args =
  Result.map_error
    (Pokemon_engine.Failure.cause ~repeats:true "bad_args")
    (Census_ledger.lines_of_args ~where:"box_census: " args)

let box_census ~log (_ : Pokemon_engine.Plan.event) args =
  let ( let* ) = Result.bind in
  let* asked = check_of_args args in
  let* lines = lines_of args in
  let check s = asked s || Census_ledger.checks lines s in
  Menu_input.run (fun () -> report ~log lines (census ~log ~check))

let handlers ~log = [ ("box_census", box_census ~log) ]
