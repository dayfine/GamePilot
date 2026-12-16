module J = Json_field

let ( let* ) = J.( let* )
let ( let+ ) = J.( let+ )

type member = Species of string | Slot of int

let decode ~action read args =
  Result.map_error
    (Pokemon_engine.Failure.cause ~repeats:true "bad_args")
    (read ~where:(action ^ ": ") args)

let party_slots = 6

let slot ~where key args =
  let* n = J.int ~where key args in
  if n < 1 || n > party_slots then
    J.error "%s%s is %d, not a party slot (1-%d)." where key n party_slots
  else Ok n

let role_species ~options ~where args role =
  let* species = J.string_opt ~where "species" args in
  match (Run_options.find options role, species) with
  | Some s, _ | None, Some s -> Ok (Some s)
  | None, None ->
      J.error "%srole %s needs --options %s=SPECIES or species." where role role

let species_opt ?(options = Run_options.none) ~where args =
  let* role = J.string_opt ~where "role" args in
  match role with
  | Some role -> role_species ~options ~where args role
  | None -> J.string_opt ~where "species" args

let member ?(options = Run_options.none) ~where args =
  let* species = species_opt ~options ~where args in
  match species with
  | Some species -> Ok (Species species)
  | None when J.has "target_slot" args ->
      let+ n = slot ~where "target_slot" args in
      Slot n
  | None -> J.error "%sneeds species or target_slot." where

let member_to_string = function
  | Species s -> s
  | Slot n -> Printf.sprintf "slot %d" n

let member_keys =
  [ "species"; "sweeper"; "knock_off_species"; "recycle_species" ]

(* One slug, or a list of them (a Day Care's two parents). *)
let slugs ~where key args =
  match J.find key args with
  | Some (`List _ as l) -> J.strings (where ^ key) l
  | _ -> Result.map Option.to_list (J.string_opt ~where key args)

let named_species ~where args =
  let+ named = J.map_list (fun key -> slugs ~where key args) member_keys in
  List.concat named

let field_move_users =
  [
    ("cut_tree", "cut");
    ("cut_from_party", "cut");
    ("fly", "fly");
    ("surf", "surf");
    ("push_boulder", "strength");
    ("waterfall", "waterfall");
  ]

(* The badge each HM needs outside battle, by field move: pret pokefirered
   src/party_menu.c (FLAG_BADGE01_GET + the field move, from
   include/constants/party_menu.h: Flash 0 to Waterfall 6), the overworld
   prompts in data/scripts/field_moves.inc (Cut, Rock Smash, Strength) and
   src/field_control_avatar.c (Surf, Waterfall). *)
let field_move_badges =
  [
    ("flash", "boulder");
    ("cut", "cascade");
    ("fly", "thunder");
    ("strength", "rainbow");
    ("surf", "soul");
    ("rock_smash", "marsh");
    ("waterfall", "volcano");
  ]

let badge_needed action =
  Option.bind (List.assoc_opt action field_move_users) (fun m ->
      List.assoc_opt m field_move_badges)

(* A capture counts the party, to know whether a catch joins it or goes to the
   PC; a deposit's member may be named by what it holds, and is looked for by
   its species; an egg RNG pickup checks the hatched egg's star in the slot
   after the party's last. *)
let picks_member ~action args =
  action = "capture" || action = "pc_deposit" || action = "egg_rng"
  || (not (List.mem_assoc action field_move_users))
     && (J.has "role" args
        || List.exists (fun key -> J.has key args) member_keys)

let deposited_species ~where args =
  Option.fold ~none:(Ok [])
    ~some:(J.strings (where ^ "species"))
    (J.find "species" args)
