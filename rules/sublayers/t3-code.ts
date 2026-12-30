import type { AppSublayers } from "../../utils.ts";

const picker = ["left_command", "left_shift"] as const;
const step = ["left_control", "left_shift"] as const;
const model = ["left_control", "left_option", "left_shift"] as const;

export const t3Code: AppSublayers = {
  description: "T3 Code (Fork) – models and reasoning effort",
  bundleIdentifiers: ["^com\\.adamhalama\\.t3code\\.fork$"],
  layers: {
    // Tap M for models. Hold M for the usual movement keys in move.ts.
    m: {
      tap: { key_code: "m", modifiers: picker },
    },

    // Tap F for the effort picker. Hold F to pick a model or step effort.
    f: {
      tap: { key_code: "e", modifiers: picker },
      commands: {
        // Astra, Sol, Opus and Neon. The fork resolves the exact provider.
        a: { to: [{ key_code: "a", modifiers: model, repeat: false }] },
        s: { to: [{ key_code: "s", modifiers: model, repeat: false }] },
        o: { to: [{ key_code: "o", modifiers: model, repeat: false }] },
        n: { to: [{ key_code: "n", modifiers: model, repeat: false }] },

        // J decreases effort, K increases it.
        j: { to: [{ key_code: "comma",  modifiers: step, repeat: false }] },
        k: { to: [{ key_code: "period", modifiers: step, repeat: false }] },
      },
    },
  },
};
