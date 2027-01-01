// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get titleKidsMode => 'Kids Mode';

  @override
  String get startKidsMode => 'Start Kids Mode';

  @override
  String get cards => 'Cards';

  @override
  String get sets => 'Sets';

  @override
  String get extras => 'Settings';

  @override
  String get descriptionSupport =>
      'This app is free to use. There\'s no ads nor do we track any of your activities. If you like this app then consider supporting us.';

  @override
  String get titleVirtualCards => 'Virtual Cards';

  @override
  String get descriptionVirtualCards =>
      'Lauti reads NFC cards and plays the linked audio files. If you don’t have any cards yet, you can add virtual cards here.';

  @override
  String get numberVirtualCards => 'Number of virtual cards:';

  @override
  String get exceptionOnlyAllowedInEditMode =>
      'You can only assign media in Edit mode.';

  @override
  String get exceptionNewCardsToBeAttachedInEditMode =>
      'New cards can only be added in Edit mode.';

  @override
  String get exceptionNoMediaAssigned => 'No media assigned.';

  @override
  String get exceptionCardNotFound => 'Card not found.';

  @override
  String get exceptionUnsavedChanges =>
      'You cannot navigate to another tab having unsaved changes on this page.';

  @override
  String get buttonTextEdit => 'Edit';

  @override
  String get buttonTextCancel => 'Cancel';

  @override
  String get buttonTextSave => 'Save';

  @override
  String get descriptionChildModeSettings =>
      'Enjoy the assigned media in kids mode.';

  @override
  String get kidsModeControlsCaption => 'Controls';

  @override
  String get kidsModeVolumeCaption => 'Volume';

  @override
  String get playlistOrderCaption => 'Order';

  @override
  String get playlistOrderInOrderShort => 'In order';

  @override
  String get playlistRepeatCaption => 'Repeat';

  @override
  String get playlistOrderInOrder => 'In order';

  @override
  String get playlistOrderInOrderDescription =>
      'Plays the items from top to bottom.';

  @override
  String get playlistOrderShuffle => 'Shuffle';

  @override
  String get playlistOrderShuffleDescription =>
      'Plays the items in a random order.';

  @override
  String get playlistRepeatOnce => 'Play once';

  @override
  String get playlistRepeatOnceDescription => 'Stops after the last item.';

  @override
  String get playlistRepeatRepeat => 'Repeat';

  @override
  String get playlistRepeatRepeatDescription =>
      'Starts over after the last item.';

  @override
  String get playlistResumeCaption => 'Resume';

  @override
  String get playlistResumeTitle => 'Resume';

  @override
  String get playlistResumeDescription =>
      'Starts at the last item and position instead of at the beginning.';

  @override
  String get playlistValueOn => 'On';

  @override
  String get playlistValueOff => 'Off';

  @override
  String get kidsModeControlsNone => 'NFC cards';

  @override
  String get kidsModeControlsButtons => 'Audio buttons';

  @override
  String get kidsModeControlsList => 'Screen';

  @override
  String get kidsModeControlsNoneDescription => 'No controls on the screen';

  @override
  String get kidsModeControlsButtonsDescription =>
      'Kids can pause and skip to the next or previous track';

  @override
  String get kidsModeControlsListDescription =>
      'Kids pick cards from a list and get the audio buttons';

  @override
  String get titlePassword => 'Kids Mode Password';

  @override
  String get descriptionPassword =>
      'In kids mode, only the essential elements are shown on the screen. To exit, press the four buttons below in the correct order, without pausing too long between taps.';

  @override
  String get textAssignMedia => 'Tap to assign media.';

  @override
  String get textStatistics => 'Statistics';

  @override
  String get textListeningDuration => 'Listening time (hh:mm)';

  @override
  String get buttonAdd => 'Add';

  @override
  String get textAudioSource => 'Audio source';

  @override
  String get textLocal => 'Local audio file';

  @override
  String get textRecordAudio => 'Recorder';

  @override
  String get textRecordSlotName => 'rec';

  @override
  String get textNotYetRecorded => 'Not recorded yet';

  @override
  String get textFile => 'File';

  @override
  String get textSelect => 'Select';

  @override
  String get textRssFeedShort => 'Podcast';

  @override
  String get textNone => 'None';

  @override
  String get textRssFeed => 'Podcast entry';

  @override
  String get textLatest => 'Latest entry';

  @override
  String get textRandom => 'Random entry';

  @override
  String get textLatestShort => 'latest';

  @override
  String get textRandomShort => 'random';

  @override
  String get textEnterUrl => 'Enter the podcast URL (RSS feed)';

  @override
  String get textRssTitleHint => 'Search podcasts by title';

  @override
  String get textRssKnownHeader => 'Added before';

  @override
  String get textRssOnlineResultsHeader => 'Found online';

  @override
  String get textRssOnlineSearchUnavailable => 'Online search not available';

  @override
  String get adviceRssLaw =>
      'Please make sure that you are legally allowed to play the contents of this podcast. By adding it, you confirm that you hold all necessary rights.';

  @override
  String get passwordNotSet =>
      'Please first set a password for Kids Mode: Menu → Settings → Kids Mode Password.';

  @override
  String get textCloneSet => 'Clone Set';

  @override
  String get textDeleteSet => 'Delete Set';

  @override
  String get textCreateSet => 'Create Set';

  @override
  String get textTitle => 'Title';

  @override
  String get hintNewPlaylist => 'New playlist';

  @override
  String get buttonConfirm => 'Confirm';

  @override
  String get history => 'History';

  @override
  String get textSetOverview =>
      'Create sets to group your cards together into themed collections. Each card can belong to multiple sets, giving you the flexibility to organize content in different ways.';

  @override
  String get msgNoCardsInSet =>
      'You don\'t have any cards in this set. Hold an NFC tag near the top of your phone to scan it. Once scanned, the tag will show up as a card here. No tag at hand? Tap + at the top to add a virtual card.';

  @override
  String get msgNoPasswordMaintained =>
      'You can\'t start Kids Mode. You need to set a password first so you can exit Kids Mode later. Open Menu → Settings → Kids Mode Password.';

  @override
  String get diffNow => 'just now';

  @override
  String diffMinute(Object input) {
    return '$input min ago';
  }

  @override
  String diffHour(Object input) {
    return '$input h ago';
  }

  @override
  String diffDay(Object input) {
    return '$input d ago';
  }

  @override
  String get historyEmpty => 'No media has been played yet.';

  @override
  String get historyNothingThisWeek =>
      'Nothing has been played this week so far.';

  @override
  String get historyDescription => 'Recently played playlists:';

  @override
  String get unnamedPlaylist => 'Unnamed Playlist';

  @override
  String get labelMaxVolume => 'Maximum Volume';

  @override
  String get textImportSet => 'Import Set';

  @override
  String get textShareSet => 'Share this Set';

  @override
  String get textMoveToCards => 'Move to Cards';

  @override
  String get textMoveToCardsConfirmTitle => 'Move set to Cards?';

  @override
  String get textMoveToCardsConfirmBody =>
      'This will replace all cards currently on the Cards page with the cards from this set. This cannot be undone.';

  @override
  String get textSaveAsSet => 'Save this set as…';

  @override
  String get errorSetNameExists => 'A set with this name already exists.';

  @override
  String get errorUnsupportedAudioFile =>
      'That file isn\'t a supported audio format.';

  @override
  String get errorRssReadFailed =>
      'That podcast couldn\'t be read. Please check the link.';

  @override
  String get errorInvalidSetFile => 'That\'s not a valid Lauti set file.';

  @override
  String get permissionStorageRequiredTitle => 'Storage permission needed';

  @override
  String get permissionStorageRequiredBody =>
      'Lauti needs permission to access your device\'s audio files to add a local file. You can grant it in Settings.';

  @override
  String get buttonOpenSettings => 'Open Settings';

  @override
  String get textTopPlayedThisWeek => 'Top 5 – This Week';

  @override
  String get textLoadMore => 'Load more';

  @override
  String get textLastPlayed => 'Last Played';

  @override
  String get historyPlaylistChanged => 'changed';

  @override
  String get historyPlaylistDeleted => 'deleted';

  @override
  String get textYourStats => 'Your Stats';

  @override
  String get statsCardsPlayed => 'cards played';

  @override
  String get statsPlaybackTime => 'playback time';

  @override
  String get statsCosts => 'costs';

  @override
  String get supportDescription =>
      'Lauti has no ads, no tracking, and all features are completely free. I built it for my own child; if it brings a little joy to yours, your support keeps me going.';

  @override
  String get supportOneTime => 'One-time';

  @override
  String get supportCta => 'Support Lauti';

  @override
  String get supportThankYou => 'Thank you for your support!';

  @override
  String get supportSheetThanks =>
      'Thank you for considering supporting Lauti! Choose an amount:';

  @override
  String get textPasswordConfigured => 'Password set';

  @override
  String get textPasswordNotConfigured => 'Not configured';

  @override
  String get textPasswordDefaultNote =>
      'You haven\'t set your own password yet. The default applies: the four buttons from left to right.';

  @override
  String get extrasGroupSupport => 'Support';

  @override
  String get extrasGroupGeneral => 'General';

  @override
  String get extrasGroupAdvanced => 'Settings';

  @override
  String get titleDarkMode => 'Dark mode';

  @override
  String get textDarkModeDescription => 'Use a dark appearance.';

  @override
  String get titleKioskMode => 'Kiosk Mode';

  @override
  String get textKioskModeDescription =>
      'Prevents leaving the app while in Kids Mode.';

  @override
  String get textMusicServer => 'Music server';

  @override
  String get textAboutLauti => 'About Lauti';

  @override
  String get textAboutLautiSubtitle => 'Open the Lauti overview page';

  @override
  String get snackbarCantOpenLink => 'Couldn\'t open the link';

  @override
  String get textNfcNotAvailable =>
      'NFC isn\'t available on this device, so cards can\'t be scanned. Tap + at the top to add virtual cards.';

  @override
  String get textMusicServerNotConfigured => 'Not configured';

  @override
  String get textMusicServerDescription =>
      'Connect to a Subsonic-compatible music server (Navidrome, Airsonic, Gonic…) to search and play songs from your personal library.';

  @override
  String get textNavidromeServer => 'Server URL';

  @override
  String get textNavidromeUsername => 'Username';

  @override
  String get textNavidromePassword => 'Password';

  @override
  String get textNavidromeTest => 'Test connection';

  @override
  String get textNavidromeSearch => 'Search songs…';

  @override
  String get textNavidromeNoResults => 'No songs found';

  @override
  String get textMusicServerConnected => 'Connected';

  @override
  String get textMusicServerNotConnected => 'Can\'t reach server';

  @override
  String get textMusicServerChecking => 'Checking connection…';

  @override
  String get snackbarMusicServerSaved => 'Music server settings saved';

  @override
  String get snackbarMusicServerNotConfigured =>
      'Music server not configured. Set it up in Settings.';

  @override
  String get textMusicServerCacheSongs => 'Keep songs on device';

  @override
  String get textMusicServerCacheSongsDescription =>
      'Songs are downloaded once and reused instead of being streamed every time. Turning this off keeps songs already saved.';

  @override
  String textMusicServerCacheProgress(int done, int total) {
    return 'Downloading $done of $total…';
  }

  @override
  String get snackbarRecorderNeedsEmptyPlaylist =>
      'The recorder can only be used when there are no other items in the playlist.';

  @override
  String get snackbarRecordSlotIsExclusive =>
      'A recorder card can\'t hold other items. Remove the recording first.';

  @override
  String get buttonUndo => 'Undo';

  @override
  String get snackbarCardDeleted => 'Card deleted';

  @override
  String get snackbarMediaDeleted => 'Item removed';

  @override
  String get snackbarMicPermissionDenied =>
      'Microphone permission is required to record';

  @override
  String get snackbarSetDeleted => 'Set deleted';

  @override
  String get audioBarNothingPlaying => 'Nothing playing';

  @override
  String get msgNoMediaInSet =>
      'None of your cards have audio yet. Tap a card to open it and add a song or podcast.';

  @override
  String get kidsModeDefaultPasswordHint =>
      'You\'re using the default lock. To leave Kids Mode, quickly tap the four buttons from left to right. Set your own code any time under Menu → Settings → Kids Mode Password.';

  @override
  String get tourStepAssignAudio =>
      'Card added! Tap the card to open it, add an audio file, then come back here.';

  @override
  String get tourStepStartKidsMode => 'All set! You can now start Kids Mode.';

  @override
  String get tourStepPlaylistAddAudio =>
      'This card has no audio yet. Tap Add to add audio.';

  @override
  String get tourStepPlaylistGoBack => 'Nice! Now go back and start Kids Mode.';

  @override
  String get textCoupleSet => 'Couple this Set';

  @override
  String get textShowCoupleCode => 'Show couple code';

  @override
  String get textUncouple => 'Uncouple';

  @override
  String get textUncoupleConfirmTitle => 'Uncouple this Set?';

  @override
  String get textUncoupleConfirmBody =>
      'This phone stops sending and receiving changes for this set. The cards stay as they are.';

  @override
  String get textJoinCoupledSet => 'Join another phone\'s Set';

  @override
  String get textCoupleSheetBody =>
      'Both phones must be on the same Wi-Fi. On the other phone, open Lauti, choose “Join another phone\'s Set” and scan this code. The code works only once, and only while this window is open. Keep Lauti open on both phones until it\'s done.';

  @override
  String get buttonCopyCode => 'Copy code';

  @override
  String get msgCodeCopied => 'Code copied';

  @override
  String get textWaitingForPhone => 'Waiting for the other phone…';

  @override
  String get msgPhoneJoined => 'Another phone is now coupled with this set';

  @override
  String get textScanCoupleHint =>
      'Both phones must be on the same Wi-Fi, with Lauti open on the other phone showing the code.';

  @override
  String get textScanCoupleCode => 'Scan couple code';

  @override
  String get buttonPasteCode => 'Paste code';

  @override
  String get errorInvalidCoupleCode => 'This is not a Lauti couple code';

  @override
  String get textConnecting => 'Connecting to the other phone…';

  @override
  String get textPreparing => 'Preparing…';

  @override
  String get errorPhoneUnreachable =>
      'The other phone can\'t be reached, or the code is no longer valid. Both phones must be on the same Wi-Fi, with Lauti open on the other phone showing the code.';

  @override
  String get textAllowJoinTitle => 'Allow this phone to join?';

  @override
  String get textAllowJoinBody =>
      'A phone used this set\'s couple code. Only allow it if you just showed the code to that phone: it will be able to see and change the set.';

  @override
  String get buttonAllow => 'Allow';

  @override
  String get buttonDeny => 'Deny';

  @override
  String get textWaitingForApproval =>
      'Waiting for the other phone to allow joining…';

  @override
  String get errorJoinDenied =>
      'The other phone didn\'t allow joining. Ask for a new code.';

  @override
  String get textJoinReplaceCardsTitle => 'Replace your cards?';

  @override
  String get textJoinReplaceCardsBody =>
      'The cards on your Cards tab will be replaced by the coupled set.';

  @override
  String get textJoinNameTitle => 'Name of the coupled set';

  @override
  String get msgSetReceived => 'Coupled set received';

  @override
  String get msgSyncUnreachable => 'No coupled phone reachable on this Wi-Fi';

  @override
  String get msgSyncFailed => 'Sync failed';

  @override
  String get msgUncoupled => 'Set uncoupled';

  @override
  String get textConflictTitle => 'Changes on both devices';

  @override
  String get textConflictBody =>
      'Another phone changed this set while it was changed here too. Overwrite your changes with theirs, or uncouple this set to keep yours?';

  @override
  String get buttonOverwriteMine => 'Overwrite my changes';

  @override
  String get tooltipCoupled => 'Coupled set';

  @override
  String get tooltipChangesAvailable =>
      'Changes available – pull down to update';

  @override
  String get tooltipConflict => 'Conflicting changes';

  @override
  String textReceiving(int percent) {
    return 'Receiving set… $percent %';
  }

  @override
  String msgSyncModified(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards modified',
      one: '1 card modified',
    );
    return '$_temp0';
  }

  @override
  String msgSyncAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards added',
      one: '1 card added',
    );
    return '$_temp0';
  }

  @override
  String msgSyncDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards deleted',
      one: '1 card deleted',
    );
    return '$_temp0';
  }

  @override
  String get msgSyncUpdated => 'Set updated';

  @override
  String msgSyncFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count audio files received',
      one: '1 audio file received',
    );
    return '$_temp0';
  }

  @override
  String cardTrackCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks',
      one: '1 track',
    );
    return '$_temp0';
  }

  @override
  String setCardCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards',
      one: '1 card',
    );
    return '$_temp0';
  }

  @override
  String get titleShowCardId => 'Show card ID';

  @override
  String get textShowCardIdDescription =>
      'Shows a short ID under each card in the card list.';

  @override
  String get tooltipAddVirtualCard => 'Add a virtual card';

  @override
  String get textVirtualCard => 'Virtual';

  @override
  String get textLinkCardWaiting => 'Hold an NFC tag to the phone';

  @override
  String get snackbarCardLinked => 'Card linked with the NFC tag';

  @override
  String textTagInUse(String name) {
    return 'This NFC tag already belongs to “$name”. Try another one.';
  }

  @override
  String get kidsModeVirtualOnlyTitle => 'Switch controls to “Screen”?';

  @override
  String get kidsModeVirtualOnlyBody =>
      'Only virtual cards have audio in this set. In Kids Mode, they can only be played from the card list, which needs the “Screen” controls.';

  @override
  String get kidsModeVirtualOnlyConfirm => 'Switch and start';

  @override
  String get textLinkCardTitle => 'Link to an NFC tag';

  @override
  String get textLinkCardKeeps =>
      'The tag will then play this card. Its audio stays as it is.';

  @override
  String get snackbarLinkNeedsNfc =>
      'Linking needs NFC. Turn it on in your phone\'s settings, if it has NFC.';

  @override
  String get textUnlinkCardTitle => 'Remove the NFC tag?';

  @override
  String get textUnlinkCardBody =>
      'The tag will no longer play this card. The card stays as a virtual card with all its audio, and you can link a tag again at any time.';

  @override
  String get buttonUnlinkCard => 'Remove';

  @override
  String get snackbarCardUnlinked => 'NFC tag removed, the card is now virtual';

  @override
  String get textCardIsVirtual => 'Virtual card';

  @override
  String get textCardHasTag => 'NFC card';

  @override
  String get cardSettingsTitle => 'Card';

  @override
  String get cardTypeCaption => 'Type';

  @override
  String get cardTypeNfcShort => 'NFC';

  @override
  String get cardTypeNfcDescription =>
      'Plays when its tag is held to the phone';

  @override
  String get cardTypeVirtualDescription =>
      'Has no tag; kids pick it from the list on the screen';
}
