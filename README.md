<p align="center">
  <img src="docs/icon.png" alt="Atlas" width="96" />
</p>

<h1 align="center">Atlas</h1>

<p align="center">A native SwiftUI browser for iOS 26+ built on WebKit.</p>

<p align="center">
  <img src="docs/browsing.png" alt="Atlas browsing view" width="30%" />
  &nbsp;
  <img src="docs/tabs.png" alt="Atlas tab overview" width="30%" />
  &nbsp;
  <img src="docs/summary.png" alt="Atlas Dynamic Island summary" width="30%" />
</p>

## Features

- **Tabs & Browsing:** Grid, Stack, and List tab overviews, pinned tabs, tab search, bookmarks, history, and customizable search engines (Google, Kagi, DuckDuckGo, Perplexity).
- **On-Device AI Summaries:** Local Apple Intelligence summaries (with extractive fallback) and Dynamic Island follow-up chat.
- **Privacy:** Built-in ad, tracker, and cookie pop-up blocking, per-site preferences, and Face ID-locked private tabs.
- **Reader Mode & Downloads:** Distraction-free reading themes and a download manager with Quick Look previews.
- **Built-in DevTools:** Element-to-prompt picker, permanent element hiding, per-site custom CSS, console logs, and localhost pairing.

## Requirements

- iOS 26.0+
- Xcode 27.3+ (Swift 6)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## Build

```sh
xcodegen generate --spec project.yml
open Atlas.xcodeproj
```

Select the **Atlas** scheme, set your signing team and bundle identifier for physical devices, and run.

To run the offline summary checks on macOS 26+:

```sh
bash scripts/check-summaries.sh
```

## Credits

Uses [IconKit](Packages/IconKit/LICENSE) (MIT) for rendering `.icon` assets with Metal.
