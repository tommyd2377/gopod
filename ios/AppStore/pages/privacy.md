# GoPod Privacy Policy

This policy describes the GoPod iPhone app, developed by Thomas DeVito.

## Your library

GoPod does not require an account. The app stores your saved podcast feeds, cached episode information, and listening progress on your device. It uses this information to display your library and resume episodes.

When you export a backup, GoPod creates a JSON file containing your saved feeds, cached episode information, and listening progress. You choose where to save it. The service or location you choose may store a copy under its own policies. Importing a backup replaces the app’s local library.

## Requests to load podcasts

When you add or refresh a feed, browse its episodes, or search a show, GoPod sends a request to its feed service hosted by Vercel. The request can include the feed URL, search terms, episode identifier, and paging information. The service requests the feed from its publisher and returns episode information to the app. Feed URLs can contain private tokens, so treat them and exported backups as sensitive.

The feed service’s runtime logs can contain the feed URL, show-search terms, episode identifier, request time, response status, and performance information. GoPod’s current hosting plan makes these logs available for one hour. If you add a private feed, its personal access link can appear in those logs. [Vercel runtime logs](https://vercel.com/docs/logs/runtime)

Vercel also processes network information, including IP addresses and the approximate location derived from them, to protect the service. Security records have their own retention periods. GoPod uses request information to deliver feeds, troubleshoot problems, and keep the service secure. [Vercel Privacy Notice](https://vercel.com/legal/privacy-policy)

Podcast audio and artwork are requested from the hosts identified by the feed. Those hosts and their service providers may receive your device’s IP address and information about those requests. Their own privacy practices apply. GoPod does not control the podcasts or the services that host them.

## Analytics and advertising

The iPhone app does not include an advertising or third-party analytics SDK. Podcast publishers and hosts may use their own analytics or advertising in the content they provide.

## Managing your data

You can remove individual shows in GoPod. To remove the app’s local library and listening progress, delete the app from your device. Copies you exported and any device backups are managed separately through the locations or services where they are stored. Deleting the app does not remove information held by podcast hosts or service providers.

For privacy questions or a request concerning data handled by GoPod, contact Thomas through the [contact information on his website](https://thomasdevito.me/#contact).

## Changes

This policy may be updated when GoPod or its data practices change.

[GoPod Support](support.md)
