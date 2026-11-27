# GoPod

GoPod is a private, recommendation-free RSS podcast player. Add the podcast feeds you choose, browse episodes in reverse chronological order, and keep playback state in your browser without accounts, algorithmic discovery, or platform recommendations.

Production: https://podcast-app-livid.vercel.app/

## Features

- Add podcast RSS feed URLs directly.
- View the last 14 days of episodes together, or open a show to browse its RSS back catalog.
- Load older show episodes in batches of 40, without an age cutoff.
- Search a show’s entire RSS feed from its show page.
- Play episodes with a persistent now-playing bar.
- Resume unfinished episodes from **Continue Listening** on **All Episodes**.
- Open episode details or remove individual entries from **Continue Listening**.
- Refresh individual feeds or all saved feeds.
- Export and import GoPod backup JSON files.
- Store saved feeds, recent episode cache, and playback state locally in browser storage.

## Architecture

- Next.js app router frontend.
- `GET /api/feed` server route for validating, fetching, and parsing public RSS feeds.
- Local browser storage for saved feeds, episode cache, and playback progress.
- No account system, social feed, recommendations, Trending surface, or third-party podcast directory integration.

## Local Development

Install dependencies:

```bash
npm install
```

Start the development server:

```bash
npm run dev
```

Open:

```text
http://localhost:3000/
```

## Checks

Run lint:

```bash
npm run lint
```

Run a production build:

```bash
npm run build
```

## Data Model

GoPod stores its app state in browser `localStorage`:

- saved podcast feeds
- recent parsed episode cache
- playback progress and played state

The persistent episode cache contains only the last 14 days. Older show pages are fetched
on demand and kept in memory for the selected show; switching shows releases those pages.
Listening progress is stored separately, together with the details needed to resume
older episodes. If you started an older episode before Continue Listening was added,
find and play it once to make it available there. Search and browse results are limited
to the episodes the publisher includes in the RSS feed.

Use the built-in export/import controls to move that local state between browsers or keep a backup.
