import type { AppSublayers } from "../../utils.ts";

const picker = ["left_command", "left_shift"] as const;
const step = ["left_control", "left_shift"] as const;

const switcher = '"$HOME/.config/karabiner/scripts/t3-model"';

// Provider IDs distinguish planner and proxy instances.
function favorite(provider: string, model: string) {
  return {
    description: `Pick ${model} via ${provider}`,
    to: [{ shell_command: `${switcher} ${provider} ${model}` }],
  };
}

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
      onPress: { shell_command: `${switcher} --prepare` },
      commands: {
        a: favorite("codex", "gpt-6.3-astra"),
        s: favorite("codex", "gpt-6.2-sol"),
        o: favorite("claudeAgent", "claude-opus-5-6"),
        n: favorite("antigravity-proxy", "gemini-4-neon"),

        // J decreases effort, K increases it.
        j: { to: [{ key_code: "comma",  modifiers: step, repeat: false }] },
        k: { to: [{ key_code: "period", modifiers: step, repeat: false }] },
      },
    },
  },
};
