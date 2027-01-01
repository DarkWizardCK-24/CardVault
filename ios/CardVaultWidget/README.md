# iOS home-screen widget

The Android widget works out of the box. On iOS a widget is a separate app extension, and
adding one needs Xcode on a Mac plus an App Group on a paid Apple developer team. The
Runner target does **not** depend on it, so the app builds and runs without it — the
"Home widget" switch simply has nothing to show until the extension exists.

One-time setup (about 5 minutes):

1. Open `ios/Runner.xcworkspace` in Xcode.
2. **File › New › Target… › Widget Extension**. Product name `CardVaultWidget`,
   uncheck "Include Live Activity" and "Include Configuration App Intent". Activate the scheme when asked.
3. Delete the Swift files Xcode generated in the new `CardVaultWidget` group and add
   `ios/CardVaultWidget/CardVaultWidget.swift` from this folder to the **CardVaultWidget** target.
4. Set the extension's **Minimum Deployments** to iOS 15.0 (same as Runner).
5. Select the **Runner** target › Signing & Capabilities › **+ Capability › App Groups** and add
   `group.com.cardvaultt.app`. Do the same for the **CardVaultWidget** target.
6. Build and run. In CardVault turn on **More › Home widget**, then long-press the home screen
   › **+** › CardVault.

The group id must match `HomeWidgetSync.iOSAppGroup` and the widget kind must match
`HomeWidgetSync.iOSKind` (`lib/core/services/home_widget_sync.dart`).
