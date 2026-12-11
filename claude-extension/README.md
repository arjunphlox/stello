# Stello for Claude

A Claude desktop extension that lets Claude read your Stello Library: search your saves, open one, see related saves, count your tags and kinds over time, open canvases and saved views, and look at a save's picture.

It runs on your computer only and reads only the library folder you pick. Stello has no server and no account; Claude sees what a tool returns for a question you asked, under your own Claude plan. This version never changes a file.

Plan: https://claude.ai/artifact/SXM6msC9wNpEdPDroWoE53

## Build

```
npm ci
node scripts/build-claude-extension.mjs   # → dist-claude/stello.mcpb
```

## Install

1. Open the Claude desktop app, then Settings › Extensions.
2. Drag `stello.mcpb` onto the page (or double-click the file), then choose Install.
3. When it asks for the Stello Library folder, pick `iCloud Drive/Stello Library`.

Why an extension and not a plugin (checked 2026-12-11): a plugin's local MCP server is ignored in Claude chat and loads only in Cowork and Claude Code ([platform support](https://claude.com/docs/plugins/platform-support)). Reading the folder needs a program on the computer, so chat needs the extension. A plugin with skills and this same server can come later.

## Try it by hand

```
STELLO_LIBRARY="$HOME/Library/Mobile Documents/com~apple~CloudDocs/Stello Library" node claude-extension/server/index.js
```

Then send MCP messages, one JSON object per line, on stdin.

## Files

- `manifest.json`: the extension's name, tools and the folder setting (MCPB manifest 0.3).
- `server/index.js`: the MCP server over stdin/stdout.
- `server/library.js`: reads the folder with the shared code in `src/lib/` and keeps it fresh by file date.
- `server/tools.js`: the tools.
- `server/guide.js`: what Claude is told about Stello when the extension starts.
- `STELLO.md`: a plain guide to the folder for any agent (also the base for the Skill route).
