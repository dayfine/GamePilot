module Move_type = Sv_rules.Move_type

type game_steps = {
  read_moves : member:int -> (Wire.rgb option list, string) result;
  log : string -> unit;
}

let names moves = String.concat ", " (List.map Move_type.name moves)

(* A read icon by the types it can show: two when their colours are too close
   to tell apart (Normal and Rock, Dark and Ghost). *)
let icon_name = function
  | None -> "empty"
  | Some rgb -> (
      match
        List.filter (fun t -> Sv_readers.Type_icon.shows t rgb) Move_type.all
      with
      | [] -> "?"
      | types -> String.concat "/" (List.map Move_type.name types))

(* [moves] on the top slots in order, every slot below them empty. *)
let rec shows_exactly moves icons =
  match (moves, icons) with
  | t :: moves, Some rgb :: icons ->
      Sv_readers.Type_icon.shows t rgb && shows_exactly moves icons
  | [], icons -> List.for_all Option.is_none icons
  | _ :: _, ([] | None :: _) -> false

(* One line for a slot that differs, [None] for one that matches. *)
let mismatch steps ({ slot; moves } : Sv_rules.Action.party_slot) =
  match steps.read_moves ~member:slot with
  | Error e ->
      let e =
        if String.ends_with ~suffix:"." e then
          String.sub e 0 (String.length e - 1)
        else e
      in
      Some (Printf.sprintf "slot %d: %s" slot e)
  | Ok icons when shows_exactly moves icons -> None
  | Ok icons ->
      Some
        (Printf.sprintf "slot %d expected %s but read %s" slot (names moves)
           (String.concat ", " (List.map icon_name icons)))

let run steps ~slots =
  match List.filter_map (mismatch steps) slots with
  | [] ->
      steps.log
        (Printf.sprintf "SV party_check: %d slot(s) as expected."
           (List.length slots));
      Ok ()
  | lines -> Error ("SV party_check: " ^ String.concat "; " lines ^ ".")

let probes = Party_lead.probes

let live_game_steps ~log =
  let lead = Party_lead.live_game_steps ~log in
  { read_moves = lead.read_moves; log }
