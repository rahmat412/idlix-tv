import '../core/util/locale_helper.dart';
import 'countries.dart';

/// App strings in English and Indonesian, following the device language.
class S {
  const S(this._id);
  static final current = S(LocaleHelper.preferredLanguage == 'id');

  final bool _id;
  String _t(String en, String id) => _id ? id : en;

  /// For texts that the website sends in both languages.
  String pick(String en, String id) => _t(en, id);

  String downloadGroupEpisodes(String title, int n) =>
      _t('$title • $n ${n == 1 ? 'episode' : 'episodes'}', '$title • $n episode');
  String get appName => _t('IDLIX', 'IDLIX');
  String get home => _t('Home', 'Beranda');
  String get movies => _t('Movies', 'Film');
  String get series => _t('TV Series', 'Serial TV');
  String get search => _t('Search', 'Pencarian');
  String get library => _t('Library', 'Koleksi');
  String get continueWatching => _t('Continue Watching', 'Lanjutkan Menonton');
  String continueWatchingCount(int a1) => _t('Titles you haven\'t finished watching ($a1)', 'Daftar tayangan yang belum Anda selesaikan ($a1)');
  String get myList => _t('My List', 'Daftar Saya');
  String get play => _t('Play', 'Putar');
  String get pauseLabel => _t('Pause', 'Jeda');
  String get playNow => _t('Play Now', 'Putar Sekarang');
  String get resume => _t('Resume', 'Lanjutkan');
  String get trailer => _t('Trailer', 'Trailer');
  String get trailerNotOpened =>
      _t('The trailer could not be opened.', 'Trailer tidak bisa dibuka.');
  String get trailerNotPlayable =>
      _t('This trailer cannot be played here.', 'Trailer ini tidak bisa diputar di sini.');
  String get openInYouTube => _t('Open in YouTube', 'Buka di YouTube');
  String minutes(int a1) => _t('$a1 min', '$a1 mnt');
  String country(String code, {String? orElse}) => switch (countryNames[code.toUpperCase()]) {
    (final en, final id) => _t(en, id),
    null => orElse ?? code,
  };
  String rankToday(int a1, {required bool series}) => series
      ? _t('#$a1 Series in Indonesia today', 'Serial #$a1 di Indonesia hari ini')
      : _t('#$a1 Movie in Indonesia today', 'Film #$a1 di Indonesia hari ini');
  String savedCount(int a1) => _t('Saved by $a1 people', 'Disimpan $a1 orang');
  String favouriteCount(int a1) => _t('Favourite of $a1 people', 'Favorit $a1 orang');
  String shareCount(int a1) => _t('Shared $a1 times', 'Dibagikan $a1 kali');
  String get ongoing => _t('Ongoing', 'Masih Tayang');
  String get ended => _t('Ended', 'Tamat');
  String get canceled => _t('Canceled', 'Dibatalkan');
  String get newestFirst => _t('Newest first', 'Terbaru dulu');
  String get oldestFirst => _t('Oldest first', 'Terlama dulu');

  static const _months = [
    ('Jan', 'Jan'), ('Feb', 'Feb'), ('Mar', 'Mar'), ('Apr', 'Apr'), ('May', 'Mei'),
    ('Jun', 'Jun'), ('Jul', 'Jul'), ('Aug', 'Agu'), ('Sep', 'Sep'), ('Oct', 'Okt'),
    ('Nov', 'Nov'), ('Dec', 'Des'),
  ];
  String date(DateTime d) {
    final (en, id) = _months[d.month - 1];
    return '${d.day} ${_t(en, id)} ${d.year}';
  }

  String ago(DateTime time, {DateTime? now}) {
    final passed = (now ?? DateTime.now()).difference(time);
    String count(int n, String en, String id) => _t('$n $en${n == 1 ? '' : 's'} ago', '$n $id lalu');
    if (passed.inMinutes < 1) return _t('Just now', 'Baru saja');
    if (passed.inHours < 1) return count(passed.inMinutes, 'minute', 'menit');
    if (passed.inDays < 1) return count(passed.inHours, 'hour', 'jam');
    return passed.inDays < 30 ? count(passed.inDays, 'day', 'hari') : date(time.toLocal());
  }

