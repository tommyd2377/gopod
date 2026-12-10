# App Review handoff

## Review notes

GoPod is an RSS podcast player. No account or login is required. The app has no in-app purchases, subscriptions, or advertising SDK. Podcast publishers may include their own advertising in audio.

To try the app, paste this public sample feed URL into the feed field and tap Add Feed.

https://raw.githubusercontent.com/tommyd2377/gopod/codex/iphone-app-store/ios/AppStore/demo/feed.xml

The app opens the GoPod Soundcheck show’s episode list after the feed is added. Tap Play on the Soundcheck episode. The feed contains a short original audio sample. You can seek and skip in the player, lock the iPhone, and use the Lock Screen controls to pause and resume playback. The show’s episode list remains available even if the sample’s publication date is older than 14 days.

To inspect other features, return to All Episodes to see Continue Listening after starting the sample, or use Export and Import under Backup to save or restore local library data. The Help menu at the top of the app links to Support and the Privacy Policy.

The feed and audio require an internet connection. GoPod uses its hosted feed service to retrieve and parse RSS feeds. Audio is streamed from the URL provided by the feed.

## Publisher-only checks

- Publish the sample feed, audio file, artwork, privacy policy, and support page at the URLs used above, then verify anonymous access and playback before providing these notes to App Review. The branch URLs are valid only while that public branch and its files remain available.
- Verify the sample audio and artwork are authorized for this use. Confirm the treatment of other user-selected third-party streams under Apple’s review guidelines.
- Confirm App Privacy answers against actual service logging and retention, complete the age-rating questionnaire, and determine export compliance using the final build and Apple’s questions.
- Confirm the intended price and available storefronts before submitting for review.
