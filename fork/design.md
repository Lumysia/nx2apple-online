# Online screens: design principles

Every online screen on the Mac and iOS follows these principles. Check a UI change against them before it merges.

1. **Follow the platform and upstream.** Apple's [Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines) for macOS and iOS, and on the Mac upstream's [design tokens and components](../frontend/README.md#design-tokens-and-components). Use what they provide before styling anything by hand.
2. **Clear hierarchy.** Each screen has one primary action; everything else is secondary. See [Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons).
3. **Order by frequency of use.** The most common actions come first, rarer ones and manual entry last. See [Layout](https://developer.apple.com/design/human-interface-guidelines/layout).
4. **Consistency.** Controls of the same rank look alike: same style, same size, and if one has an icon, its peers do too. Paired actions share the row equally. See [Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons) and [Layout](https://developer.apple.com/design/human-interface-guidelines/layout).
5. **Destructive actions look destructive** and ask for confirmation when something is lost. See [Alerts](https://developer.apple.com/design/human-interface-guidelines/alerts) and [Color](https://developer.apple.com/design/human-interface-guidelines/color).
6. **Text always fits.** At every text size and in every language it wraps or the layout reflows; it is never truncated. See [Typography](https://developer.apple.com/design/human-interface-guidelines/typography).
7. **Same content on every platform.** The Mac and iOS show the same items in the same order, taken from one shared definition, and each draws them with its native controls.

Livia looks at the screens after the install. Don't add UI test suites or snapshots: she tests by hand.
