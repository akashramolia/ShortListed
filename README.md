# ShortListed mobile app (Flutter)

Android and iOS shopping app for **The Short Listed** WooCommerce store
(`https://akshay.aristo.org.in`).

## What it does

| Tab | Features |
| --- | --- |
| Home | Banner carousel (or brand hero), welcome-offer strip with copy-code, category circles, Bestsellers (featured), New arrivals, On sale |
| Shop | Search, category chips, sort (newest, popular, price, rating), endless scroll |
| Product | Image gallery with zoom, sale badge, variant chips (size/colour), quantity, Add to bag / Buy now, reviews, related products |
| Shortlist | Heart any product to save it, pick or create a category (Wedding, Gifts...), see saved items by category, move, rename, delete (stored on the phone, separate from the website's wishlist) |
| Bag | Bag-rewards progress bar (free shipping / % off / free gift), qty +/-, remove, coupons, one-tap welcome coupon, totals |
| Checkout | Indian address form with state list and PIN validation, live shipping rates, payment methods for that address (COD is hidden for UP and Bihar by the store), order note |
| Payment | Online payment opens the store's own payment page (e.g. Razorpay) in-app and returns to a Thank-you screen |
| Account | Sign in / create account, My Orders with status and Pay now for unpaid orders, sign out |

## How it talks to the store

* **WooCommerce Store API** (`/wp-json/wc/store/v1`, built into WooCommerce):
  products, categories, bag, coupons, shipping and checkout. It needs **no
  consumer key/secret**, so no admin credentials are shipped inside the app,
  and every store rule (COD by state, bag rewards, FANCYLA10, stock) runs on
  the server exactly as on the website.
* **ShortListed App API plugin** (`/wp-json/sl-app/v1`, in
  `shortlisted-app-api.zip`): sign-in, registration, order history, secure
  pay links and app settings (banners, rewards tiers, welcome coupon, COD
  states). Sign-in uses WordPress Application Passwords; signing out revokes
  the app's password. Login is rate-limited (8 tries / 15 min per IP).
* **Reviews** (App API plugin 1.1.0 or later): only signed-in customers whose
  order for that product is Processing or Completed can review it, once per
  product. Each review waits under **Products > Reviews** in WP Admin and only
  its author sees it until you approve it. With an older plugin the app shows
  approved reviews and hides the review form.

## Store setup (one time)

1. Upload and activate `shortlisted-app-api.zip` in **Plugins > Add New > Upload**.
2. Make sure the site is on HTTPS (Application Passwords need it).
3. To allow sign-up from the app, tick **WooCommerce > Settings > Accounts &
   Privacy > Allow customers to create an account on the "My account" page**.
4. Optional: **WooCommerce > Settings > General > Mobile app** to add home
   banners, one per line: `image URL | title | subtitle | category ID`.
5. Online payments appear in the app automatically once a gateway such as
   Razorpay is enabled in WooCommerce.

## Build and run

Requires Flutter 3.38+ (built and tested with 3.50.3) and Android Studio
(for Android) or Xcode on a Mac (for iOS).

```bash
flutter pub get
flutter run                       # on a connected phone or emulator
flutter build apk --release       # Android APK  -> build/app/outputs/flutter-apk/
flutter build appbundle --release # Play Store  -> build/app/outputs/bundle/release/
flutter build ipa                 # App Store (on a Mac)
```

Point the app at a staging copy without editing code:
`flutter run --dart-define=STORE_URL=https://staging.example.com`

Before publishing:

* Android: create an upload keystore and add signing to
  `android/app/build.gradle.kts` (see flutter.dev/deployment/android).
  Package name: `com.theshortlisted.app`.
* iOS: set your Team in Xcode. Bundle ID: `com.theshortlisted.app`.
* Replace the default launcher icon (e.g. with the `flutter_launcher_icons` package).

## Automatic builds (GitHub Actions)

`.github/workflows/android-build.yml` builds a release **APK** and **App
Bundle (.aab)** on every push to `main`, on pull requests, on `v*` tags and
on demand (**Actions > Android build > Run workflow**, with an optional store
URL). Each run runs `flutter analyze` and `flutter test` first, then uploads
two downloadable artifacts: `shortlisted-apk` and `shortlisted-aab`.
The build number is the run number, so every upload to Play is higher than the last.

Pushing a tag such as `v1.0.1` also creates a GitHub Release with both files
attached and uses `1.0.1` as the version name.

### Signing for Google Play

Without secrets the builds are signed with the debug key (fine to install and
test, but Google Play rejects them). To sign properly:

1. Create an upload keystore once and keep it safe (losing it means you need
   Play support to reset the upload key):
   ```bash
   keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA \
     -keysize 2048 -validity 10000 -alias upload
   ```
2. In GitHub, go to **Settings > Secrets and variables > Actions** and add:

   | Secret | Value |
   | --- | --- |
   | `ANDROID_KEYSTORE_BASE64` | output of `base64 -w0 upload-keystore.jks` (macOS: `base64 -i upload-keystore.jks`) |
   | `ANDROID_KEYSTORE_PASSWORD` | the keystore password |
   | `ANDROID_KEY_ALIAS` | `upload` (or the alias you chose) |
   | `ANDROID_KEY_PASSWORD` | the key password |

For local release builds, create `android/key.properties` (never commit it):

```properties
storeFile=/full/path/to/upload-keystore.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

## Code map

```
lib/
  config.dart            store URL and name
  theme.dart             brand colours and fonts
  models.dart            Store API models (prices are in paise)
  api/api.dart           HTTP client: Store API + sl-app plugin
  state/app_state.dart   bag, sign-in, shortlist, store settings
  widgets/common.dart    product card, price, rewards bar, helpers
  widgets/shortlist_sheets.dart  save to category, new/rename/delete category
  widgets/reviews_section.dart   review list and review form
  screens/               home, shop, product, shortlist, bag, checkout, payment, account
test/app_test.dart       price parsing, rupee formatting, app start, shortlist categories, reviews
```

## WordPress plugin

The companion plugin source is in `wordpress-plugin/shortlisted-app-api/`.
To install it, zip that folder and upload it in **Plugins > Add New > Upload**.
