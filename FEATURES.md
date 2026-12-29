# Features

This fork keeps Zen Browser's interface as it was in **1.21.9b** (July 2026), on a Firefox ESR 153
engine with security updates. **Short version:** you get Zen 1.21.9b's features, but not the Zen
features added after it. This comparison with upstream **Zen 1.28b** (released 23 December 2026)
was checked on 29 December 2026.

The lists below cover the main user-visible features and UI changes. They are not exhaustive.

## Included

- **Spaces (workspaces)** — separate sets of tabs, each with its own icon, colour and theme.
- **Essentials and pinned tabs** — keep key tabs always visible in the sidebar; essentials can be per-container.
- **Split View** — show up to four tabs side by side or in a grid.
- **Glance** — preview a link in a temporary overlay without leaving the current tab.
- **Compact mode** — hide the sidebar until you hover at the edge (off by default; enable it in Settings).
- **Zen Mods** — install and manage community mods that change the browser's look.
- **Boosts** — per-site CSS and colour adjustments, including a zap picker; on by default.
- **Folders** — group tabs in the sidebar, including nested folders.
- **Live Folders** — folders that update from GitHub issues/pull requests and RSS feeds.
- **Space Routing** — send links to a chosen Space.
- **Command bar** — keyboard actions such as new split, new folder, copy URL and open Settings.
- **Floating URL bar** — the address bar opens as a floating panel when you type (configurable).
- **Themes** — theme picker with per-Space colours and a gradient generator.
- **Vertical sidebar tabs** — the sidebar-based tab layout Zen is built around.

## Not included

These are user-visible features or UI changes that upstream Zen added after 1.21.9b. They are not
in this fork.

- **Drag the page's top area to move the window** — drag empty space at the top of a page with native snapping (1.21.11b).
- **Squircle UI redesign** — rounded "squircle" shapes and other visual changes across the browser chrome (1.22b).
- **New onboarding** — the welcome flow was rewritten (1.22b).
- **Sync Spaces, folders and tabs** — through a Mozilla account (1.22b; normal-tab sync added in 1.22.1b). The 1.21.9b source has a Spaces sync engine, but it is locked off in stable builds.
- **Reorder containers** — drag containers to reorder them in Settings (1.22b).
- **Share links** — share a Space, folder or split view with a link (1.22.1b).
- **More command bar actions** — Expand current view, New Space, Reopen Closed Tab, Duplicate Current Tab and Reset Pinned Tab (1.22.2b), plus Open Library (1.23.2b).
- **Library** — a window for history, media, downloads, spaces and more (1.23b; expanded in later releases).
- **Boosts Focus** — concentrate a Boost on a selected part of a site (1.23.4b).
- **Boosts sharing** — share, import and export Boosts (1.24b).
- **Import from Arc and Dia** — bring Spaces and profiles over from those browsers (1.24b).
- **Paste & Search** — hold Ctrl (Cmd on macOS) while hovering the new-tab button (1.24b).
- **Keyboard shortcuts in about:keyboard** — shortcuts moved to Firefox's about:keyboard page (1.24b).
- **Theme picker grain effects** — extra grain options on the theme dial (1.24.1b).
- **Redesigned About Zen window** (1.24.1b).
- **Zoom button hidden in single toolbar** — the zoom level is shown as a toast instead (1.24.3b).
- **Little Zen** — a small quick-lookup window opened by a global shortcut, and links from other apps can open in it (1.25b).
- **Zen's own settings window** — replaces Firefox's preferences page (1.25b).
- **Reworked Split View** — each pane gets its own toolbar and menu for moving, adding or separating panes (1.26b).
- **Lock Spaces** — hide a Space's tabs until you confirm it's you through your OS sign-in (1.26b; unlock uses Windows Hello/PIN or macOS Touch ID/password).
- **Developer Mode** — a toolbar for localhost pages with the full URL and Inspector, Console and Network shortcuts (1.26b).
- **Integrations** — hover previews for pinned tabs and Essentials, including Gmail, Google Calendar, Notion, Figma and GitHub pull request status (1.27b).
- **Site search** — type a site name in the address bar and press Tab to search it (1.27b).
- **Pin to Folder command** — pin the current tab into a folder from the command bar (1.27b).
- **Rename Tab shortcut** — a configurable keyboard shortcut for renaming tabs (1.27b).
- **Boosts JavaScript** — Boosts can run your own JavaScript as well as CSS (1.28b).

## Different in this fork

- **Built-in updates are disabled** — automatic application updates are locked off, and update notifications are off. New builds come from this repository's GitHub releases, or the Flatpak repository for Flatpak installs.
- **Crash reporter is not built** — crash reports cannot be created or sent upstream.
- **No Google Safe Browsing** — there is no Google API key and no phishing or malware warnings from Google's lists.
- **Linux x86_64 only** — releases are built for Linux x86_64; there are no Windows, macOS or ARM builds.
- **Backdrop effect patch under software rendering** — the backdrop/transparency patch skips Firefox's opaque-backdrop fallback when software rendering is in use, because the software renderer can crash on it. Visual transparency effects may differ on machines without GPU acceleration.

Sources: the 1.21.9b source tree in this repository, and upstream Zen's GitHub releases for 1.21.10b–1.28b.
