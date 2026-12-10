# App Review handoff

## Review notes

GoPod is an RSS podcast player. No account or login is required. The app has no in-app purchases, subscriptions, or advertising SDK. Podcast publishers may include their own advertising in audio.

To try the app, paste this public sample feed URL into the feed field and tap Add Feed.

https://raw.githubusercontent.com/tommyd2377/gopod/codex/iphone-app-store/ios/AppStore/demo/feed.xml

The app opens the GoPod Soundcheck show’s episode list after the feed is added. Tap Play on the Soundcheck episode. The feed contains a short original audio sample. You can seek and skip in the player, lock the iPhone, and use the Lock Screen controls to pause and resume playback. The show’s episode list remains available even if the sample’s publication date is older than 14 days.

To inspect other features, return to All Episodes to see Continue Listening after starting the sample, or use Export and Import under Backup to save or restore local library data. The Help menu at the top of the app links to Support and the Privacy Policy.

The feed and audio require an internet connection. GoPod uses its hosted feed service to retrieve and parse RSS feeds. Audio is streamed from the URL provided by the feed.

## Publisher-only checks

- The public feed, audio, artwork, support page, and privacy policy have returned HTTP 200 anonymously. The feed, audio, and artwork matched the local files. Keep the branch and assets available. The version 1.0 build 6 archive has been signed and verified, and the app record is in Prepare for Submission. The review notes and English (U.S.) listing fields have been saved.
- Recommend No for social media and in-app user-generated content capabilities because the app has no posting or social features. Its user-selected external podcast feeds may carry mature audio. Complete the content questions with that availability in mind and resolve any uncertainty about Apple’s classification of external RSS audio. [Apple’s age-rating definitions](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/)
- The sample audio is original. Confirm rights for any artwork and screenshots used for review. Check publisher and service terms for third-party streams and be prepared to provide authorization on request. The ability to enter a public RSS URL does not establish permission for all content. [App Review Guidelines 5.2.2–5.2.3](https://developer.apple.com/app-store/review/guidelines/)
- Before finalizing the privacy label, determine whether the Vercel project retains readable feed URLs, search queries, IP addresses, or other request data beyond servicing the request, including in runtime or security logs, drains, and integrations. If it does, map each retained field and its use to Apple’s data types and assess linkage and tracking. Separately assess aggregate metrics by their actual fields and use, including whether they identify a feed, user, or device. The project’s live retention and logging configuration remains unverified. [Apple App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/) · [Vercel Runtime Logs](https://vercel.com/docs/logs/runtime)
- Confirm review contact, free pricing, and storefronts. Complete export-compliance questions for the final build. These notes do not apply account, price, or availability changes.
