# InvestIQ Firebase Setup

This project uses Firebase Authentication and Cloud Firestore for:

- investor authentication
- company registration and approval
- admin role-based access
- stock publishing with server timestamps

## 1. Create The Firebase Project

1. Open the Firebase Console.
2. Create a project named `InvestIQ`.
3. Add an Android app with package name `com.example.investiq`.
4. Download the Android config file and place it at `android/app/google-services.json`.

This repository already expects the Android package name `com.example.investiq`.

## 2. Enable Email/Password Authentication

1. Open `Authentication`.
2. Open `Sign-in method`.
3. Enable `Email/Password`.

## 3. Connect Flutter To Firebase

Install the required packages if they are not already present:

```bash
flutter pub add firebase_core firebase_auth cloud_firestore intl
```

For Android-only development, `Firebase.initializeApp()` is enough when `android/app/google-services.json` is present.

If you also plan to support iOS, macOS, web, or Windows, run FlutterFire CLI:

```bash
dart pub global activate flutterfire_cli
flutterfire configure
```

Then update initialization to use `DefaultFirebaseOptions.currentPlatform`.

## 4. Initialize Firebase In Flutter

`lib/main.dart` now calls:

```dart
await FirebaseService.instance.initialize();
```

That method:

- initializes Firebase
- bootstraps the default admin account for demo/dev use
- prepares Authentication and Firestore before the app starts

## 5. Firestore Collections

### `accounts`

Document ID: Firebase `uid`

Fields:

- `name`
- `email`
- `role` (`user | company | admin`)
- `created_at`

### `companies`

Document ID: company id

In this implementation, the company document id is the same as the company user's Firebase `uid`.

Fields:

- `uid`
- `company_name`
- `description`
- `industry`
- `website`
- `location`
- `contact_number`
- `status` (`pending | approved | rejected`)
- `created_at`
- `approved_at`
- `stocks_published_at`

### `stocks`

Document ID: auto-generated stock id

Fields:

- `company_id`
- `stock_symbol`
- `initial_price`
- `description`
- `created_at`

## 6. Default Admin Account

Development admin credentials:

- `admin@investiq.com`
- `Admin@123`

The app bootstraps this account on startup when no user is signed in. For production, replace this client-side bootstrap with a Firebase Admin SDK script or create the account manually in Firebase Authentication.

## 7. Deploy Rules And Indexes

This repository includes:

- `firestore.rules`
- `firestore.indexes.json`
- `firebase.json`

Deploy them with:

```bash
firebase deploy --only firestore:rules,firestore:indexes
```

## 8. Notes

- All account, company, approval, and stock timestamps are written with `FieldValue.serverTimestamp()`.
- The admin panel reads pending company requests from `companies` where `status == "pending"`.
- Approving a company sets `approved_at = FieldValue.serverTimestamp()`.
- Publishing a stock creates a `stocks` record and updates `companies/{company_id}.stocks_published_at`.
