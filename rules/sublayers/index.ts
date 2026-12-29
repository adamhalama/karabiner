import { KarabinerRules } from "../../types.ts";
import { createHyperSubLayers } from "../../utils.ts";

import { browse }    from "./browse.ts";
import { openApps }  from "./open-apps.ts";
import { comms }     from "./comms.ts";
import { system }    from "./system.ts";
import { move }      from "./move.ts";
import { raycast }   from "./raycast.ts";
import { utils }     from "./utils.ts";
import { t3Code }    from "./t3-code.ts";

const globalLayers = {
  ...browse,
  ...openApps,
  ...comms,
  ...system,
  ...move,
  ...raycast,
  ...utils,
};

export const sublayerRules: KarabinerRules[] = createHyperSubLayers(
  globalLayers,
  t3Code
);
