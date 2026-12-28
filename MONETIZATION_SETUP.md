# DataWatchNG monetization setup

## Current safety defaults

Advertising and purchases are **off by default**. The APK only requests ads after all AdMob IDs are supplied, the build variable `DATAWATCH_ENABLE_ADS` is set to `true`, and Google UMP consent permits ad requests. The Remove Ads option is usable only when a Play product ID and HTTPS receipt-verification service are configured. Sponsored campaigns are shown only from an HTTPS feed and only when the campaign is marked `active: true`.

## GitHub Actions configuration

In the repository, open **Settings → Secrets and variables → Actions**.

Create these repository secrets:

- `ADMOB_APP_ID`
- `ADMOB_BANNER_ID`
- `ADMOB_INTERSTITIAL_ID`
- `ADMOB_REWARDED_ID`
- `SPONSOR_FEED_URL` (HTTPS JSON feed)
- `REMOVE_ADS_PRODUCT_ID` (one-time non-consumable Google Play product ID)
- `PURCHASE_VERIFY_URL` (HTTPS endpoint that verifies Google Play purchase tokens)

Create the repository variable `DATAWATCH_ENABLE_ADS` and leave it `false` until the AdMob app, ad units, privacy messages and test devices have been configured. Change it to `true` only after completing the checks below. Missing secrets do not enable ads.

## AdMob and privacy

Create the Android app in AdMob using package name `com.datawatch.ng`, then create banner, interstitial and rewarded ad units. Add a privacy message in AdMob **Privacy & messaging**. Use test ad units and test devices during development; never click live ads while testing. The app uses the Google UMP consent flow and checks `canRequestAds()` before requesting ads. The Android manifest falls back to Google's official sample test app ID when the production app ID secret is absent; this fallback is not a production publisher configuration.

## Remove Ads purchase verification

Create a one-time non-consumable product in Google Play Console and use its exact product ID for `REMOVE_ADS_PRODUCT_ID`. The HTTPS verification service must validate the supplied purchase token against the Google Play Developer API, check package `com.datawatch.ng`, product ID, purchase state and acknowledgement/consumption rules, and return JSON `{"valid": true}` only for a valid purchase. It must reject replayed, refunded, revoked or mismatched purchases. Do not make the client trust a purchase callback without server verification.

## Sponsored business feed format

Host a public HTTPS JSON endpoint. It returns an array of campaigns such as:

```json
[
  {
    "active": true,
    "businessName": "Example Business",
    "headline": "Example sponsored message",
    "description": "Short approved campaign description",
    "imageUrl": "https://example.com/campaign-image.jpg",
    "destinationUrl": "https://example.com"
  }
]
```

Only approved campaigns should be marked active. Keep campaign start/end scheduling, advertiser identity checks, creative review, payment records and takedown controls in the feed-management system. The app displays up to three active campaigns and labels them Sponsored.

## Business advertising packages

The app includes an enquiry entry point for ELoCAM. Package prices, duration, impressions, targeting, payment method and business onboarding are intentionally not invented in code. These need to be confirmed by ELoCAM before paid campaigns are sold or advertised as available.

## Release requirements

The current CI workflow creates a build artifact for validation; it does not publish a Play Store release. The Android Gradle configuration still uses the debug signing key. Before a public release, configure a protected release keystore and signing secrets, verify the production AdMob IDs and Play product, deploy and test the receipt-verification service and sponsor feed, complete UMP/privacy-policy configuration, and run a signed release build. Do not distribute an APK built with sample/test ad IDs as a production monetized release.
