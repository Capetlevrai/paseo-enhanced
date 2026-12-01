import { defineRpc } from "@getpaseo/plugin";
import { z } from "zod";

export const openQuickChatRpc = defineRpc({
  name: "quick_chat.open",
  input: z.object({}),
  output: z.object({
    workspaceId: z.string(),
    path: z.string(),
  }),
});
