export type ParsedFeed = {
  feedUrl: string;
  title: string;
  description?: string;
  link?: string;
  imageUrl?: string;
  episodes: ParsedEpisode[];
  recentDays?: number;
  totalEpisodes?: number;
  nextOffset?: number | null;
};

export type ParsedEpisode = {
  guid: string;
  title: string;
  description?: string;
  pubDate?: string;
  duration?: string;
  audioUrl: string;
  audioType?: string;
  imageUrl?: string;
  episodeUrl?: string;
};

export type SavedFeed = {
  feedUrl: string;
  title: string;
  description?: string;
  link?: string;
  imageUrl?: string;
  lastFetchedAt?: string;
};

export type EpisodeWithShow = ParsedEpisode & {
  feedUrl: string;
  showTitle: string;
  showImageUrl?: string;
};

export type EpisodePlaybackState = {
  dismissed?: boolean;
  played?: boolean;
  progress?: number;
  duration?: number;
  updatedAt?: string;
  episode?: EpisodeWithShow;
};
