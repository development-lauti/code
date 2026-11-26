/// Curated list of well-known, publicly available, free kids-podcast RSS feeds
/// used to pre-seed the `lauti_feeds` table (see [LautiDb]). They show up as
/// suggestions in the "add RSS feed" dialog so a new user has somewhere to
/// start without hunting for feed URLs.
///
/// Every URL here was checked to resolve to a valid podcast feed (HTTP 200,
/// parseable XML, non-empty `<channel><title>`) — the same rule the app applies
/// when a feed is added by hand. Feeds do move over time; a stale entry simply
/// fails validation on add and is dropped, exactly like a mistyped URL.
library;

class DefaultFeed {
  final String url;
  final String name;

  /// ISO-639-1 code of the feed's language — matches the app's supported
  /// locales (`de`, `en`, `es`, `fr`).
  final String language;

  const DefaultFeed(this.url, this.name, this.language);
}

const List<DefaultFeed> kDefaultPodcastFeeds = [
  // --- German -------------------------------------------------------------
  DefaultFeed('https://www.kakadu.de/kakadu-104.xml',
      'Kakadu – Der Kinderpodcast', 'de'),
  DefaultFeed(
      'https://feeds.br.de/checkpod-der-podcast-mit-checker-tobi/feed.xml',
      'CheckPod – Der Podcast mit Checker Tobi',
      'de'),
  DefaultFeed('https://feeds.br.de/anna-und-die-wilden-tiere/feed.xml',
      'Anna und die wilden Tiere', 'de'),
  DefaultFeed('https://feeds.br.de/lachlabor/feed.xml',
      'Lachlabor – Lustiges Wissen für Kinder', 'de'),
  DefaultFeed('https://feeds.br.de/betthupferl/feed.xml',
      'Betthupferl – Gute-Nacht-Geschichten', 'de'),
  DefaultFeed(
      'https://kinder.wdr.de/radio/diemaus/audio/diemaus-60/diemaus-60-106.podcast',
      'Die Maus zum Hören',
      'de'),
  DefaultFeed(
      'https://kinder.wdr.de/radio/diemaus/audio/gute-nacht-mit-der-maus/diemaus-gute-nacht-104.podcast',
      'Gute Nacht mit der Maus',
      'de'),
  DefaultFeed('https://www.ohrenbaer.de/podcast/podcast.feed.podcast.xml',
      'Ohrenbär', 'de'),
  DefaultFeed('https://www.ndr.de/nachrichten/info/podcast4223.xml',
      'Mikado – Der Kinder-Podcast', 'de'),
  DefaultFeed(
      'https://www.mdr.de/tweens/podcast/figarino/fahrradladen-mdr-100.xml',
      'Figarinos Fahrradladen',
      'de'),
  DefaultFeed(
      'https://www.antennebrandenburg.de/programm/hoeren/podcasts/Zappelduster_Podcast/podcast.xml/feed=podcast.xml',
      'Zappelduster (Unser Sandmännchen)',
      'de'),

  // --- English -----------------------------------------------------------
  DefaultFeed('https://rss.wbur.org/circleround/podcast', 'Circle Round', 'en'),
  DefaultFeed('https://feeds.megaphone.fm/LEME2532531912',
      'Brains On! Science Podcast for Kids', 'en'),
  DefaultFeed('https://podcasts.vpr.net/but-why',
      'But Why: A Podcast for Curious Kids', 'en'),
  DefaultFeed(
      'https://rss.art19.com/wow-in-the-world', 'Wow in the World', 'en'),
  DefaultFeed(
      'https://feeds.megaphone.fm/LEME2692268862', 'Story Pirates', 'en'),
  DefaultFeed('https://feeds.megaphone.fm/LEME2157145514',
      'Smash Boom Best', 'en'),
  DefaultFeed('https://feeds.megaphone.fm/ARML4771062206',
      'Tumble Science Podcast for Kids', 'en'),
  DefaultFeed('https://www.littlestoriestinypeople.com/podcast.xml',
      'Little Stories for Tiny People', 'en'),
  DefaultFeed('https://feeds.megaphone.fm/STM4306131571',
      'Stories Podcast: A Bedtime Show for Kids', 'en'),
  DefaultFeed('https://feeds.feedburner.com/PeaceOutPodcast',
      'Peace Out (calming stories for kids)', 'en'),

  // --- Spanish ----------------------------------------------------------
  DefaultFeed('https://anchor.fm/s/1e11b28c/podcast/rss',
      'Cuentos infantiles', 'es'),
  DefaultFeed('https://www.spreaker.com/show/5472478/episodes/feed',
      'Cuentos clásicos infantiles', 'es'),
  DefaultFeed(
      'https://feeds.redcircle.com/415d1fb7-7b41-4774-9e97-6fd4ea3c6685',
      'Sueñacuentos',
      'es'),
  DefaultFeed('https://api.rtve.es/api/programas/1915/audios.rss',
      'Contando cuentos en Radio 5 (RNE)', 'es'),
  DefaultFeed('https://api.rtve.es/api/programas/2008/audios.rss',
      'La estación azul de los niños (RNE)', 'es'),
  DefaultFeed('https://feeds.ivoox.com/feed_fg_f1256340_filtro_1.xml',
      'Cuentos para irse a dormir', 'es'),
  DefaultFeed('https://feeds.megaphone.fm/SONORO9353867074',
      'Cuentos Increíbles', 'es'),
  DefaultFeed('https://rss.buzzsprout.com/2635354.rss',
      'Buenas noches, Cráneo', 'es'),
  DefaultFeed('https://anchor.fm/s/42589b60/podcast/rss',
      'Historias divertidas para niños', 'es'),
  DefaultFeed('https://anchor.fm/s/44593334/podcast/rss',
      'Cuentos de huerta y ciencia para niños', 'es'),

  // --- French ---------------------------------------------------------
  DefaultFeed('https://radiofrance-podcast.net/podcast09/podcast_d555ed4e-dbe5-4908-912e-b3169f9ceede.xml',
      'Une histoire et… Oli', 'fr'),
  DefaultFeed('https://radiofrance-podcast.net/podcast09/podcast_c361798b-d6e3-4282-ba0a-ebb051b9e424.xml',
      'Les Odyssées', 'fr'),
  DefaultFeed(
      'https://radiofrance-podcast.net/podcast09/35099478-7c72-4f9e-a6de-1b928400e9e5/podcast_a80ecbd5-df3d-4c9d-bee7-4e3d9efc1974.xml',
      'Bestioles',
      'fr'),
  DefaultFeed(
      'https://feeds.acast.com/public/shows/5b7989f2-e269-4dd2-94c0-752f7bbc687a',
      "Les P'tites Histoires",
      'fr'),
  DefaultFeed(
      'https://feeds.acast.com/public/shows/670d1795df4dd6f896655670',
      'Encore une histoire',
      'fr'),
  DefaultFeed('https://feeds.acast.com/public/shows/petits-curieux',
      'Petits Curieux', 'fr'),
  DefaultFeed(
      'https://feeds.podcastics.com/podcastics/podcasts/rss/4893_e68a1c558f8fba96cf2a9ad53b2c2e95.rss',
      "La puce à l'oreille (par les enfants)",
      'fr'),
  DefaultFeed('https://anchor.fm/s/d84d9af8/podcast/rss',
      'Père Castor : Raconte-nous ton histoire', 'fr'),
  DefaultFeed('https://api.octopus.saooti.com/rss/emission/15169.rss',
      'Les Aventures de Tintin', 'fr'),
];
