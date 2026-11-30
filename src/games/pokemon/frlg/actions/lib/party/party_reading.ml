type t = {
  log : string -> unit;
  read_species :
    unit -> (string option list, Pokemon_engine.Failure.cause) result;
  roster : Party_roster.t ref;
  stated : bool;
  mutable known : bool;
}

let game_read ~log () =
  let species = ref [] in
  Result.map
    (fun () -> !species)
    (Menu_input.run (fun () -> species := Party_species.read_all ~log))

let create ?read_species ~log stated =
  {
    log;
    read_species = Option.value read_species ~default:(game_read ~log);
    roster = ref (Option.value stated ~default:(Party_roster.of_list []));
    stated = Option.is_some stated;
    known = Option.is_some stated;
  }

(* The PC's own pick decides who leaves or joins, which the reckoned party
   only follows: after one, the next member found by species is read again. *)
let party_changes = [ "pc_deposit"; "pc_withdraw" ]
let roster t = t.roster

(* From the overworld, back to it. *)
let read t =
  Result.map
    (fun species ->
      t.roster := Party_roster.of_read species;
      t.known <- true;
      t.log
        ("Party: read " ^ String.concat ", " (Party_roster.to_list !(t.roster))))
    (t.read_species ())

let guard t (name, (handler : Pokemon_engine.Game.game_action)) =
  let handled event args =
    let result = handler event args in
    if (not t.stated) && List.mem name party_changes then t.known <- false;
    result
  in
  let run event args =
    if t.known || not (Action_args.picks_member ~action:name args) then
      handled event args
    else Result.bind (read t) (fun () -> handled event args)
  in
  (name, run)
