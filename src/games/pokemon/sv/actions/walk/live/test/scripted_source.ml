module Source = Sv_dodging.Way_source

type asked = { t_ms : float; battles : int; in_battle : bool }
type worked_out = Source.worked_out = { asked_ms : float; start_ms : float }

type way = {
  moves : Sv_rules.Walk_args.stick_move list;
  worked_out : worked_out;
}

type answer = Nothing_new | Unknown of string | Run of way | Give_up of string

let told : answer -> Source.answer = function
  | Nothing_new -> Nothing_new
  | Unknown why -> Unknown why
  | Run { moves; worked_out } -> Run { stretch = Moves moves; worked_out }
  | Give_up why -> Give_up why

let fled battles : Source.event -> int = function
  | Fled _ -> battles + 1
  | Picture _ | Battle_began _ -> battles

let rec camera ?(battles = 0) wish : Source.camera =
  {
    probes = [];
    on = (fun event -> camera ~battles:(fled battles event) wish);
    wish =
      (fun _ ~on_level_ground:_ ~downhill:_ ~t_ms ~start_ms ->
        let asked = { t_ms; battles; in_battle = false } in
        (wish asked ~start_ms, camera ~battles wish));
  }

let rec source ?(battles = 0) ~wish answer : Source.t =
  let on estimate (event : Source.event) : Source.told =
    let battles = fled battles event in
    let in_battle =
      match event with Battle_began _ -> true | Picture _ | Fled _ -> false
    in
    let asked = { t_ms = Source.at_ms event; battles; in_battle } in
    {
      answer = told (answer asked);
      estimate;
      next = source ~battles ~wish answer;
    }
  in
  {
    probes = [];
    on;
    course = (fun _ ~t_ms:_ -> None);
    on_level_ground = (fun _ ~t_ms:_ -> false);
    downhill = false;
    beside = Sv_rules.Route_legs.nothing_beside;
    ground = [];
    companions = false;
    camera = camera wish;
  }

let source ~wish answer = source ~wish answer
