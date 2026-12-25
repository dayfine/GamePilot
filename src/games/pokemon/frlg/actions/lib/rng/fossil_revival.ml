let fossils =
  [
    ("omanyte", "helix-fossil");
    ("kabuto", "dome-fossil");
    ("aerodactyl", "old-amber");
  ]

let fossil_of species = List.assoc_opt species fossils
let mt_moon_fossils = [ "helix-fossil"; "dome-fossil" ]

let choice_row ~fossil ~mt_moon_fossil_held =
  if List.mem fossil mt_moon_fossils || not mt_moon_fossil_held then 0 else 1

let skip_condition = "target_not_fossil"

let is_fossil_target options =
  match Option.bind (Run_options.find options "target") Gift_targets.find with
  | Some t -> Gift_targets.dialog t = Gift_dialog.Fossil_scientist
  | None -> false

type game_steps = {
  fossil_count : string -> int option;
  door_round_trip : unit -> unit;
  to_doctor : unit -> unit;
  doctor_talks : unit -> bool;
  hand_over : row:int -> unit;
  back_to_mat : unit -> unit;
  hold_doctor : unit -> bool;
  log : string -> unit;
}

type end_ =
  | Revived
  | Already_handed_over
  | Count_unread
  | Doctor_not_found
  | Doctor_not_held

let max_tries = 3

(* Whether a Mt. Moon fossil is held besides the Old Amber; [None] unread. *)
let mt_moon_held steps ~fossil =
  if List.mem fossil mt_moon_fossils then Some false
  else
    List.fold_left
      (fun held item ->
        match (held, steps.fossil_count item) with
        | Some h, Some n -> Some (h || n > 0)
        | _ -> None)
      (Some false) mt_moon_fossils

(* Out and back in, to the doctor, and A, until he answers. *)
let rec approach steps try_ =
  steps.door_round_trip ();
  steps.to_doctor ();
  if steps.doctor_talks () then true
  else if try_ >= max_tries then false
  else (
    steps.log
      (Printf.sprintf "Fossil: the doctor was not at his desk (try %d/%d)." try_
         max_tries);
    steps.back_to_mat ();
    approach steps (try_ + 1))

(* The fossil given, out and back in for the revival, and him shut in. *)
let give_and_return steps ~fossil ~row =
  steps.log (Printf.sprintf "Fossil: %s handed over (row %d)." fossil row);
  steps.hand_over ~row;
  steps.back_to_mat ();
  steps.door_round_trip ();
  steps.to_doctor ();
  if steps.hold_doctor () then Revived else Doctor_not_held

let hand_over steps ~fossil ~row =
  if approach steps 1 then give_and_return steps ~fossil ~row
  else Doctor_not_found

let run steps ~fossil =
  match steps.fossil_count fossil with
  | None -> Count_unread
  | Some 0 ->
      steps.log
        (Printf.sprintf "Fossil: no %s in the bag: taken as handed over." fossil);
      Already_handed_over
  | Some _ -> (
      match mt_moon_held steps ~fossil with
      | None -> Count_unread
      | Some mt_moon_fossil_held ->
          hand_over steps ~fossil ~row:(choice_row ~fossil ~mt_moon_fossil_held)
      )

let failure_code = function
  | Revived | Already_handed_over -> None
  | Count_unread -> Some "fossil_count_unread"
  | Doctor_not_found -> Some "fossil_doctor_not_found"
  | Doctor_not_held -> Some "fossil_doctor_not_held"
