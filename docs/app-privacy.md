# App Store Connect: App Privacy answers

Draft for the owner (S12 T086). App Store Connect → your app → **App Privacy** → **Get Started**.
The answers follow `docs/privacy.md` and spec §9. Apple counts data as "collected" when it leaves
the device and is kept longer than needed to answer the request.

## Data types

**Do you or your third-party partners collect data from this app?** → **Yes**, for two types:

| Data type | Why it counts | Use | Linked to the user? | Tracking? |
|---|---|---|---|---|
| **Identifiers → Device ID** | Firebase Cloud Messaging (Google) gives the device a notification ID and keeps its city topics | **App Functionality** | **No** | **No** |
| **Usage Data → Product Interaction** | The optional day-7 / day-30 check-in answers are counted on our server | **Analytics** | **No** | **No** |

Everything else is **not collected**:

- **Names, photos, phone numbers, cities, waking hours**: stay on the device.
- **Place-file requests** (`data.askyaway.app/v1/places/<city>.json`): only a city number, used
  to answer the request; no profile is kept.
- **Purchases**: handled by Apple; the app receives no payment details.
- **Crash reports**: Apple's own crash reporting does not need to be declared.
- **Support mail**: sent from the user's own mail app, optional and infrequent, so it falls under
  Apple's optional-disclosure exception. (Declaring **Contact Info → Email Address**,
  **App Functionality**, not linked, is also acceptable if you prefer to be complete.)

## Result

The product page then shows **Data Not Linked to You: Identifiers, Usage Data**, and **no**
"Data Used to Track You". "Data Not Collected" (the spec's aim) is not possible as long as the
app uses FCM and the check-in.

## Privacy Policy URL

`https://askyaway.app/privacy` (App Information → Privacy Policy URL), once the site is live.
