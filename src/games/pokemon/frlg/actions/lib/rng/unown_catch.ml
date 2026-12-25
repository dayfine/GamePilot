module R = Frlg_rng
module L = Frlg_rng.Unown_letter
module MS = Frlg_rng.Rng_miss_search
module Cal = Rng_calibrated_steps

type reading =
  | Letter of L.t
  | Letters_disagree of L.t list
  | Unknown of string

(* A hit's PID is an int32: its 32 bits as an int. *)
let pid_mask = 0xffffffff
let pid_of (h : MS.hit) = Int32.to_int h.pid land pid_mask

let of_hits ~tid_xor_sid hits =
  let shiny pid =
    R.Pokemon_generation.shiny_type_of_pid pid ~tid_xor_sid <> Normal
  in
  let letters =
    List.map pid_of hits |> List.filter shiny |> List.map L.of_pid
    |> List.sort_uniq compare
  in
  match letters with
  | [] -> Unknown "no shiny Unown near the target fits its summary"
  | [ l ] -> Letter l
  | ls -> Letters_disagree ls

let read (plan : Wild_rng_plan.t) target observation =
  let ( let* ) = Result.bind in
  let hits =
    let* slots = Wild_rng_plan.slots plan in
    let* search =
      Rng_miss_searcher.load ~species:Unown_hunt.species
        ~encounter:(Wild { slots; super_rod = false })
        target
    in
    Ok
      (Rng_miss_searcher.search search ~advances_radius:MS.max_advances_radius
         observation)
  in
  match hits with
  | Ok hits -> of_hits ~tid_xor_sid:(plan.tid lxor plan.sid) hits
  | Error e -> Unknown e

let to_text ~(plan : Wild_rng_plan.t) = function
  | Letter l
    when plan.species = Unown_hunt.species || plan.species = L.species l ->
      "the shiny Unown is the letter " ^ L.to_text l
  | Letter l ->
      Printf.sprintf "the shiny Unown is the letter %s, not the %s hunted"
        (L.to_text l) plan.species
  | Letters_disagree ls ->
      "the shiny Unown's letter is in doubt: its summary fits "
      ^ String.concat ", " (List.map L.to_text ls)
  | Unknown why -> "the shiny Unown's letter is not known: " ^ why

let species = function
  | Letter l -> L.species l
  | Letters_disagree _ | Unknown _ -> Unown_hunt.species

(* Page 2 not showing raises. The shiny is caught and not saved yet: a raise
   that reached the runner would reset it away. *)
let read_miss () =
  let miss = ref None in
  Menu_input.run (fun () -> miss := Rng_miss_calibration.read_summary_miss ())
  |> Result.map (fun () -> !miss)

let of_open_summary plan target =
  match read_miss () with
  | Ok (Some { observation; _ }) -> read plan target observation
  | Ok None -> Unknown "its summary did not read"
  | Error cause -> Unknown ("its summary did not read: " ^ cause.detail)

let check_caught (plan : Wild_rng_plan.t) ~log ~target =
  let named caught =
    if caught <> Unown_hunt.species then caught
    else
      let reading =
        Cal.miss_target ~seeds:plan.seeds ~seed_shift:plan.seed_shift target
        |> of_open_summary plan
      in
      log ("Wild RNG: " ^ to_text ~plan reading ^ ".");
      species reading
  in
  Summary_shiny_check.check_caught ~named ~log
