# Hearth for iPhone, iPad and Mac

A native SwiftUI client for the Hearth server. It's one multiplatform target that runs on iOS/iPadOS 26+ and macOS 26+.

## Running it

1. Open `apple/Hearth.xcodeproj` in Xcode.
2. Choose your team under **Signing & Capabilities** if you want to run on a real device. The Mac build signs to run locally without one.
3. Run it, then enter the address you use for Hearth in the browser (for example `nas.tailnet.ts.net:3000`).

The app talks to the server's JSON API under `/api`. Plain HTTP is allowed (see `Hearth-Info.plist`) because the server is self-hosted and usually reached over Tailscale or the LAN.

## What's there

- A sidebar with All Recipes, Favourites, Want to Cook, Cooking Now, Playlists and Tags. It collapses to a stack on iPhone.
- Search, sort and paging for recipe lists.
- Recipe detail with images, times, tags, ingredients, method, notes and source link.
- Favourite / Want to Cook toggles and adding recipes to playlists.
- Cook mode: tap to strike items through, with progress synced to the server, and the screen kept awake on iOS. On the Mac it opens in its own window.
- Timers: durations in a step ("simmer 20 minutes") become one-tap timer chips, as on the web, plus the shared quick timers and custom timers. Each running timer schedules a local notification, so it alerts even when Hearth is in the background. Timers live on the device, as they do in the browser.
- Editing: edit every field, tags (with suggestions from your library), and images (added from Photos, saved straight away). New recipes are created with ⌘N or the + button, and recipes can be deleted. Saves are version-checked, so two people editing at once can't silently overwrite each other.
- Playlists: create, rename, delete, reorder and remove.

## Not yet

Ingredient scaling, image reordering, Claude tag suggestions and clean-up, and imports. Those are still web-only.
