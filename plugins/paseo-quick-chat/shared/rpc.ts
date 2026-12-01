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

export const consumePendingOpenRpc = defineRpc({
  name: "quick_chat.consume_pending",
  input: z.object({}),
  output: z.object({
    pending: z
      .object({
        workspaceId: z.string(),
        path: z.string(),
      })
      .nullable(),
  }),
});