  String get watchParty => _t('Watch Party', 'Nonton Bareng');
  String get watchTogether => _t('Watch together', 'Nonton bareng');
  String get refreshRooms => _t('Refresh', 'Muat ulang');
  String subtitlesOnOff(bool on) => _t(
      'Subtitles: ${on ? 'on' : 'off'}', 'Subtitle: ${on ? 'aktif' : 'mati'}');
  String get liveNow => _t('Live now', 'Sedang berlangsung');
  String get startingSoon => _t('Starting soon', 'Segera dimulai');
  String get yourRoom => _t('Your room', 'Ruang Anda');
  String hostedBy(String name) => _t('Hosted by $name', 'Dibuka oleh $name');
  String get youHost => _t('You are the host', 'Anda tuan rumahnya');
  String watchingOf(int people, int capacity) =>
      _t('$people of $capacity watching', '$people dari $capacity menonton');
  String get publicRoom => _t('Public', 'Publik');
  String get privateRoom => _t('Private', 'Privat');
  String get publicRoomDesc =>
      _t('Listed for everyone to join.', 'Terlihat dan bisa diikuti semua orang.');
  String get privateRoomDesc => _t(
      'Not listed. Anyone with the link can join.',
      'Tidak terlihat. Siapa pun yang punya tautan bisa bergabung.');
  String get openRoom => _t('Open room', 'Buka ruang');
  String get roomNotOpened => _t('The room could not be opened.', 'Ruang tidak bisa dibuka.');
  String get openRoomFirst => _t(
      'You already have a room open. End it before opening another one.',
      'Anda masih punya ruang yang terbuka. Akhiri dulu sebelum membuka yang baru.');
  String get roomFull => _t('This room is full.', 'Ruang ini penuh.');
  String get noRooms => _t('No rooms are open right now.', 'Belum ada ruang yang terbuka.');
  String get roomsNotLoaded => _t('Rooms could not be loaded.', 'Ruang tidak bisa dimuat.');
  String get joinWithLink => _t('Join with a link', 'Gabung lewat tautan');
  String get roomLinkHint => _t('Paste the link to a room', 'Tempel tautan ruang');
  String get roomLinkInvalid =>
      _t('This is not a link to a room.', 'Ini bukan tautan ruang.');
  String get join => _t('Join', 'Gabung');
  String get joiningRoom => _t('Joining the room…', 'Bergabung ke ruang…');
  String get roomNotJoined => _t(
      'The room could not be joined. It may be full or over.',
      'Tidak bisa bergabung. Ruang mungkin penuh atau sudah berakhir.');
  String get reconnecting => _t('Reconnecting…', 'Menyambungkan kembali…');
  String get waitingForHost =>
      _t('Waiting for the host to start', 'Menunggu tuan rumah memulai');
  String get hostAway => _t('The host is away', 'Tuan rumah sedang pergi');
  String get hostControls => _t(
      'The host decides when to play, pause and skip.',
      'Tuan rumah yang mengatur putar, jeda, dan lompat.');
  String get othersFollow => _t(
      'Everyone follows when you play, pause or skip.',
      'Semua ikut saat Anda memutar, menjeda, atau melompat.');
  String get chat => _t('Chat', 'Obrolan');
  String get hideChat => _t('Hide chat', 'Sembunyikan obrolan');
  String get showChat => _t('Show chat', 'Tampilkan obrolan');
  String peopleIn(int count) => _t('People ($count)', 'Orang ($count)');
  String morePeople(int count) => _t('and $count more', 'dan $count lainnya');
  String get chatHint => _t('Message the room', 'Tulis pesan ke ruang');
  String get noMessages => _t('No messages yet', 'Belum ada pesan');
  String get send => _t('Send', 'Kirim');
  String get messageNotSent =>
      _t('Not sent. Tap to try again.', 'Tidak terkirim. Ketuk untuk mencoba lagi.');
  String get hostLabel => _t('Host', 'Tuan rumah');
  String chatOnOff(bool on) =>
      _t('Chat: ${on ? 'on' : 'off'}', 'Obrolan: ${on ? 'aktif' : 'mati'}');
  String get roomEnded => _t('This watch party is over', 'Nonton bareng sudah berakhir');
  String get inviteOthers => _t('Invite', 'Undang');
  String get linkCopied => _t('Link copied', 'Tautan disalin');
  String partyInvite(String title, String link) =>
      _t('Watch $title with me on IDLIX: $link', 'Nonton $title bareng saya di IDLIX: $link');
  String get leaveRoom => _t('Leave', 'Keluar');
  String get leaveRoomTitle => _t('Leave your room?', 'Keluar dari ruang Anda?');
  String get leaveRoomMessage => _t(
      'It stays open for 10 minutes so that you can come back. Ending it stops it for everyone.',
      'Ruang tetap terbuka 10 menit agar Anda bisa kembali. Jika diakhiri, semua orang berhenti menonton.');
  String get endRoom => _t('End for everyone', 'Akhiri untuk semua');
  String get roomNotEnded => _t('The room could not be ended.', 'Ruang tidak bisa diakhiri.');
  String get signInForParty =>
      _t('Sign in to watch together.', 'Masuk dulu untuk nonton bareng.');
  String startsAt(DateTime time) {
    final clock = [time.hour, time.minute].map((n) => '$n'.padLeft(2, '0')).join(':');
    return _t('Starts ${date(time)}, $clock', 'Mulai ${date(time)}, $clock');
  }

  String get notifications => _t('Notifications', 'Notifikasi');
  String get notification => _t('Notification', 'Notifikasi');
  String get noNotifications => _t('No notifications yet.', 'Belum ada notifikasi.');
  String get notificationsNotLoaded =>
      _t('Notifications could not be loaded.', 'Notifikasi tidak bisa dimuat.');
  String get unread => _t('Unread', 'Belum dibaca');
  String get today => _t('Today', 'Hari ini');
  String get yesterday => _t('Yesterday', 'Kemarin');
  String get thisWeek => _t('This week', 'Minggu ini');
  String get earlier => _t('Earlier', 'Sebelumnya');
  String repliedToYou(String a1) => _t('$a1 replied to you', '$a1 membalas Anda');
  String mentionedYou(String a1) => _t('$a1 mentioned you', '$a1 menyebut Anda');
  String likedYours(String a1) => _t('$a1 liked your comment', '$a1 menyukai komentar Anda');

