module Text = Frlg_text
module Hud = Frlg_readers.Battle_hud

type t = {
  fled : string;
  candidates : string list;
  probes : Wire.probe_spec list;
  mutable fled_reads : int;
  mutable asleep_hp : float option;
}

let line = Text.Text_lines.battle_message 0
let fled_line name = "Wild " ^ name ^ " fled!"
let used_line name = "Wild " ^ name ^ " used"
let reads_needed = 2

let of_probes ~shown_name probes =
  {
    fled = fled_line shown_name;
    candidates = [ fled_line shown_name; used_line shown_name ];
    probes;
    fled_reads = 0;
    asleep_hp = None;
  }

let make ~shown_name =
  Result.map (of_probes ~shown_name)
    (Text.Line_reading.probes ~ink:Text.Line_reading.light_ink
       (Text_data.glyphs ()) line
       [ fled_line shown_name; used_line shown_name ])

let probes t = t.probes

let see t m =
  match Text.Line_reading.pick line t.candidates m with
  | Read { text; _ } when text = t.fled -> (
      t.fled_reads <- t.fled_reads + 1;
      match (Hud.foe_status m, Hud.foe_hp_ratio m) with
      | Some Hud.Asleep, (Some _ as hp) -> t.asleep_hp <- hp
      | _ -> ())
  | Read _ | No_match _ -> ()

let fled t = t.fled_reads >= reads_needed
let fled_asleep t = if fled t then t.asleep_hp else None
