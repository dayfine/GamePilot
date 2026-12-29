(* Ship_healing and Healing_plan, against a menu that answers the presses. *)

module Healing = Octopath0_actions.Ship_healing
module Member = Octopath0_readers.Party_member

let case name input expectation = { Table_test.name; input; expectation }

let heal ?hp ?sp ?at ?swaps_work ?bag () () =
  let game = Scripted_menu.start ?hp ?sp ?at ?swaps_work ?bag () in
  let ending =
    match Healing.heal (Scripted_menu.steps game) with
    | Error why -> why
    | Ok r ->
        Printf.sprintf "%d down, %d SP, %s%s" r.fallen r.sp_spent
          (match r.fit with Ok () -> "fit" | Error why -> why)
          (if Scripted_menu.closed game then "" else ", menu open")
  in
  Scripted_menu.actions game ^ ending

let front row : Member.place = { row; side = Front }
let back row : Member.place = { row; side = Back }

let () =
  Table_test.run "ship_healing"
    [
      case "does nothing for a whole party" (heal ()) "0 down, 0 SP, fit";
      case "heals the front until it is nearly full"
        (heal ~hp:[ (Healer, 700); (Decoy, 1500) ] ())
        "畢烏斯 casts; 畢烏斯 casts; 0 down, 24 SP, fit";
      case "revives everyone first"
        (heal ~hp:[ (Healer, 0); (Netter, 0) ] ())
        "席亞莎 casts; 席亞莎 casts; 畢烏斯 casts; 畢烏斯 casts; 2 down, 72 SP, fit";
      case "brings a hurt back member forward and home again"
        (heal ~hp:[ (Collector_reserve, 1000); (Healer, 1000) ] ())
        "swap row 2 front, row 4 back; 畢烏斯 casts; 畢烏斯 casts; swap row 2 front, \
         row 4 back; 0 down, 24 SP, fit";
      case "brings several hurt back members forward"
        (heal ~hp:[ (Reviver, 1500); (Thief, 1500) ] ())
        "swap row 2 front, row 1 back; swap row 3 front, row 3 back; 畢烏斯 \
         casts; swap row 2 front, row 1 back; swap row 3 front, row 3 back; 0 \
         down, 12 SP, fit";
      case "heals a hurt front before bringing the back forward"
        (heal
           ~hp:
             [ (Netter, 1500); (Decoy, 1500); (Collector, 1500); (Thief, 1500) ]
           ())
        "畢烏斯 casts; swap row 2 front, row 3 back; 畢烏斯 casts; swap row 2 front, \
         row 3 back; 0 down, 24 SP, fit";
      case "puts members found away from home back"
        (heal ~at:[ (Thief, front 2); (Decoy, back 2) ] ())
        "swap row 3 front, row 3 back; 0 down, 0 SP, fit";
      case "gives the fallen second healer an olive"
        (heal ~hp:[ (Reviver, 0) ] ())
        "復活的橄欖 on row 1 back; swap row 2 front, row 1 back; 畢烏斯 casts; 畢烏斯 \
         casts; swap row 2 front, row 1 back; 1 down, 24 SP, fit";
      case "gives the second healer a plum when she cannot pay"
        (heal ~hp:[ (Netter, 0) ] ~sp:[ (Reviver, 23) ] ())
        "恢復SP的李子 on row 1 back; 席亞莎 casts; 畢烏斯 casts; 畢烏斯 casts; 1 down, 48 \
         SP, fit";
      case "gives the healer plums until he can pay for a round"
        (heal ~sp:[ (Healer, 16) ] ())
        "恢復SP的李子 on row 1 front; 0 down, 0 SP, fit";
      case "gives the healer a plum to heal the front"
        (heal ~hp:[ (Decoy, 1500) ] ~sp:[ (Healer, 11) ] ())
        "恢復SP的李子 on row 1 front; 畢烏斯 casts; 0 down, 12 SP, fit";
      case "stops when the plums are used up"
        (heal ~sp:[ (Healer, 16) ] ~bag:[] ())
        "the bag shows no 恢復SP的李子";
      case "stops when two members did not change places"
        (heal ~hp:[ (Collector_reserve, 1000) ] ~swaps_work:false ())
        "swap row 2 front, row 4 back; the two members did not change places";
    ]
