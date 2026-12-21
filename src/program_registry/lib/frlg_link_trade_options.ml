open Descriptor

let console_count = 2
let options = Frlg_actions.Link_trade_options.decls

let program ~game =
  Descriptor.make ~id:"frlg.link_trade" ~game ~name:"Link Trade"
    ~category:Dex_collection
    ~description:
      "Trades party Pokemon between two linked consoles, supporting straight \
       swaps and cyclic touch-trades."
    ~doc:"docs/guide/frlg/link_trade.md" ~backends:[ Mgba; Switch ]
    ~viewport:Nso_gba ~rules:Pokemon_grid ~options
    ~consoles:
      (Multi
         {
           min_consoles = console_count;
           max_consoles = console_count;
           roles = [ "left"; "right" ];
         })
    ()
