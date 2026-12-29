(* Octopus_battle and its tactics, against scripted battles whose menus answer
   the presses. *)

module Battle = Octopath0_money_farm.Octopus_battle
module Reset_rule = Octopath0_money_farm.Reset_rule
module Member = Octopath0_readers.Party_member
open Scripted_battle

let case name input expectation = { Table_test.name; input; expectation }
let front row : Member.place = { row; side = Front }
let back row : Member.place = { row; side = Back }

let turn ?(opens_on = Octopath0_readers.Battle_cursor.Commands 0) ?(fallen = [])
    ?(max_boost = true) ?row actor =
  let row = Option.value ~default:(Member.home actor).row row in
  Turn { actor; row; opens_on; fallen; max_boost }

let ending_text (b : Battle.t) =
  let ending =
    match b.ending with
    | Paid -> "paid"
    | Given_up reason -> "reset, " ^ Reset_rule.text reason
  in
  Printf.sprintf "%s, %d down" ending b.fallen

let fight beats () =
  let steps, moves = steps beats in
  let ending =
    match Battle.fight steps with Ok b -> ending_text b | Error e -> e
  in
  moves () ^ ending

let first_turn =
  [ turn Decoy; turn Netter; turn Healer; turn Collector; Playing [] ]

let first_moves =
  "歐爾貝克 own 3 boost 0; Kosmos own 3 boost 0; 畢烏斯 learned 0 boost 3 on row 4 \
   front; 芬恩 learned 1 boost 3; "

let paid = first_turn @ [ Message Money_received; Playing [] ]
let thief_out = [ Message Escaped; Nothing ]

let full_round =
  fight (paid @ [ turn Netter; turn Healer; turn Decoy; Playing [] ] @ thief_out)

let spark_before_payout =
  fight
    (first_turn
    @ [ Spark; Playing []; Message Money_received; Playing []; turn Decoy ]
    @ thief_out)

let failed_escape =
  fight
    (paid
    @ [ turn Decoy; Message Escape_failed; Playing [ front 0 ] ]
    @ [
        turn Netter ~opens_on:(Skills 3);
        turn Reviver ~row:0 ~fallen:[ back 0 ];
        turn Thief ~opens_on:(Commands 6) ~fallen:[ back 0 ];
        Playing [ back 0 ];
      ]
    @ thief_out)

let thief_down =
  fight
    (paid
    @ [ turn Decoy ~opens_on:(Commands 6) ~fallen:[ back 2 ]; Playing [] ]
    @ thief_out)

let row_3_down =
  fight
    (paid @ [ turn Healer ~fallen:[ front 2; back 2 ]; Playing [] ] @ thief_out)

let four = [ front 0; back 0; front 1; back 2 ]

let () =
  Table_test.run "octopus_battle"
    [
      case "a spark before the payout is no turn" spark_before_payout
        (first_moves ^ "克爾薩斯 escapes; paid, 0 down");
      case "takes the money and brings the thief in to escape" full_round
        (first_moves
       ^ "Kosmos own 3 boost 0; 畢烏斯 defends; 克爾薩斯 escapes; paid, 0 down");
      case "tries again after a failed escape, the thief already in front"
        failed_escape
        (first_moves
       ^ "克爾薩斯 escapes; Kosmos own 3 boost 0; 席亞莎 defends; 克爾薩斯 escapes; paid, \
          1 down");
      case "the front member of row 3 escapes when the thief is down" thief_down
        (first_moves ^ "歐爾貝克 escapes; paid, 1 down");
      case "anyone escapes when row 3 is down" row_3_down
        (first_moves ^ "畢烏斯 escapes; paid, 2 down");
      case "resets when the money taker is down before moving"
        (fight [ turn Decoy; turn Netter ~fallen:[ back 3 ] ])
        "歐爾貝克 own 3 boost 0; reset, the money taker fell before moving, 1 down";
      case "resets when the money skill pays nothing"
        (fight (first_turn @ [ turn Decoy ]))
        (first_moves ^ "reset, taking the money failed, 0 down");
      case "resets once four are down, without waiting for a turn"
        (fight (paid @ [ Playing four; Playing four ]))
        (first_moves ^ "reset, 4 members have fallen, 4 down");
      case "keeps the money skill for a turn with BP for MAX"
        (fight
           [
             turn Collector ~max_boost:false;
             turn Collector;
             Message Money_received;
             turn Thief;
             Message Escaped;
           ])
        "芬恩 defends; 芬恩 learned 1 boost 3; 克爾薩斯 escapes; paid, 0 down";
      case "stops when no turn ever opens" (fight [ Nothing ])
        "no turn opens in the battle";
    ]
