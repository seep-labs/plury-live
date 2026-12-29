# Answers to the stores' privacy questions

These follow from what the code does. Check them again when the app sends or saves anything new.

## App Store: app privacy

**Do you or your third-party partners collect data from this app?** No. The label is then "Data Not Collected".

Apple counts data as collected when it leaves the phone and the developer or a partner can use it for longer than it takes to answer the request. Why the answer is No:

- Sound, text and translations are processed on the phone and never sent.
- The app contains no analytics, advertising or crash reporting.
- Model downloads are plain file requests to GitHub and to Mozilla's storage on Google Cloud, without an identifier. These servers see the IP address, as with any download. Seep Labs gets nothing from them.

Whoever submits the app confirms this answer. The open point is the last one: Seep Labs does not control how long those servers keep their logs.

**Tracking**: No.

## App Store: encryption

The app has no encryption of its own design. It downloads over HTTPS and checks files with SHA-256. HTTPS comes from BoringSSL, which is part of Flutter, and not from Apple's system.

Apple asks for a French encryption declaration when an app uses standard encryption that is not part of Apple's system and is offered in France. This is a legal answer for the publisher, so `ITSAppUsesNonExemptEncryption` is not set, and App Store Connect asks for each build.

## Google Play: data safety

**Does your app collect or share any of the required user data types?** No.

- Google does not count data that is processed only on the phone as collected.
- Is data encrypted in transit? The app sends no user data. Its downloads use HTTPS.
- Can users ask for deletion? There is nothing on a server to delete. Uninstalling the app removes what is on the phone.

**Microphone permission**: needed for the app's main function, live translation of speech. Used only while the app is visible.
