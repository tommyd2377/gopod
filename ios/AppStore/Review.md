# App Review handoff

## Review notes

GoPod is an RSS podcast player. No account or login is required. The app has no in-app purchases, subscriptions, or advertising SDK. Podcast publishers may include their own advertising in audio.

A fresh install opens with an empty library. The shows pictured in the App Store screenshots are fictional examples. To try GoPod, paste this public sample feed URL into the feed field and tap Add Feed.

https://raw.githubusercontent.com/tommyd2377/gopod/codex/iphone-app-store/ios/AppStore/demo/feed.xml

The app opens the GoPod Soundcheck show’s episode list after the feed is added. Tap Play on the Soundcheck episode. The feed contains a short original audio sample. You can seek and skip in the player, lock the iPhone, and use the Lock Screen controls to pause and resume playback. The show’s episode list remains available even if the sample’s publication date is older than 14 days.

To inspect other features, return to All Episodes to see Continue Listening after starting the sample, or use Export and Import under Backup to save or restore local library data. The Help menu at the top of the app links to Support and the Privacy Policy.

The feed and audio require an internet connection. GoPod uses its hosted feed service to retrieve and parse RSS feeds. Audio is streamed from the URL provided by the feed.

## Publisher-only checks

- The public feed, audio, artwork, support page, and privacy policy have returned HTTP 200 anonymously. The feed, audio, and artwork matched the local files. Keep the branch and assets available. Apple processed build 7. A fresh GoPod 1.0 version page showed build 7 attached in Prepare for Submission. The English (U.S.) listing fields, screenshots, and original review notes are saved. The first-launch clarification above can be saved with the publisher’s review contact.
- GoPod has no parental controls, age checks, in-app web browser, posting, social feed, chat, or location-sharing features. Listeners choose their own RSS feeds, which can include publisher sponsorships, explicit language, or other mature topics. Use those capabilities when reviewing the age-rating questions. The Soundcheck sample alone cannot establish how often listeners will encounter mature content. [Apple’s age-rating definitions](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/)
- The screenshots show fictional podcast examples created for the iPhone simulator. Their episode copy and cover art were made for GoPod using geometric shapes and system fonts. The Soundcheck review audio is also original. For the Content Rights declaration, assess the separate permission to stream and display material from third-party feeds. [App Review Guidelines 5.2.2–5.2.3](https://developer.apple.com/app-store/review/guidelines/)
- Build 7 uses Apple’s networking and media frameworks for encrypted connections. Its binary links system libraries and the app implements no separate cryptographic algorithm. For Apple’s encryption question, the corresponding choice is “None of the algorithms mentioned above.” The publisher confirms this answer in App Store Connect. [Apple’s export compliance reference](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/)
- The publisher will enter the private App Review contact, confirm content rights, finish the age rating, publish App Privacy, and choose pricing and storefronts. Hold submission until FilmPulse is available on the App Store.

## App Privacy

On December 10, 2026, the GoPod project showed a Hobby plan and no detected integrations. Vercel documents a one-hour runtime log window on that plan. Request details can include query parameters, status, and timing. Vercel log drains require a higher plan. The firewall separately processes source IPs and provides a breakdown by country. The one-hour window applies specifically to runtime logs. This assessment used project settings, source code, and provider documentation without inspecting visitor records. [Runtime logs](https://vercel.com/docs/logs/runtime) · [Drains](https://vercel.com/docs/drains) · [Firewall observability](https://vercel.com/docs/vercel-firewall/firewall-observability)

The publisher confirmed that GoPod uses this information only to deliver podcasts, troubleshoot problems, and protect the service. The unpublished App Store Connect draft and the signed build 7 archive both declare the six data types below for **App Functionality**, with **No** for tracking. Both use **Linked to the User** as the conservative answer because private feed URLs can identify individual subscribers and the service has no verified process for removing identifying details before logging. GoPod has no account system. [Apple App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/)

| App Store data type | What the feed service handles |
| --- | --- |
| Other User Content | The RSS URL a listener enters, which can include a personal subscription token. |
| Search History | Words entered when searching a show’s archive. |
| Product Interaction | Requests identify shows and sometimes individual episodes. Listening position stays on the device. |
| Performance Data | Request and function timing. |
| Other Diagnostic Data | Request failures, status codes, and network information used to troubleshoot or secure the service. |
| Coarse Location | Approximate geography derived from the source IP, used by the hosting provider for security. |
