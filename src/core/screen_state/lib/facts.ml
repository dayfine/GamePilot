type t = {
  fade : Fade.t;
  banner : bool;
  arrived : bool;
  dialog : bool;
  battle : bool;
  free_control : bool;
  screen_still : bool;
  player_still : bool;
}

let make ?(fade = Fade.No_fade) ?(banner = false) ?(arrived = false)
    ?(dialog = false) ?(battle = false) ?(free_control = false)
    ?(screen_still = false) ?(player_still = false) () =
  {
    fade;
    banner;
    arrived;
    dialog;
    battle;
    free_control;
    screen_still;
    player_still;
  }

let update ?fade ?banner ?arrived ?dialog ?battle ?free_control ?screen_still
    ?player_still t =
  {
    fade = Option.value fade ~default:t.fade;
    banner = Option.value banner ~default:t.banner;
    arrived = Option.value arrived ~default:t.arrived;
    dialog = Option.value dialog ~default:t.dialog;
    battle = Option.value battle ~default:t.battle;
    free_control = Option.value free_control ~default:t.free_control;
    screen_still = Option.value screen_still ~default:t.screen_still;
    player_still = Option.value player_still ~default:t.player_still;
  }

let none = make ()
let shows_warp t = t.fade <> Fade.No_fade || t.banner || t.arrived
