module Character = Octopath0_readers.Character
module Place = Octopath0_readers.Party_place
module Cards = Octopath0_readers.Party_cards

type party = (Place.t * Cards.card) list

type step =
  | Revive
  | Heal_front
  | Use_item of Octopath0_readers.Healing_item.t * Place.t
  | Swap of Place.t * Place.t
  | Ready

(* What 復活處理, 恢復魔法 and BP傳遞 cost. *)
let revive_sp = 24
let heal_sp = 12
let pass_sp = 5
let ready_sp = pass_sp + heal_sp

(* A member under this many percent of their HP is hurt: two heals after a
   round left the front at 92 or more. *)
let nearly_full_percent = 90
let percent = 100
let is_down (_, (c : Cards.card)) = c.hp.now = 0

let hurt (_, (c : Cards.card)) =
  c.hp.now * percent < c.hp.most * nearly_full_percent

let on side ((p : Place.t), _) = p.side = side
let is who (_, (c : Cards.card)) = c.member = who

let with_sp party who ~least ~for_ =
  match List.find_opt (is who) party with
  | None -> Error (who.Character.name ^ " is not in the party")
  | Some card when is_down card ->
      Error (Printf.sprintf "%s is down and cannot %s" who.Character.name for_)
  | Some (_, card) when card.sp.now < least ->
      Error
        (Printf.sprintf "%s has %d SP and needs %d to %s" who.Character.name
           card.sp.now least for_)
  | Some _ -> Ok ()

(* The member's home, when they stand elsewhere. *)
let home_from setup (at, (c : Cards.card)) =
  Option.bind (Party_setup.home setup c.member) (fun home ->
      if home = at then None else Some (at, home))

(* The first member away from home changes places with whoever is there; the
   hand goes from the front to the back, as it was played. *)
let homeward setup party =
  match List.find_map (home_from setup) party with
  | Some ((({ side = Front; _ } : Place.t) as at), home) -> Swap (at, home)
  | Some (at, home) -> Swap (home, at)
  | None -> Ready

let forward (setup : Party_setup.t) party =
  let gives_way c =
    on Place.Front c && (not (hurt c)) && not (is setup.healer c)
  in
  match
    ( List.find_opt (fun c -> on Place.Back c && hurt c) party,
      List.find_opt gives_way party )
  with
  | Some (back, _), Some (front, _) -> Some (Swap (front, back))
  | _ -> None

(* The step, or first the item its caster needs for it. *)
let cast_by party who ~least step =
  match List.find_opt (is who) party with
  | None -> Error (who.Character.name ^ " is not in the party")
  | Some ((at, _) as card) when is_down card -> Ok (Use_item (Revive_olive, at))
  | Some (at, card) when card.sp.now < least -> Ok (Use_item (Sp_plum, at))
  | Some _ -> Ok step

let next ~(setup : Party_setup.t) party =
  if List.exists is_down party then
    cast_by party setup.reviver ~least:revive_sp Revive
  else
    match forward setup party with
    | Some swap -> Ok swap
    | None when List.exists (fun c -> on Place.Front c && hurt c) party ->
        cast_by party setup.healer ~least:heal_sp Heal_front
    | None -> cast_by party setup.healer ~least:ready_sp (homeward setup party)

let check_ready ~(setup : Party_setup.t) party =
  let away (who, home) =
    List.exists
      (fun (at, (c : Cards.card)) -> c.member = who && at <> home)
      party
  in
  match List.find_opt away setup.homes with
  | Some ((who : Character.t), home) ->
      Error (Printf.sprintf "%s is not at %s" who.name (Place.text home))
  | None ->
      with_sp party setup.healer ~least:ready_sp
        ~for_:"pass BP in a battle and heal after it"

let fallen party = List.length (List.filter is_down party)
let sp = List.fold_left (fun sum (_, (c : Cards.card)) -> sum + c.sp.now) 0
