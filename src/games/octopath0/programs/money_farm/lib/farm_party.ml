open Octopath0_readers

type role =
  | Healer
  | Reviver
  | Netter
  | Netter_reserve
  | Decoy
  | Thief
  | Collector
  | Collector_reserve

type member = { who : Character.t; home : Party_place.t }
type t = role -> member

let roles =
  [
    Healer;
    Reviver;
    Netter;
    Netter_reserve;
    Decoy;
    Thief;
    Collector;
    Collector_reserve;
  ]

let member name row side = { who = { name }; home = { row; side } }

let recorded = function
  | Healer -> member "畢烏斯" 0 Front
  | Reviver -> member "席亞莎" 0 Back
  | Netter -> member "Kosmos" 1 Front
  | Netter_reserve -> member "海德妮" 1 Back
  | Decoy -> member "歐爾貝克" 2 Front
  | Thief -> member "克爾薩斯" 2 Back
  | Collector -> member "芬恩" 3 Front
  | Collector_reserve -> member "黛麗緹雅" 3 Back

let who party role = (party role).who
let role_of party who = List.find_opt (fun role -> (party role).who = who) roles
let members party = List.map (who party) roles

let setup party : Octopath0_actions.Party_setup.t =
  {
    homes = List.map (fun role -> ((party role).who, (party role).home)) roles;
    healer = who party Healer;
    reviver = who party Reviver;
  }
