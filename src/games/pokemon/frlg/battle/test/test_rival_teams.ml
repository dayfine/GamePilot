(* Rival teams per starter and encounter (Frlg_battle.Rival_teams). *)

open Table_test
module R = Frlg_battle.Rival_teams

let case name input expectation = { Table_test.name; input; expectation }

let show_result = function
  | Ok foes -> String.concat "," foes
  | Error msg -> "error: " ^ msg

let () =
  run "frlg_rival_teams"
    [
      case "squirtle oaks_lab -> bulbasaur"
        (fun () ->
          show_result (R.foes_for ~starter:"squirtle" ~encounter:"oaks_lab"))
        "bulbasaur";
      case "charmander oaks_lab -> squirtle"
        (fun () ->
          show_result (R.foes_for ~starter:"charmander" ~encounter:"oaks_lab"))
        "squirtle";
      case "bulbasaur oaks_lab -> charmander"
        (fun () ->
          show_result (R.foes_for ~starter:"bulbasaur" ~encounter:"oaks_lab"))
        "charmander";
      case "charmander cerulean"
        (fun () ->
          show_result (R.foes_for ~starter:"charmander" ~encounter:"cerulean"))
        "pidgeotto,abra,rattata,squirtle";
      case "charmander ss_anne"
        (fun () ->
          show_result (R.foes_for ~starter:"charmander" ~encounter:"ss_anne"))
        "pidgeotto,raticate,kadabra,wartortle";
      case "charmander pokemon_tower"
        (fun () ->
          show_result
            (R.foes_for ~starter:"charmander" ~encounter:"pokemon_tower"))
        "pidgeotto,growlithe,exeggcute,kadabra,wartortle";
      case "charmander silph"
        (fun () ->
          show_result (R.foes_for ~starter:"charmander" ~encounter:"silph"))
        "pidgeot,growlithe,exeggcute,alakazam,blastoise";
      case "charmander route22_late"
        (fun () ->
          show_result
            (R.foes_for ~starter:"charmander" ~encounter:"route22_late"))
        "pidgeot,rhyhorn,growlithe,exeggcute,alakazam,blastoise";
      case "charmander champion"
        (fun () ->
          show_result (R.foes_for ~starter:"charmander" ~encounter:"champion"))
        "pidgeot,alakazam,rhydon,arcanine,exeggutor,blastoise";
      case "squirtle champion"
        (fun () ->
          show_result (R.foes_for ~starter:"squirtle" ~encounter:"champion"))
        "pidgeot,alakazam,rhydon,gyarados,arcanine,venusaur";
      case "bulbasaur champion"
        (fun () ->
          show_result (R.foes_for ~starter:"bulbasaur" ~encounter:"champion"))
        "pidgeot,alakazam,rhydon,exeggutor,gyarados,charizard";
      case "unknown starter rejected"
        (fun () ->
          show_result (R.foes_for ~starter:"pikachu" ~encounter:"cerulean"))
        "error: unknown FRLG starter \"pikachu\" (expected bulbasaur, \
         charmander, or squirtle)";
      case "unknown encounter rejected"
        (fun () ->
          show_result (R.foes_for ~starter:"charmander" ~encounter:"indigo"))
        "error: unknown FRLG rival encounter \"indigo\"";
    ]
