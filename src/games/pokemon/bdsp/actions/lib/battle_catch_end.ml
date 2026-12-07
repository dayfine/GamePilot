module B = Switch.Black_screen
module WG = Screen_graph.Watch_graph
module SW = Screen_graph.Screen_watch
module SWS = Screen_graph.Screen_watch_steps
module Exp_panel = Bdsp_readers.Battle_exp_panel
module Receive = Bdsp_readers.Receive_pokemon_screen
module CR = Pokemon_catch.Catch_runner

type timing = {
  press_hold_ms : int;
  press_cooldown_ms : int;
  black_hold_ms : float;
  timeout_ms : int;
}

let receive_hold_ms = 300.
let hold_poll_ms = 50
let receive_gone_wait_ms = 400
let battle_over_wait_ms = 1000
let probes ~picture = Receive.probes ~picture

type sight = Exp_panel | Receive | Black | Other

type state =
  | Watching
  | Saw_exp
  | Received of { exp : bool }
  | After_received of { exp : bool }
  | In_black of { exp : bool; received : bool }

let all_states =
  [
    Watching;
    Saw_exp;
    Received { exp = false };
    Received { exp = true };
    After_received { exp = false };
    After_received { exp = true };
    In_black { exp = false; received = false };
    In_black { exp = false; received = true };
    In_black { exp = true; received = false };
    In_black { exp = true; received = true };
  ]

let show_state = function
  | Watching -> "Watching"
  | Saw_exp -> "Saw_exp"
  | Received { exp } -> Printf.sprintf "Received(exp=%b)" exp
  | After_received { exp } -> Printf.sprintf "After_received(exp=%b)" exp
  | In_black { exp; received } ->
      Printf.sprintf "In_black(exp=%b,received=%b)" exp received

let classify m =
  if B.shown m then Black
  else if Receive.shown m then Receive
  else if Exp_panel.shown m then Exp_panel
  else Other

let verdict ~balls_thrown ~exp ~received : CR.event =
  if received && balls_thrown > 0 then CR.Caught
  else if received then CR.Unexpected "caught screen before any ball was thrown"
  else if exp then CR.Foe_fainted
  else
    CR.Unexpected
      "battle ended with no EXP panel and no caught screen (the foe fled or \
       our party blacked out)"

let timed_out ~exp ~received =
  CR.Unexpected
    (Printf.sprintf
       "timed out before the battle's end (EXP panel %b, caught screen %b)" exp
       received)

let stuck_black ~exp ~received =
  CR.Unexpected
    (Printf.sprintf
       "the battle's black screen did not clear (EXP panel %b, caught screen \
        %b)"
       exp received)

let on_timeout = function
  | Watching -> timed_out ~exp:false ~received:false
  | Saw_exp -> timed_out ~exp:true ~received:false
  | Received { exp } | After_received { exp } -> timed_out ~exp ~received:true
  | In_black { exp; received } -> stuck_black ~exp ~received

let press_b t =
  [
    Wire.press ~hold_ms:t.press_hold_ms ~cooldown_ms:t.press_cooldown_ms
      [ Wire.B ];
  ]

let black_edge t ~exp ~received =
  WG.edge
    ~hold:(WG.Hold_ms { duration_ms = t.black_hold_ms; poll_ms = 0 })
    (( = ) Black)
    (WG.Goto (In_black { exp; received }))

let receive_edge ~exp =
  WG.edge ~log:"BDSP: the caught Pokémon's screen: caught; B answers No"
    ~hold:(WG.Hold_ms { duration_ms = receive_hold_ms; poll_ms = hold_poll_ms })
    (( = ) Receive)
    (WG.Goto (Received { exp }))

let exp_edge =
  WG.edge
    ~log:"BDSP: EXP panel: the foe was caught or fainted; pressing B through"
    (( = ) Exp_panel) (WG.Goto Saw_exp)

let in_black_node t ~balls_thrown ~exp ~received =
  let clear_hold = WG.Hold_ms { duration_ms = t.black_hold_ms; poll_ms = 0 } in
  let clear_edge =
    WG.edge ~log:"BDSP: the battle's black screen is over" ~hold:clear_hold
      ~after_ms:battle_over_wait_ms
      (fun s -> s <> Black)
      (WG.Finish (verdict ~balls_thrown ~exp ~received))
  in
  { WG.edges = [ clear_edge ]; advance = WG.Wait; poll_ms = 0 }

let press_node advance edges = { WG.edges; advance; poll_ms = 0 }

let node_of t ~balls_thrown =
  let advance = WG.Press (press_b t) in
  function
  | Watching ->
      press_node advance
        [
          black_edge t ~exp:false ~received:false;
          receive_edge ~exp:false;
          exp_edge;
        ]
  | Saw_exp ->
      press_node advance
        [ black_edge t ~exp:true ~received:false; receive_edge ~exp:true ]
  | Received { exp } ->
      let gone_edge =
        WG.edge ~after_ms:receive_gone_wait_ms
          (fun s -> s <> Receive)
          (WG.Goto (After_received { exp }))
      in
      press_node advance [ black_edge t ~exp ~received:true; gone_edge ]
  | After_received { exp } ->
      press_node advance [ black_edge t ~exp ~received:true ]
  | In_black { exp; received } -> in_black_node t ~balls_thrown ~exp ~received

let watch_graph t ~balls_thrown : (state, sight, CR.event) WG.t =
  {
    name = "bdsp_catch_end";
    probes = [];
    classify;
    initial = Watching;
    states = all_states;
    node = node_of t ~balls_thrown;
    timeout_ms = float_of_int t.timeout_ms;
    on_timeout;
    show = show_state;
  }

let finish ~log t ~balls_thrown first =
  let graph = watch_graph t ~balls_thrown in
  let steps = SWS.make ~first ~log graph in
  Ok (SW.run graph steps)
