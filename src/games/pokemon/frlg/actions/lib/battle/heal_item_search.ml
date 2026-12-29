type memory = { mutable held : string list option }

type game_steps = {
  at_cursor : string -> bool;
  read_held : string list -> string list option;
  select : string -> bool;
}

let fresh_memory () = { held = None }

let may_hold memory item =
  match memory.held with None -> true | Some held -> List.mem item held

let candidates memory wanted = List.filter (may_hold memory) wanted

(* A held item that is not found was the last one, or a row did not read: the
   pocket is read again on the next heal. *)
let select steps memory item =
  let found = steps.select item in
  if not found then memory.held <- None;
  found

let choose steps memory ~medicines wanted =
  match candidates memory wanted with
  | best :: _ when steps.at_cursor best -> Some best
  | [] -> None
  | _ :: _ ->
      if Option.is_none memory.held then
        memory.held <- steps.read_held medicines;
      List.find_opt (select steps memory) (candidates memory wanted)
