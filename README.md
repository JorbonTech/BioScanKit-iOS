# BioScanKit iOS

Native SwiftUI components shared by the BioScan app family, distributed through CocoaPods.

## Modules

- `BioScanDesign`: adaptive themes, colors, and navigation styles.
- `BioScanSettings`: settings screens, rows, membership UI, and recommended apps.
- `BioScanCapture`: camera composition, crop editing, image processing, and recognition flows.
- `BioScanPaywall`: paywall UI, billing abstractions, credit ledger, and purchase recovery.
- `BioScanCloudSync`: cloud-favorite snapshots and synchronization.
- `BioScanAnalytics`: shared event names, purchase correlation, and PostHog error tracking; see [event conventions](ANALYTICS.md).
- `BioScanKit`: aggregate product containing all modules.

Host apps own recognition engines, navigation, analytics, credentials, product identifiers, persistence, and branded assets.

## CocoaPods integration

```ruby
bioscan_source = { :git => 'https://github.com/JorbonTech/BioScanKit-iOS.git', :tag => '0.1.15' }
pod 'BioScanDesign', **bioscan_source
pod 'BioScanCloudSync', **bioscan_source
pod 'BioScanSettings', **bioscan_source
pod 'BioScanCapture', **bioscan_source
pod 'BioScanPaywall', **bioscan_source
pod 'BioScanAnalytics', **bioscan_source
```

Declare only the modules needed by the host app, then run `pod install` and open the generated workspace.

Shared recommendation data and icons live in `Shared/`. The `Scripts/copy_app_recommendations.sh` helper copies them into an app bundle during an Xcode build.

## Validation

```sh
pod spec lint BioScanDesign.podspec --allow-warnings
```
