# Answers to the stores' privacy questions

These follow from what the code does. Check them again when the app sends or saves anything new.

## App Store: app privacy

**Do you or your third-party partners collect data from this app?** Yes, because of the feedback form.

| Data type | Linked to the user | Used for tracking | Purpose |
| --- | --- | --- | --- |
| User Content: Customer Support | No | No | App Functionality |

This covers the message, its kind, the languages, and the versions of the app and the system. It is sent only when someone fills in the form and presses Send. It comes without a name, an email address or an identifier. Seep Labs deletes it at the latest 12 months after receiving it. `ios/Runner/PrivacyInfo.xcprivacy` says the same.

Not collected:

- Sound, text and translations are processed on the phone. They are sent only if the user puts them into a feedback message.
- The app contains no analytics, advertising or crash reporting.
- Model downloads are plain file requests to GitHub and to Mozilla's storage on Google Cloud, without an identifier. These servers see the IP address, as with any download. Seep Labs gets nothing from them, and does not control how long they keep their logs.

Whoever submits the app confirms these answers.

**Tracking**: No.

## App Store: encryption

The app has no encryption of its own design. It downloads models and sends feedback over HTTPS, and checks files with SHA-256. HTTPS comes from BoringSSL, which is part of Flutter, and not from Apple's system.

Apple asks for a French encryption declaration when an app uses standard encryption that is not part of Apple's system and is offered in France. This is a legal answer for the publisher, so `ITSAppUsesNonExemptEncryption` is not set, and App Store Connect asks for each build.

## Google Play: data safety

**Does your app collect or share any of the required user data types?** Yes, because of the feedback form.

- Collected: App activity, "Other user-generated content". It is optional, not processed only in passing, and used for App functionality.
- Shared: No. Cloudflare passes the message on for Seep Labs as a service provider, which Google does not count as sharing.
- Google does not count data that is processed only on the phone as collected.
- Is all collected data encrypted in transit? Yes, over HTTPS.
- Can users ask for deletion? Yes, by email. They quote their message, because nothing shows who sent it. Without a request, messages are deleted at the latest after 12 months.

**Microphone permission**: needed for the app's main function, live translation of speech. Used only while the app is visible.
