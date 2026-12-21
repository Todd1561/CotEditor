# CotEditor

> [!NOTE]
> ## About this fork
>
> This is a personal fork of [CotEditor](https://github.com/coteditor/CotEditor) with a few extra features. It is not affiliated with or endorsed by the original project, and everything below this note is the original project's README.
>
> __All of the changes in this fork were 100% vibe-coded__ with an AI coding assistant (Claude Code). No line of it was written by hand, and it has had only light manual testing, so use it at your own risk.
>
> ### What's different from the original
>
> - __Full file path in the title bar.__ The window title shows the full path of the current document, and hovering over a tab shows its full path as a tooltip.
> - __Format Document__ (Edit menu). Beautifies the selection, or the whole document, following the document's indent settings. Supports JavaScript/JSON, CSS, HTML and XML/SVG/`.config` (via [js-beautify](https://github.com/beautifier/js-beautify)) and YAML (via [Prettier](https://github.com/prettier/prettier)).
> - __`.config` files open as XML.__
> - __Follow File__ (Format menu). A read-only `tail -f` style mode that shows new content live as another process appends to the file, and keeps the view scrolled to the end.
> - __Markdown Preview__ (View > Inspector). A live preview of Markdown documents in the inspector panel (via [markdown-it](https://github.com/markdown-it/markdown-it)). Images and raw HTML are not rendered.
> - __Compare__ (File > Compare). Opens a read-only tab that shows two texts side by side with the added, removed and changed lines highlighted. The current document can be compared with a file you pick, another open document, or its own saved version.
>
> ### Things to know
>
> - The formatters and the Markdown renderer are bundled JavaScript libraries that run locally inside the app; nothing is sent anywhere.
> - The Markdown preview uses a web view, which requires the app's outgoing-network sandbox entitlement. The preview page itself blocks all network loads.
> - The new menu items are in English only.
> - This fork is not available on the Mac App Store. Build it from source as described in [How to Build](#how-to-build) (the ad-hoc signing route).

CotEditor is a lightweight plain text editor designed for macOS. The project aims to provide a general plain text editor for everyone with an intuitive macOS-native user interface.

- __Requirement__: macOS Tahoe 26 or later
- __Website__: <https://coteditor.com>
- __Mac App Store__: <https://apps.apple.com/app/coteditor/id1024640650>
- __Languages__: 
    English,
    Simplified Chinese,
    Traditional Chinese,
    Chinese (Hong Kong),
    Czech,
    Dutch,
    English (UK),
    French,
    German,
    Hindi,
    Hungarian,
    Italian,
    Japanese,
    Korean,
    Polish,
    Portuguese,
    Russian,
    Spanish,
    Turkish,
    and Ukrainian

![screenshot](screenshot@2x.png)



## Design Philosophy

CotEditor is built with a clear focus on being a truly __macOS-native__ text editor.
Its design emphasizes the following principles:

- __Behave as a first-class macOS application.__
  CotEditor adopts system-native UI components, conventions, and behaviors so that it feels instantly familiar to macOS users. Rather than asserting its own personality, CotEditor aims to blend naturally into the macOS experience as one of its native apps. Features that deviate from standard macOS behavior may be rejected, even if they’re common in other editors.

- __Be accessible and comfortable for both beginners and advanced users.__
  CotEditor aims to stay simple enough for casual use while providing the precision and control expected by experienced editors and developers.

- __Less is more.__
  CotEditor avoids unnecessary complexity, as minor options accumulate and ultimately place unnecessary decision-making burdens on users.

- __Handle a wide range of plain text formats accurately.__
  From everyday notes to niche or legacy formats, CotEditor prioritizes correct text handling, encoding support, and predictable editing behavior.

- __Respect a diverse user base through localization and accessibility.__
  Whenever possible, CotEditor integrates macOS features for localization, accessibility, and user customization to serve a global audience.

These principles guide the project’s long-term direction and day-to-day development decisions,
and they also help determine which feature requests align with CotEditor’s macOS-native identity.



## Supported macOS Versions

CotEditor supports the latest two major macOS releases.

This policy has been in place for many years and is not evaluated on a per-release basis. It allows the project to adopt new macOS technologies in a timely manner while maintaining the quality and stability of supported releases. Supporting more macOS versions would significantly increase the testing and maintenance burden, making it harder to deliver both new features and reliable updates.

If you're using an older macOS release that is no longer supported by the current version of CotEditor, please use the latest compatible version available from the [Archives](https://coteditor.com/archives). It is also the most stable version for your system, as it includes the final updates and fixes for that macOS release.



## Source Code

CotEditor is a purely macOS native application written in Swift. It adheres to Cocoa's document-based application architecture and respects the power of `NSTextView` and related text system APIs.


### Development Environment

- macOS 27
- Xcode 27.2
- Sandbox and hardened runtime enabled



## Contribution

CotEditor has its own contributing guidelines. Please read [CONTRIBUTING.md](CONTRIBUTING.md) before creating an issue or submitting a pull request.



## How to Build

### Build for ad‑hoc usage

For those people who just want to build and play with CotEditor locally.

1. Open `CotEditor.xcodeproj` in Xcode.
1. Switch to ad-hoc build mode:
    1. Open `Configurations/CodeSigning.xcconfig`.
    1. Uncomment `#include "CodeSigning-AdHoc.xcconfig"`.
1. Build the “CotEditor” scheme.


### Build for distribution

1. Open `CotEditor.xcodeproj` in Xcode.
1. Build the “CotEditor” scheme.



## License

© 2005-2009 nakamuxu,
© 2011, 2014 usami-k,
© 2013-2026 1024jp.

The source code is licensed under the terms of the __Apache License, Version 2.0__. Image resources are licensed under the [__Creative Commons Attribution-NonCommercial-NoDerivatives 4.0 International License__](https://creativecommons.org/licenses/by-nc-nd/4.0/). See [LICENSE](LICENSE) for details.
