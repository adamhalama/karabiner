import { app, open } from "../../utils.ts";

export const openApps = {
  o: {
    b: app("Ardia"),
    e: app("Visual Studio Code"), // editor
   
    a: open('-a "$HOME/Library/Application Support/t3-switch/Selected.app"'), // "agent"
    w: open('-a "$HOME/Library/Application Support/t3-switch/Selected.app"'), // write
    
    // a: app("ChatGPT"), // "agent"
    // w: app("ChatGPT"), // write
    t: app("cmux"), // terminal

    c: app("BusyCal"),
    m: app("Spark Desktop"), // mail
    n: app("Obsidian"), // notes
    p: app("Bitwarden"),
    f: app("Finder"),

    s: app("Spotify"),
    
    r: app("Miro"), // Mi'r'o
    l: app("Notion"),
    i: app("Notion"),
  },
} as const;
