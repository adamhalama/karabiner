import { app, open } from "../../utils.ts";

export const openApps = {
  o: {
    b: app("Zen"),
    e: app("Visual Studio Code"), // editor
   
    a: app("T3 Code (Alpha)"), // "agent"
    w: app("T3 Code (Alpha)"), // write
    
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