  String get comments => _t('Comments', 'Komentar');
  String get reviews => _t('Reviews', 'Ulasan');
  String get sortBest => _t('Best', 'Terbaik');
  String get sortTop => _t('Top', 'Teratas');
  String get sortLatest => _t('Latest', 'Terbaru');
  String get wholeSeries => _t('Whole series', 'Seluruh serial');
  String get noComments => _t('No comments yet.', 'Belum ada komentar.');
  String get noReviews => _t('No reviews yet.', 'Belum ada ulasan.');
  String get commentsNotLoaded =>
      _t('Comments could not be loaded.', 'Komentar tidak bisa dimuat.');
  String get commentRemoved => _t('This comment was removed.', 'Komentar ini dihapus.');
  String get addComment => _t('Add a comment', 'Tulis komentar');
  String get commentHint => _t('What did you think?', 'Bagaimana menurut Anda?');
  String get signInToComment =>
      _t('Sign in to comment and like.', 'Masuk dulu untuk berkomentar dan menyukai.');
  String get postComment => _t('Post', 'Kirim');
  String get sending => _t('Sending…', 'Mengirim…');
  String get reply => _t('Reply', 'Balas');
  String replyTo(String name) => _t('Reply to $name', 'Balas $name');
  String get edit => _t('Edit', 'Ubah');
  String get editComment => _t('Edit comment', 'Ubah komentar');
  String get edited => _t('edited', 'diubah');
  String get waitsForReview => _t('Waiting for review', 'Menunggu persetujuan');
  String rate(int stars) => _t('Rate $stars/10', 'Beri nilai $stars/10');
  String get rateOptional => _t('Optional', 'Opsional');
  String get like => _t('Like', 'Suka');
  String get pressToLike => _t('Press OK on a comment to like it.', 'Tekan OK pada komentar untuk menyukainya.');
  String get commentNotSent => _t(
      'Not sent. Check your connection and try again.',
      'Tidak terkirim. Periksa koneksi Anda dan coba lagi.');
  String get likeNotSaved =>
      _t('Your like could not be saved.', 'Suka Anda tidak bisa disimpan.');
  String get deleteCommentTitle => _t('Delete this comment?', 'Hapus komentar ini?');
  String get deleteCommentMessage =>
      _t('This cannot be undone.', 'Ini tidak bisa dibatalkan.');
  String get commentNotDeleted =>
      _t('The comment could not be deleted.', 'Komentar tidak bisa dihapus.');
  String get moreComments => _t('Show more comments', 'Tampilkan komentar lainnya');
  String get allComments => _t('All comments', 'Semua komentar');
  String moreReplies(int a1) =>
      _t('View $a1 more ${a1 == 1 ? 'reply' : 'replies'}', 'Lihat $a1 balasan lagi');
  String likes(int a1) => _t('$a1 ${a1 == 1 ? 'like' : 'likes'}', '$a1 suka');
  String get admin => _t('Admin', 'Admin');
  String get moderator => _t('Moderator', 'Moderator');
  String get director => _t('Director', 'Sutradara');
  String get createdBy => _t('Created by', 'Dibuat oleh');
  String get moreLikeThis => _t('More Like This', 'Lainnya Seperti Ini');
  String get watched => _t('Watched', 'Sudah ditonton');
  String get moreInfo => _t('More Info', 'Info Lengkap');
  String get trendingNow => _t('Trending Now', 'Sedang Tren Sekarang');
  String get topTen => _t('Top 10 This Week', '10 Teratas Minggu Ini');
  String get recommended => _t('Recommended for You', 'Rekomendasi untuk Anda');
  String get seeAll => _t('See all', 'Lihat semua');
  String get networks => _t('Networks', 'Jaringan');
  String networkOriginals(String a1) => _t('$a1 Originals', 'Original $a1');
  String get collections => _t('Collections', 'Koleksi Pilihan');
  String get addedMovies => _t('Recently Added Movies', 'Film Baru Ditambahkan');
  String get addedSeries => _t('Recently Added Series', 'Serial Baru Ditambahkan');
  String get addedEpisodes => _t('Recently Added Episodes', 'Episode Baru Ditambahkan');
  String? category(String slug) => switch (slug) {
    'korean-drama' => _t('Korean Drama', 'Drama Korea'),
    'chinese-drama' => _t('Chinese Drama', 'Drama China'),
    'japanese-drama' => _t('Japanese Drama', 'Drama Jepang'),
    'thai-drama' => _t('Thai Drama', 'Drama Thailand'),
    'anime' => 'Anime',
    _ => null,
  };
  String get popularMovies => _t('Popular Movies', 'Film Populer');
  String get popularMoviesIndonesia => _t('Popular Movies', 'Film Populer di Indonesia');
  String get popularSeries => _t('Popular TV Series', 'Serial TV Terpopuler');
  String get latestMovies => _t('Recently Released Movies', 'Film Baru Rilis');
  String get moviesAction => _t('Adrenaline Action & Adventure', 'Film Aksi & Petualangan Penuh Adrenalin');
  String get moviesComedy => _t('Exciting Comedy Movies', 'Film Komedi Seru');
  String get moviesHorror => _t('Thrilling Horror & Mystery', 'Film Horor & Misteri Menegangkan');
  String get moviesScifi => _t('Sci-Fi & Futuristic Fantasy', 'Film Fiksi Ilmiah & Fantasi');
  String get seriesDrama => _t('Most Watched Drama Series', 'Serial Drama Paling Banyak Ditonton');
  String get seriesAction => _t('Action & Mystery Series', 'Serial Aksi & Cerita Misteri');
  String get seriesComedy => _t('Comedy & Casual Series', 'Serial Komedi & Santai');
  String get onTheAirSeries => _t('On The Air', 'Serial Sedang Tayang');
  String get cast => _t('Main Cast', 'Pemeran Utama');
  String get selectSeasonEpisode => _t('Select Season & Episode', 'Pilih Musim & Episode');
  String get episodes => _t('Episodes', 'Episode');
  String seasonCount(int a1) => _t(a1 == 1 ? '1 Season' : '$a1 Seasons', '$a1 Musim');
  String season(int a1) => _t('Season $a1', 'Musim $a1');
  String episodeBadge(int a1) => _t('Ep $a1', 'Eps $a1');
  String get subtitles => _t('Subtitles', 'Subtitle');
  String nowPlaying(Object what) => _t('Now Playing: $what', 'Sedang Diputar: $what');
  String get showMore => _t('More', 'Selengkapnya');
  String get showLess => _t('Less', 'Tutup');
  String get indonesian => _t('Indonesian', 'Bahasa Indonesia');
  String get audio => _t('Audio', 'Audio');
  String get previous => _t('Previous', 'Sebelumnya');
  String get next => _t('Next', 'Berikutnya');
  String get nextEpisode => _t('Next Episode', 'Episode Selanjutnya');
  String remainingMinutes(int a1) => _t('$a1 min left', 'Sisa $a1 mnt');
  String get clearAll => _t('Clear All', 'Hapus Semua');
  String get delete => _t('Delete', 'Hapus');
  String get noHistoryTitle => _t('No Watch History', 'Belum Ada Riwayat Menonton');
  String get noHistoryDesc => _t('Movies and TV shows you start watching will automatically appear here.', 'Tayangan yang belum selesai Anda tonton akan otomatis muncul di sini.');
  String get exploreHome => _t('Explore Home', 'Jelajahi Beranda');
  String get searchPlaceholder => _t('Search movies, TV shows, cast...', 'Cari film, serial TV, pemeran...');
  String get topSearches => _t('Top Searches Today', 'Pencarian Teratas Hari Ini');
  String get recentSearches => _t('Recent Searches', 'Pencarian Terakhir');
  String get year => _t('Year', 'Tahun');
  String get countryFilter => _t('Country', 'Negara');
  String get network => _t('Network', 'Jaringan');
  String get resetFilters => _t('Reset', 'Atur Ulang');
  String get noTitlesMatch => _t('No titles match these filters', 'Tidak ada judul yang cocok dengan filter ini');
  String noResultsFor(Object a1) => _t('No results found for "$a1"', 'Tidak ada hasil ditemukan untuk "$a1"');
  String get loadingSecureStream => _t('Loading secure stream...', 'Memuat pemutaran aman...');
  String startingInSeconds(int a1) => _t('Starting in $a1 seconds', 'Memulai dalam $a1 detik');
  String get connectingToMedia => _t('Connecting to media server...', 'Menghubungkan ke server media...');
  String get securityVerification => _t('Security Verification', 'Verifikasi Keamanan');
  String get keepingVideoGoing => _t('Keeping your video going', 'Menjaga video tetap berjalan');
  String get securityVerificationDesc => _t('Complete the security check below to start playback.', 'Selesaikan verifikasi keamanan di bawah untuk memulai pemutaran.');
  String get checkInOtherWindow => _t('Complete the check in the window that just opened.', 'Selesaikan verifikasi di jendela yang baru terbuka.');
  String verificationFailed(Object a1) => _t('Verification failed ($a1). Please try again.', 'Verifikasi gagal ($a1). Silakan coba lagi.');
  String get failedToPlay => _t('Failed to play video', 'Gagal memuat video');
  String get tryAgain => _t('Try Again', 'Coba Lagi');
  String get back => _t('Back', 'Kembali');
  String get loadingError => _t('An error occurred while loading data', 'Terjadi kesalahan saat memuat data');
  String get audioAndSubtitles => _t('Audio & Subtitles', 'Audio & Subtitle');
  String get subtitlesOff => _t('Subtitles Off', 'Nonaktifkan Subtitle (Mati)');
  String get defaultSubtitle => _t('Default (IDLIX)', 'Bawaan (IDLIX)');
  String get subdlSubtitlesHeader => _t('Subtitles from SubDL.com', 'Pilihan Subtitle dari SubDL.com');
  String get searchSubdl => _t('Search SubDL Subtitles', 'Cari Subtitle di SubDL');
  String get searchingSubdl => _t('Searching SubDL…', 'Mencari di SubDL…');
  String get noSubdlFound => _t('No subtitles found on SubDL', 'Tidak ditemukan subtitle di SubDL');
  String get rewind10s => _t('Rewind 10s', 'Mundur 10d');
  String get forward10s => _t('Forward 10s', 'Maju 10d');
  String get subtitleOn => _t('Subtitle ON', 'Subtitle AKTIF');
  String get subtitleOff => _t('Subtitle OFF', 'Subtitle NONAKTIF');
  String get settings => _t('Settings', 'Pengaturan');
  String get resetToDefault => _t('Reset to Default', 'Reset ke Default');
  String get testing => _t('Testing...', 'Menguji...');
  String get subdlApiHeader => _t('SubDL API Key (Subtitles)', 'SubDL API Key (Subtitle)');
  String get subdlApiDesc => _t('Choose built-in Default SubDL or enter your own SubDL API key for third-party subtitle search.', 'Pilih Default SubDL bawaan atau masukkan API Key SubDL milik Anda sendiri untuk pencarian subtitle.');
  String get subdlModeDefault => _t('Default SubDL (Built-in)', 'Default SubDL (Bawaan)');
  String get subdlModeDefaultDesc => _t('Use the app\'s built-in SubDL API key (hidden for security).', 'Gunakan API key SubDL bawaan aplikasi (disembunyikan).');
  String get subdlModeCustom => _t('Custom API Key', 'API Key Sendiri');
  String get subdlModeCustomDesc => _t('Enter your own personal SubDL API key.', 'Masukkan API Key SubDL milik Anda sendiri.');
  String get subdlActiveDefault => _t('Active: Default SubDL (Built-in)', 'Aktif: Default SubDL (Bawaan)');
  String get subdlActiveCustom => _t('Active: Custom API Key', 'Aktif: API Key Sendiri');
  String get subdlTestConnection => _t('Test SubDL', 'Uji SubDL');
  String get subdlDefaultSavedSuccess => _t('Using built-in Default SubDL!', 'Berhasil menggunakan Default SubDL (Bawaan)!');
  String get apiKeyLabel => _t('API Key', 'API Key');
  String get testKey => _t('Test Key', 'Uji Key');
  String get saveKey => _t('Save Key', 'Simpan Key');
  String get showApiKey => _t('Show API Key', 'Tampilkan API Key');
  String get hideApiKey => _t('Hide API Key', 'Sembunyikan API Key');
  String get saveAllSettings => _t('Save All Settings', 'Simpan Semua Pengaturan');
  String get settingsSavedSuccess => _t('All settings saved and applied successfully!', 'Semua pengaturan berhasil disimpan & diterapkan!');
  String get subdlTesting => _t('Testing SubDL API key...', 'Menguji SubDL API key...');
  String get subdlValid => _t('SubDL API Key is valid and active!', 'SubDL API Key valid & aktif!');
  String get subdlQuotaError => _t('SubDL rejected: status false or quota exhausted', 'SubDL menolak: status false atau kuota habis');
  String subdlInvalidHttp(int a1) => _t('SubDL responded HTTP $a1 (Invalid key)', 'SubDL merespon HTTP $a1 (Key tidak valid)');
  String subdlFailedError(Object a1) => _t('Failed connecting to SubDL: $a1', 'Gagal menghubungi SubDL: $a1');
  String get seekMode => _t('SEEK MODE', 'MODE GESER');
  String get pressOkToPlay => _t('Press OK to play', 'Tekan OK untuk putar');
  String jumpingTo(Object a1) => _t('Jumping to $a1…', 'Melompat ke $a1…');
  String get playNextEpisode => _t('Play Next', 'Putar Sekarang');
  String nextEpisodeInSeconds(int a1) => _t('Auto-playing in ${a1}s', 'Putar otomatis dalam ${a1}s');
  String get speed => _t('Speed', 'Kecepatan');
  String get lock => _t('Lock', 'Kunci');
  String get watchCredits => _t('Watch credits', 'Tonton kredit');
  String nextEpisodeIn(int a1) => _t('Next episode in ${a1}s', 'Episode berikutnya dalam ${a1}s');
  String get youAreWatching => _t("You're watching", 'Sedang Anda tonton');
  String get volume => _t('Volume', 'Volume');
  String get dismiss => _t('Dismiss', 'Tutup');
  String get fullscreen => _t('Fullscreen', 'Layar Penuh');
  String get exitFullscreen => _t('Exit Fullscreen', 'Keluar Layar Penuh');
  String get dohHeader => _t('DNS-over-HTTPS (DoH)', 'DNS-over-HTTPS (DoH)');
  String get dohDesc => _t('Bypass ISP DNS restrictions and enhance connection reliability.', 'Bypass pemblokiran DNS ISP & percepat loading streaming secara aman.');
  String get dnsGoogle => _t('Google DNS (Recommended)', 'Google DNS (Direkomendasikan)');
  String get dnsGoogleDesc => _t('Most stable & fast across networks', 'Paling stabil & cepat di jaringan Indonesia');
  String get dnsCloudflare => _t('Cloudflare DNS', 'Cloudflare DNS');
  String get dnsCloudflareDesc => _t('1.1.1.1 (may be blocked or slow on some ISPs)', '1.1.1.1 (bisa lambat/terblokir di beberapa ISP)');
  String get dnsAdguard => _t('AdGuard DNS', 'AdGuard DNS');
  String get dnsAdguardDesc => _t('dns.adguard-dns.com', 'dns.adguard-dns.com');
  String get dnsSystem => _t('System Default', 'Bawaan Sistem');
  String get dnsSystemDesc => _t('Use default ISP DNS (DoH Off)', 'Gunakan DNS bawaan ISP (DoH Nonaktif)');
  String get testDns => _t('Test DNS', 'Uji DNS');
  String get testingDns => _t('Testing DNS...', 'Menguji DNS...');
  String get saveDns => _t('Save DNS', 'Simpan DNS');
  String get storageCacheHeader => _t('Storage & Cache', 'Penyimpanan & Cache');
  String get storageCacheDesc => _t('Clear cached posters and thumbnails to free up storage.', 'Hapus cache poster dan gambar untuk mengosongkan ruang penyimpanan.');
  String get clearImageCache => _t('Clear Image Cache', 'Hapus Cache Gambar');
  String get cacheCleared => _t('Cache Cleared', 'Cache Berhasil Dihapus');
  String get aboutIdlixHeader => _t('About IDLIX Mobile', 'Tentang IDLIX Mobile');
  String get myListNotChangedTitle => _t('My List was not changed', 'Daftar Saya tidak berubah');
  String myListNotChanged(int? limit) => limit == null
      ? historyNotChanged
      : _t('My List is full ($limit titles). Remove one to add another.', 'Daftar Saya penuh ($limit judul). Hapus satu untuk menambah lagi.');
  String get inMyList => _t('In My List', 'Di Daftar Saya');
  String get share => _t('Share', 'Bagikan');
  String shareMovieText(Object a1, Object a2) => _t('Watch $a1 on IDLIX: $a2', 'Tonton $a1 di IDLIX: $a2');
  String get filterAll => _t('All', 'Semua');
  String get clearHistoryTitle => _t('Clear Watch History', 'Hapus Riwayat Menonton');
  String get clearAccountHistoryMessage => _t('This also clears Continue Watching, recent activity and watched marks on your account, including on the website. This cannot be undone.', 'Ini juga menghapus Lanjut Nonton, aktivitas terbaru, dan penanda sudah ditonton di akun Anda, termasuk di situs web. Tindakan ini tidak bisa dibatalkan.');
  String get historyNotChangedTitle => _t('Nothing was removed', 'Tidak ada yang dihapus');
  String get historyNotChanged => _t('Your account could not be updated. Check your connection and try again.', 'Akun Anda tidak dapat diperbarui. Periksa koneksi lalu coba lagi.');
  String get clearHistoryMessage => _t('Are you sure you want to remove all items from your watch history?', 'Apakah Anda yakin ingin menghapus semua daftar riwayat menonton?');
  String get loading => _t('Loading', 'Memuat');
  String get options => _t('Options', 'Opsi');
  String get removeTitle => _t('Remove this title', 'Hapus judul ini');
  String get removeTitleMessage => _t('It leaves Continue Watching, and starts from the beginning next time.', 'Judul ini hilang dari Lanjutkan Menonton dan diputar dari awal lain kali.');
  String get removeAccountTitleMessage => _t('It leaves Continue Watching on your account, including on the website, and starts from the beginning next time.', 'Judul ini hilang dari Lanjutkan Menonton di akun Anda, termasuk di situs web, dan diputar dari awal lain kali.');
  String get cancel => _t('Cancel', 'Batal');
  String get retry => _t('Retry', 'Coba Lagi');
  String get unableToConnect => _t('Unable to connect to server', 'Gagal terhubung ke server');
  String get failedLoadRecommendations => _t('Failed to load movie & series recommendations', 'Gagal memuat rekomendasi film & serial');
  String get info => _t('Info', 'Info');
  String get subdlKeyEmptyError => _t('Failed: SubDL API key cannot be empty', 'Gagal: SubDL API key tidak boleh kosong');
  String get subdlKeySavedSuccess => _t('SubDL API key saved successfully!', 'SubDL API key berhasil disimpan!');
  String get dnsSavedSuccess => _t('DNS provider saved successfully!', 'Provider DNS berhasil disimpan!');
  String get playerAppearanceHeader => _t('Player & Subtitle Appearance', 'Tampilan Player & Subtitle');
  String get playerAppearanceDesc => _t('Customize player background, subtitle font size, text color, box background, and position.', 'Sesuaikan warna latar player, ukuran teks, warna teks, latar kotak, dan posisi subtitle.');
  String get playerBgColor => _t('Player Background Color', 'Warna Background Player');
  String get subtitleBoxColor => _t('Subtitle Box Background', 'Latar Kotak Subtitle');
  String get subtitleTextSize => _t('Subtitle Text Size', 'Ukuran Teks Subtitle');
  String get subtitleTextColor => _t('Subtitle Text Color', 'Warna Teks Subtitle');
  String get subtitlePosition => _t('Subtitle Position', 'Posisi Subtitle');
  String get adjustSubtitlePosition => _t('Adjust Subtitle Position →', 'Atur Posisi Subtitle →');
  String get adjustPositionOnVideo => _t('Adjust Position on Video →', 'Atur Posisi di Video →');
  String get positionSummaryDefault => _t('Center Bottom (Default)', 'Tengah Bawah (Bawaan)');
  String positionSummaryCustom(int a1, int a2) => _t('Custom (X $a1%, Y $a2%)', 'Kustom (X $a1%, Y $a2%)');
  String get sizeSmall => _t('Small', 'Kecil');
  String get sizeMedium => _t('Medium', 'Sedang');
  String get sizeLarge => _t('Large', 'Besar');
  String get sizeExtraLarge => _t('Extra Large', 'Sangat Besar');
  String get boxTransparent => _t('Transparent', 'Transparan');
  String get boxBlack50 => _t('Black 50%', 'Hitam 50%');
  String get boxBlack75 => _t('Black 75%', 'Hitam 75%');
  String get boxBlackSolid => _t('Black Solid', 'Hitam Solid');
  String get colorCustom => _t('Custom', 'Kustom');
  String get colorRecent => _t('Recent Custom Colors', 'Warna Kustom Terakhir');
  String get colorPickerTitle => _t('Color Picker', 'Pilih Warna');
  String get hexLabel => _t('HEX Color Code (#RRGGBB)', 'Kode Warna HEX (#RRGGBB)');
  String get hexInvalid => _t('Invalid HEX color code', 'Kode HEX tidak valid');
  String get alphaLabel => _t('Opacity / Alpha', 'Transparansi');
  String get apply => _t('Apply', 'Gunakan');
  String get save => _t('Save', 'Simpan');
  String get reset => _t('Reset', 'Reset');
  String get resetAllAppearance => _t('Reset Appearance to Default', 'Reset Tampilan ke Bawaan');
  String get discardChangesTitle => _t('Discard Changes?', 'Buang Perubahan?');
  String get discardChangesDesc => _t('You have unsaved subtitle position adjustments.', 'Anda memiliki penyesuaian posisi subtitle yang belum disimpan.');
  String get keepEditing => _t('Keep Editing', 'Lanjut Edit');
  String get discard => _t('Discard', 'Buang');
  String get editorHintTv => _t('Use Arrow buttons on remote to move. Hold to move faster. Press OK to save.', 'Gunakan tombol Panah pada remote untuk menggeser. Tahan untuk geser cepat. Tekan OK untuk simpan.');
  String get subtitlePreviewSample1 => _t('This is an example subtitle line.', 'Ini adalah contoh baris subtitle.');
  String get subtitlePreviewSample2 => _t('Adjust position, color, and size here.', 'Atur posisi, warna, dan ukuran di sini.');
  String get subtitleAppearanceShortcut => _t('Subtitle Appearance', 'Tampilan Subtitle');
  String get backToList => _t('Back to Subtitles', 'Kembali ke Daftar');
  String subdlResultsFor(Object a1) => _t('Results for: $a1', 'Hasil untuk: $a1');
  String get subdlManualSearch => _t('Manual Search', 'Cari Manual');
  String get subdlTitleLabel => _t('Title', 'Judul');
  String get subdlYearLabel => _t('Year (Optional)', 'Tahun (Opsional)');
  String get subdlSeasonLabel => _t('Season', 'Musim / Season');
  String get subdlEpisodeLabel => _t('Episode', 'Episode');
  String get subdlSearchAction => _t('Search SubDL', 'Cari SubDL');
  String get subdlRestoreOriginal => _t('Restore Original Title', 'Kembalikan Judul Asli');
  String get subdlUsingOverride => _t('Using your manual search', 'Menggunakan pencarian manual Anda');
  String subdlNotFoundHint(Object a1) => _t('No subtitles found for \'$a1\'. Perhaps check for typos or type the title manually?', 'Subtitle tidak ditemukan untuk \'$a1\'. Mungkin judul berbeda atau ada salah ketik?');
  String get subdlPickTitle => _t('Matching Titles from SubDL:', 'Pilihan Judul yang Cocok dari SubDL:');
  String get subdlErrorNetwork => _t('Network error connecting to SubDL. Please check internet.', 'Gagal terhubung ke SubDL. Periksa koneksi internet Anda.');
  String get subdlErrorQuota => _t('SubDL rate limit or quota exceeded. Please check SubDL API key in Settings.', 'Batas kuota SubDL habis. Coba lagi nanti atau periksa API Key di Pengaturan.');
  String get subdlErrorInvalidKey => _t('Invalid SubDL API key. Please configure a valid key in Settings.', 'API Key SubDL tidak valid. Silakan atur API Key yang valid di Pengaturan.');
  String subdlErrorGeneric(Object a1) => _t('Error from SubDL: $a1', 'Terjadi kesalahan dari SubDL: $a1');
  String get subdlTypeTitleBtn => _t('Type Title Manually', 'Ketik Judul Manual');
  String aboutIdlixVersionFormat(Object a1) => _t('Version $a1\nBuilt with Flutter', 'Versi $a1\nDibuat dengan Flutter');
  String get updateSectionHeader => _t('App Update', 'Pembaruan Aplikasi');
  String get updateSectionDesc => _t('Check for the latest version and install app updates directly.', 'Periksa versi terbaru dan pasang pembaruan aplikasi secara langsung.');
  String updateCurrentVersion(Object a1) => _t('Current Version: v$a1', 'Versi Saat Ini: v$a1');
  String get updateCheckBtn => _t('Check for Updates', 'Cek Update');
  String get updateChecking => _t('Checking for updates...', 'Mengecek pembaruan...');
  String updateUpToDate(Object a1) => _t('You are using the latest version (v$a1)', 'Aplikasi sudah menggunakan versi terbaru (v$a1)');
  String updateDownloadingProgress(Object a1, int a2) => _t('Downloading update v$a1 ($a2%)', 'Mengunduh pembaruan v$a1 ($a2%)');
  String updateDownloadingBytes(double a1, double a2) => _t('${a1.toStringAsFixed(1)} MB / ${a2.toStringAsFixed(1)} MB', '${a1.toStringAsFixed(1)} MB / ${a2.toStringAsFixed(1)} MB');
  String updateReadyStatus(Object a1) => _t('New version v$a1 is downloaded and ready to install.', 'Versi baru v$a1 telah diunduh dan siap dipasang.');
  String updateInstallBtn(Object a1) => _t('Install Update (v$a1)', 'Pasang Update (v$a1)');
  String get updateRecheckBtn => _t('Check Again', 'Cek Ulang');
  String updateDialogTitle(Object a1) => _t('Update Available (v$a1)', 'Pembaruan Tersedia (v$a1)');
  String updateDialogMessage(Object a1, Object a2, Object a3) => _t('A new version of $a1 (v$a2) has been downloaded and is ready to install. You are currently on v$a3.', 'Versi terbaru $a1 (v$a2) telah selesai diunduh dan siap dipasang. Versi Anda saat ini adalah v$a3.');
  String get updateDialogInstallNow => _t('Update Now', 'Update Sekarang');
  String get updateDialogLater => _t('Later', 'Nanti');
  String get updateErrorNetwork => _t('Failed to check for updates. Please check your internet connection.', 'Gagal memeriksa pembaruan. Periksa koneksi internet Anda.');
  String updateErrorHttp(int a1) => _t('Update server responded with HTTP $a1.', 'Server update merespon dengan kode HTTP $a1.');
  String get updateErrorInvalidResponse => _t('Invalid update configuration from server.', 'Konfigurasi pembaruan dari server tidak valid.');
  String get updateErrorDownloadFailed => _t('Failed to download update APK.', 'Gagal mengunduh file APK pembaruan.');
  String get updateErrorInvalidApk => _t('Downloaded APK file is corrupted or invalid.', 'File APK yang diunduh rusak atau tidak valid.');
  String get updateErrorInstallFailed => _t('Could not launch APK installer on this device.', 'Tidak dapat membuka pemasang APK di perangkat ini.');
  String get tabWatchHistory => _t('Watch History', 'Riwayat Tontonan');
  String get tabOfflineDownloads => _t('Offline Downloads', 'Unduhan Offline');
  String get downloadAction => _t('Download', 'Unduh');
  String get downloadAll => _t('Download All', 'Unduh Semua');
  String get downloadDownloaded => _t('Downloaded', 'Terunduh');
  String downloadPausedLabel(int a1) => _t('Paused ($a1%)', 'Dijeda ($a1%)');
  String get downloadFailedRetry => _t('Failed • Retry', 'Gagal • Ulangi');
  String get downloadStatusQueued => _t('Queued for download...', 'Menunggu antrean unduhan...');
  String get downloadStatusResolving => _t('Preparing best quality stream...', 'Menyiapkan kualitas terbaik...');
  String downloadStatusDownloading(int a1, Object a2) => _t('Downloading $a1% • $a2', 'Mengunduh $a1% • $a2');
  String downloadStatusPaused(int a1, Object a2) => _t('Paused at $a1% • $a2', 'Dijeda pada $a1% • $a2');
  String downloadStatusCompleted(Object a1) => _t('Ready to watch offline • $a1', 'Siap ditonton offline • $a1');
  String downloadStatusFailed(Object a1) => _t('Download failed: $a1', 'Gagal mengunduh: $a1');
  String get downloadPause => _t('Pause', 'Jeda');
  String get downloadResume => _t('Resume', 'Lanjutkan');
  String get downloadPauseAll => _t('Pause All', 'Jeda Semua');
  String get downloadResumeAll => _t('Resume All', 'Lanjutkan Semua');
  String get downloadSectionDownloading => _t('Downloading', 'Sedang Diunduh');
  String get downloadSectionDownloaded => _t('Downloaded', 'Hasil Download');
  String get downloadDelete => _t('Delete Download', 'Hapus Unduhan');
  String get downloadPlayOffline => _t('Watch Offline', 'Tonton Offline');
  String get downloadClearAllTitle => _t('Delete All Downloads?', 'Hapus Semua Unduhan?');
  String get downloadClearAllMessage => _t('All offline video files and subtitles stored on this phone will be permanently removed.', 'Seluruh file video dan subtitle offline yang tersimpan di perangkat ini akan dihapus permanen.');
  String get downloadEmptyTitle => _t('No Offline Downloads Yet', 'Belum Ada Unduhan Offline');
  String get downloadEmptyDesc => _t('Open any movie or series episode and tap Download to watch later without an internet connection.', 'Buka halaman detail film atau episode serial lalu ketuk tombol Unduh agar dapat ditonton kapan saja tanpa kuota internet.');
  String downloadStorageSummary(int a1, Object a2) => _t('$a1 videos • $a2 used on device', '$a1 video • $a2 terpakai di perangkat');
  String get openOfflineDownloads => _t('Open Offline Downloads', 'Buka Unduhan Offline');
  String get downloadCancel => _t('Cancel Download', 'Batalkan Unduhan');
  String get account => _t('Account', 'Akun');
  String get accountHeader => _t('IDLIX Account', 'Akun IDLIX');
  String get accountGuestTitle => _t('Guest Mode (Max 720p)', 'Mode Tamu (Maks 720p)');
  String get accountGuestDesc => _t('Sign in with your IDLIX account to unlock up to 1080p streaming and higher playback limits.', 'Masuk dengan akun IDLIX Anda untuk membuka kualitas hingga 1080p dan batas tontonan lebih tinggi.');
  String accountSignedInAs(Object a1) => _t('Signed in as $a1', 'Masuk sebagai $a1');
  String get accountManageBtn => _t('Manage Account', 'Kelola Akun');
  String get accountSignInBtn => _t('Sign In', 'Masuk');
  String get accountSignInTitle => _t('Sign In to IDLIX', 'Masuk ke Akun IDLIX');
  String get accountSignInSubtitle => _t('Use your IDLIX email or username and password.', 'Gunakan email atau username serta password akun IDLIX Anda.');
  String get accountIdentifierLabel => _t('Email or Username', 'Email atau Username');
  String get accountPasswordLabel => _t('Password', 'Password');
  String get accountShowPassword => _t('Show Password', 'Tampilkan Password');
  String get accountHidePassword => _t('Hide Password', 'Sembunyikan Password');
  String get accountSigningIn => _t('Signing in...', 'Sedang masuk...');
  String accountSignInSuccess(Object a1) => _t('Signed in as $a1', 'Berhasil masuk sebagai $a1');
  String get accountSignOut => _t('Sign Out', 'Keluar');
  String get accountSignOutEverywhere => _t('Sign Out All Devices', 'Keluar Semua Perangkat');
  String get accountSignedOutSuccess => _t('Signed out successfully.', 'Berhasil keluar dari akun.');
  String get accountRefreshBtn => _t('Refresh Account', 'Perbarui Status');
  String get accountRefreshedSuccess => _t('Account status updated.', 'Status akun diperbarui.');
  String get accountTierPremium => _t('IDLIX+ / Premium • 1080p', 'IDLIX+ / Premium • 1080p');
  String get accountTierFree => _t('Free Member • Up to 1080p', 'Akun Gratis • Hingga 1080p');
  String get accountDeviceLimitTitle => _t('Sign-In Limit Reached', 'Batas Sesi Masuk Tercapai');
  String accountDeviceLimitDesc(int a1, int a2) => _t('This account already has $a1 active sessions (limit: $a2). Continue to replace the oldest session and sign in on this device?', 'Akun ini sudah memiliki $a1 sesi aktif (batas: $a2). Lanjutkan untuk mengganti sesi terlama dan masuk di perangkat ini?');
  String get accountDeviceLimitConfirm => _t('Continue & Sign In', 'Lanjut & Masuk');
  String get accountActiveSessions => _t('Active Sessions', 'Sesi Aktif');
  String get accountLoadSessions => _t('Refresh Sessions', 'Muat Sesi');
  String get accountLogoutOthers => _t('Sign Out Other Devices', 'Keluar Perangkat Lain');
  String get accountRevokeSession => _t('Revoke', 'Akhiri');
  String get accountCurrentDevice => _t('Current Device', 'Perangkat Ini');
  String get playbackSpeed => _t('Playback Speed', 'Kecepatan Pemutaran');
  String get speedSlow => _t('0.5x (Slow)', '0.5x (Lambat)');
  String get speedNormal => _t('1x (Normal)', '1x (Normal)');
  String get speedFast => _t('2x (Fast)', '2x (Cepat)');
  String get playbackSpeedCustom => _t('Custom speed', 'Kecepatan kustom');
  String get playbackSpeedHint => _t('Enter a speed from 0.25 to 5', 'Masukkan kecepatan 0,25 sampai 5');
  String get playbackSpeedInvalid => _t('Enter a number from 0.25 to 5', 'Masukkan angka 0,25 sampai 5');
  String get pictureInPicture => _t('Picture in Picture', 'Gambar dalam Gambar');
  String get sendToTv => _t('Send to TV', 'Kirim ke TV');
  String get sendToTvHint => _t('Open the IDLIX app on your Samsung TV, choose Play from phone, then enter what it shows. Both must be on the same Wi-Fi.', 'Buka aplikasi IDLIX di TV Samsung, pilih Play from phone, lalu masukkan yang ditampilkan. Keduanya harus di Wi-Fi yang sama.');
  String get tvAddress => _t('TV address', 'Alamat TV');
  String get tvAddressInvalid => _t('Enter the address shown on the TV, such as 192.168.1.20', 'Masukkan alamat yang ditampilkan di TV, misalnya 192.168.1.20');
  String get tvCode => _t('Code on the TV', 'Kode di TV');
  String get tvCodeInvalid => _t('Enter the 6-digit code', 'Masukkan kode 6 digit');
  String get tvCodeWrong => _t('Wrong code. Check the TV screen.', 'Kode salah. Periksa layar TV.');
  String get tvUnreachable => _t('Cannot reach the TV. Check that it shows a code and is on the same Wi-Fi.', 'TV tidak dapat dihubungi. Pastikan TV menampilkan kode dan berada di Wi-Fi yang sama.');
  String get tvRefused => _t('The TV did not accept this video. Choose Play from phone again and retry.', 'TV tidak menerima video ini. Pilih Play from phone lagi, lalu coba kembali.');
  String get sentToTv => _t('Sent to TV. Paused here.', 'Dikirim ke TV. Dijeda di sini.');
  String get lockPlayer => _t('Lock player', 'Kunci pemutar');
  String get unlockPlayer => _t('Unlock player', 'Buka kunci pemutar');
  String get playerLocked => _t('Player locked', 'Pemutar terkunci');
  String get playerLockedHint => _t('Controls are locked. Tap the unlock button to use them again.', 'Kontrol terkunci. Ketuk tombol buka kunci untuk menggunakannya lagi.');
  String get playerOptions => _t('Player options', 'Opsi pemutar');
  String get quality => _t('Quality', 'Kualitas');
  String get qualityAuto => _t('Auto', 'Otomatis');
  String get qualityUnavailable => _t('Quality list unavailable for this stream', 'Daftar kualitas tidak tersedia untuk stream ini');
  String get audioTrack => _t('Audio track', 'Trek audio');
  String get audioTrackDefault => _t('System default', 'Bawaan sistem');
  String get mute => _t('Mute', 'Bisukan');
  String get unmute => _t('Unmute', 'Bunyikan');
  String get jumpToTime => _t('Jump to time', 'Lompat ke waktu');
  String get jumpToTimeHint => _t('mm:ss or hh:mm:ss', 'mm:ss atau hh:mm:ss');
  String get jumpToTimeInvalid => _t('Enter a time within the video length', 'Masukkan waktu dalam durasi video');
  String get previousEpisode => _t('Previous episode', 'Episode sebelumnya');
  String get aspectRatio => _t('Aspect ratio', 'Rasio aspek');
  String get aspectOriginal => _t('Original', 'Asli');
  String get aspectStretch => _t('Stretch', 'Regang');
  String get autoHideDelay => _t('Auto-hide controls', 'Sembunyikan kontrol otomatis');
  String autoHideSeconds(int a1) => _t('$a1 seconds', '$a1 detik');
  String get volumeBoost => _t('Volume boost', 'Penguat volume');
  String get volumeBoostNormal => _t('Normal', 'Normal');
  String get volumeBoostFailed => _t('This device cannot boost the volume', 'Perangkat ini tidak dapat menguatkan volume');
  String volumeBoostLabel(int percent) => percent == 100 ? volumeBoostNormal : '$percent%';
  String get doubleTapInterval => _t('Double-tap seek step', 'Langkah lompat ketuk ganda');
  String doubleTapSeconds(int a1) => _t('$a1 seconds', '$a1 detik');
  String seekPreview(Object a1) => _t('Seek to $a1', 'Lompat ke $a1');
  String get videoInfo => _t('Video info', 'Info video');
  String get videoInfoResolution => _t('Resolution', 'Resolusi');
  String get videoInfoCodec => _t('Codec', 'Codec');
  String get videoInfoBitrate => _t('Bitrate', 'Bitrate');
  String get videoInfoFrameRate => _t('Frame rate', 'Frame rate');
  String get videoInfoAudio => _t('Audio', 'Audio');
  String get videoInfoDuration => _t('Duration', 'Durasi');
  String get playerSettings => _t('Player settings', 'Pengaturan player');
  String get playerSettingsDesc => _t('Playback, display and behaviour defaults for the player. Safe defaults are on.', 'Default pemutaran, tampilan, dan perilaku player. Default yang aman sudah aktif.');
  String get backgroundPlay => _t('Background play', 'Putar di latar');
  String get backgroundPlayDesc => _t('Audio keeps playing when the app is minimised or the screen turns off', 'Audio tetap berjalan saat aplikasi diminimalkan atau layar mati');
  String get showPipButton => _t('Picture-in-Picture button', 'Tombol Picture-in-Picture');
  String get showPipButtonDesc => _t('Show the manual Picture-in-Picture button in the player', 'Tampilkan tombol Picture-in-Picture manual di player');
  String get matchRefreshRate => _t('Match refresh rate', 'Sesuaikan refresh rate');
  String get matchRefreshRateDesc => _t('In fullscreen, match the screen refresh rate to the video frame rate when the device supports it', 'Di fullscreen, sesuaikan refresh rate layar dengan frame rate video bila perangkat mendukung');

