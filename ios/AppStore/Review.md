# App Review handoff

## Review notes

GoPod is an RSS podcast player. No account or login is required. The app has no in-app purchases, subscriptions, or advertising SDK. Podcast publishers may include their own advertising in audio.

A fresh install opens with an empty library. The shows pictured in the App Store screenshots are fictional examples. To try GoPod, paste this public sample feed URL into the feed field and tap Add Feed.

https://raw.githubusercontent.com/tommyd2377/gopod/codex/iphone-app-store/ios/AppStore/demo/feed.xml

The app opens the GoPod Soundcheck show’s episode list after the feed is added. Tap Play on the Soundcheck episode. The feed contains a short original audio sample. You can seek and skip in the player, lock the iPhone, and use the Lock Screen controls to pause and resume playback. The show’s episode list remains available even if the sample’s publication date is older than 14 days.

To inspect other features, return to All Episodes to see Continue Listening after starting the sample, or use Export and Import under Backup to save or restore local library data. The Help menu at the top of the app links to Support and the Privacy Policy.

The feed and audio require an internet connection. GoPod uses its hosted feed service to retrieve and parse RSS feeds. Audio is streamed from the URL provided by the feed.

## Publisher-only checks

- The public feed, audio, artwork, support page, and privacy policy have returned HTTP 200 anonymously. The feed, audio, and artwork matched the local files. Keep the branch and assets available. Apple processed build 7. A fresh GoPod 1.0 version page showed build 7 attached in Prepare for Submission. The English (U.S.) listing fields, screenshots, and original review notes are saved. The first-launch clarification above and all four private App Review contact fields were saved.
- Apple calculated 13+ in 172 countries and regions, 16+ in Vietnam and Brazil, and 12+ in South Korea. Systems earlier than version 26 show a global 12+ rating with regional exceptions. The saved questionnaire uses the calculated rating. GoPod is a general-purpose RSS player. For listener-selected episodes, the questionnaire marks language, horror, substance references, health guidance, suggestive or sexual themes, non-graphic violence, and weapons as Infrequent. These frequencies are editorial estimates. Wellness topics and advertising are marked Yes because shows can include health guidance and sponsorships. Graphic sexual or sadistic violence, gambling, contests, and loot boxes are marked None or No. GoPod has no messaging, social or publishing tools, or general browser. [Apple’s age-rating definitions](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/)
- The screenshots show fictional podcast examples created for the iPhone simulator. Their episode copy and cover art were made for GoPod using geometric shapes and system fonts. The Soundcheck review audio is also original. The publisher saved Yes for the Content Rights declaration; permission to stream and display material from third-party feeds remains a separate consideration. [App Review Guidelines 5.2.2–5.2.3](https://developer.apple.com/app-store/review/guidelines/)
- The publisher saved “None of the algorithms mentioned above” for build 7’s export compliance. GoPod uses the encryption in Apple’s networking and media frameworks. TestFlight then showed build 7 as Ready to Submit. The App Store version is still in Prepare for Submission. [Apple’s export compliance reference](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/)
- Free pricing is saved, and the availability summary shows 175 Available. The publisher attempted Add for Review validation for version 1.0, build 7; this stages a draft only. Apple blocked it on two unanswered China mainland App Compliance declarations: Security Assessment and AI Generated or Synthetic Content. GoPod plays user-added RSS feeds and has no in-app AI generation or messaging. The publisher must determine the applicability of Security Assessment. No version has been submitted or shipped. Hold submission until FilmPulse is available on the App Store.

## App Privacy

On December 10, 2026, the GoPod project showed a Hobby plan and no detected integrations. Vercel documents a one-hour runtime log window on that plan. Request details can include query parameters, status, and timing. Vercel log drains require a higher plan. The firewall separately processes source IPs and provides a breakdown by country. The one-hour window applies specifically to runtime logs. This assessment used project settings, source code, and provider documentation without inspecting visitor records. [Runtime logs](https://vercel.com/docs/logs/runtime) · [Drains](https://vercel.com/docs/drains) · [Firewall observability](https://vercel.com/docs/vercel-firewall/firewall-observability)

The publisher confirmed that GoPod uses this information only to deliver podcasts, troubleshoot problems, and protect the service. The published App Store Connect privacy details and the signed build 7 archive both declare the six data types below for **App Functionality**, with **No** for tracking. Both use **Linked to the User** as the conservative answer because private feed URLs can identify individual subscribers and the service has no verified process for removing identifying details before logging. GoPod has no account system. [Apple App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/)

| App Store data type | What the feed service handles |
| --- | --- |
| Other User Content | The RSS URL a listener enters, which can include a personal subscription token. |
| Search History | Words entered when searching a show’s archive. |
| Product Interaction | Requests identify shows and sometimes individual episodes. Listening position stays on the device. |
| Performance Data | Request and function timing. |
| Other Diagnostic Data | Request failures, status codes, and network information used to troubleshoot or secure the service. |
| Coarse Location | Approximate geography derived from the source IP, used by the hosting provider for security. |
