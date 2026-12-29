module Member = Octopath0_readers.Party_member
module Cards = Octopath0_readers.Party_cards

type party = (Member.place * Cards.card) list
type step = Revive | Heal_front | Swap of Member.place * Member.place | Ready

(* What 復活處理, 恢復魔法 and BP傳遞 cost. *)
let revive_sp = 24
let heal_sp = 12
let pass_sp = 5

(* A member under this many percent of their HP is hurt: two heals after a
   round left the front at 92 or more. *)
let nearly_full_percent = 90
let percent = 100
let is_down (_, (c : Cards.card)) = c.hp.now = 0

let hurt (_, (c : Cards.card)) =
  c.hp.now * percent < c.hp.most * nearly_full_percent

let on side ((p : Member.place), _) = p.side = side
let is who (_, (c : Cards.card)) = c.member = who

let with_sp party who ~least ~for_ =
  match List.find_opt (is who) party with
  | None -> Error (Member.name who ^ " is not in the party")
  | Some card when is_down card ->
      Error (Printf.sprintf "%s is down and cannot %s" (Member.name who) for_)
  | Some (_, card) when card.sp.now < least ->
      Error
        (Printf.sprintf "%s has %d SP and needs %d to %s" (Member.name who)
           card.sp.now least for_)
  | Some _ -> Ok ()

let away (at, (c : Cards.card)) = Member.home c.member <> at

(* The first member away from home changes places with whoever is there; the
   hand goes from the front to the back, as it was played. *)
let homeward party =
  match List.find_opt away party with
  | Some (({ side = Front; _ } as at), c) -> Swap (at, Member.home c.member)
  | Some (at, c) -> Swap (Member.home c.member, at)
  | None -> Ready

let forward party =
  let gives_way c =
    on Member.Front c && (not (hurt c)) && not (is Member.Healer c)
  in
  match
    ( List.find_opt (fun c -> on Member.Back c && hurt c) party,
      List.find_opt gives_way party )
  with
  | Some (back, _), Some (front, _) -> Some (Swap (front, back))
  | _ -> None

let next party =
  let after check step = Result.map (fun () -> step) check in
  if List.exists is_down party then
    after
      (with_sp party Reviver ~least:revive_sp ~for_:"revive the fallen")
      Revive
  else
    match forward party with
    | Some swap -> Ok swap
    | None when List.exists (fun c -> on Member.Front c && hurt c) party ->
        after
          (with_sp party Healer ~least:heal_sp ~for_:"heal the front")
          Heal_front
    | None -> Ok (homeward party)

let check_ready party =
  match List.find_opt away party with
  | Some (at, c) ->
      Error
        (Printf.sprintf "%s stands at %s" (Member.name c.member)
           (Member.place_text at))
  | None ->
      with_sp party Healer ~least:(pass_sp + heal_sp)
        ~for_:"pass BP in a battle and heal after it"

let fallen party = List.length (List.filter is_down party)
let sp = List.fold_left (fun sum (_, (c : Cards.card)) -> sum + c.sp.now) 0