  // TV wording that differs from mobile.
  String get appNameTv => _t('IDLIX TV', 'IDLIX TV');
  String get searchPlaceholderTv => _t('Type a movie, TV show title, or topic...', 'Ketik judul film, serial TV, atau topik pencarian...');
  String get settingsDescTv => _t('Configure Subtitles, Player Appearance, and DNS directly from your TV remote.', 'Konfigurasi Subtitle, Tampilan Player, dan DNS langsung dari remote TV Anda.');
  String get subdlApiHeaderTv => _t('SubDL API Key (Third-Party Subtitle)', 'SubDL API Key (Third-Party Subtitle)');
  String get subdlDefaultHiddenInfo => _t('Built-in SubDL API key is active and hidden. You can test the connection or switch to your own key anytime.', 'API Key bawaan SubDL aktif dan disembunyikan. Anda dapat menguji koneksi atau beralih ke API Key sendiri kapan saja.');
  String get showApiKeyTv => _t('Show', 'Tampilkan');
  String get hideApiKeyTv => _t('Hide', 'Sembunyikan');
  String get dohDescTv => _t('Bypass ISP DNS restrictions and enhance streaming speed.', 'Bypass pemblokiran DNS ISP & percepat pemutaran streaming film/serial.');
  String get dnsSystemTv => _t('System Default (DoH Off)', 'Bawaan Sistem (DoH Nonaktif)');
  String get resetDefaultDns => _t('Reset Default DNS', 'Reset Default DNS');
  String get accountIdentifierHint => _t('Enter email or username', 'Masukkan email atau username');
  String get accountPasswordHint => _t('Enter password', 'Masukkan password');
  String get accountShowPasswordTv => _t('Show', 'Tampilkan');
  String get accountHidePasswordTv => _t('Hide', 'Sembunyikan');
  String get accountLoadSessionsTv => _t('Load Sessions', 'Muat Sesi');
  String get accountSignInToUnlock => _t('Sign In to IDLIX Account', 'Masuk ke Akun IDLIX');
}
