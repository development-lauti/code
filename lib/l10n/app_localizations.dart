import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
    Locale('es'),
    Locale('fr')
  ];

  /// The title text for child mode.
  ///
  /// In en, this message translates to:
  /// **'Kids Mode'**
  String get titleKidsMode;

  /// No description provided for @startKidsMode.
  ///
  /// In en, this message translates to:
  /// **'Start Kids Mode'**
  String get startKidsMode;

  /// No description provided for @cards.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get cards;

  /// No description provided for @sets.
  ///
  /// In en, this message translates to:
  /// **'Sets'**
  String get sets;

  /// No description provided for @extras.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get extras;

  /// No description provided for @descriptionSupport.
  ///
  /// In en, this message translates to:
  /// **'This app is free to use. There\'s no ads nor do we track any of your activities. If you like this app then consider supporting us.'**
  String get descriptionSupport;

  /// No description provided for @titleVirtualCards.
  ///
  /// In en, this message translates to:
  /// **'Virtual Cards'**
  String get titleVirtualCards;

  /// No description provided for @descriptionVirtualCards.
  ///
  /// In en, this message translates to:
  /// **'Lauti reads NFC cards and plays the linked audio files. If you don’t have any cards yet, you can add virtual cards here.'**
  String get descriptionVirtualCards;

  /// No description provided for @numberVirtualCards.
  ///
  /// In en, this message translates to:
  /// **'Number of virtual cards:'**
  String get numberVirtualCards;

  /// No description provided for @exceptionOnlyAllowedInEditMode.
  ///
  /// In en, this message translates to:
  /// **'You can only assign media in Edit mode.'**
  String get exceptionOnlyAllowedInEditMode;

  /// No description provided for @exceptionNewCardsToBeAttachedInEditMode.
  ///
  /// In en, this message translates to:
  /// **'New cards can only be added in Edit mode.'**
  String get exceptionNewCardsToBeAttachedInEditMode;

  /// No description provided for @exceptionNoMediaAssigned.
  ///
  /// In en, this message translates to:
  /// **'No media assigned.'**
  String get exceptionNoMediaAssigned;

  /// No description provided for @exceptionCardNotFound.
  ///
  /// In en, this message translates to:
  /// **'Card not found.'**
  String get exceptionCardNotFound;

  /// No description provided for @exceptionUnsavedChanges.
  ///
  /// In en, this message translates to:
  /// **'You cannot navigate to another tab having unsaved changes on this page.'**
  String get exceptionUnsavedChanges;

  /// No description provided for @buttonTextEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get buttonTextEdit;

  /// No description provided for @buttonTextCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get buttonTextCancel;

  /// No description provided for @buttonTextSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get buttonTextSave;

  /// No description provided for @descriptionChildModeSettings.
  ///
  /// In en, this message translates to:
  /// **'Enjoy the assigned media in kids mode.'**
  String get descriptionChildModeSettings;

  /// No description provided for @kidsModeControlsCaption.
  ///
  /// In en, this message translates to:
  /// **'Controls'**
  String get kidsModeControlsCaption;

  /// No description provided for @kidsModeVolumeCaption.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get kidsModeVolumeCaption;

  /// No description provided for @playlistOrderCaption.
  ///
  /// In en, this message translates to:
  /// **'Order'**
  String get playlistOrderCaption;

  /// No description provided for @playlistOrderInOrderShort.
  ///
  /// In en, this message translates to:
  /// **'In order'**
  String get playlistOrderInOrderShort;

  /// No description provided for @playlistRepeatCaption.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get playlistRepeatCaption;

  /// No description provided for @playlistOrderInOrder.
  ///
  /// In en, this message translates to:
  /// **'In order'**
  String get playlistOrderInOrder;

  /// No description provided for @playlistOrderInOrderDescription.
  ///
  /// In en, this message translates to:
  /// **'Plays the items from top to bottom.'**
  String get playlistOrderInOrderDescription;

  /// No description provided for @playlistOrderShuffle.
  ///
  /// In en, this message translates to:
  /// **'Shuffle'**
  String get playlistOrderShuffle;

  /// No description provided for @playlistOrderShuffleDescription.
  ///
  /// In en, this message translates to:
  /// **'Plays the items in a random order.'**
  String get playlistOrderShuffleDescription;

  /// No description provided for @playlistRepeatOnce.
  ///
  /// In en, this message translates to:
  /// **'Play once'**
  String get playlistRepeatOnce;

  /// No description provided for @playlistRepeatOnceDescription.
  ///
  /// In en, this message translates to:
  /// **'Stops after the last item.'**
  String get playlistRepeatOnceDescription;

  /// No description provided for @playlistRepeatRepeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get playlistRepeatRepeat;

  /// No description provided for @playlistRepeatRepeatDescription.
  ///
  /// In en, this message translates to:
  /// **'Starts over after the last item.'**
  String get playlistRepeatRepeatDescription;

  /// No description provided for @playlistResumeCaption.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get playlistResumeCaption;

  /// No description provided for @playlistResumeTitle.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get playlistResumeTitle;

  /// No description provided for @playlistResumeDescription.
  ///
  /// In en, this message translates to:
  /// **'Starts at the last item and position instead of at the beginning.'**
  String get playlistResumeDescription;

  /// No description provided for @playlistValueOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get playlistValueOn;

  /// No description provided for @playlistValueOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get playlistValueOff;

  /// No description provided for @kidsModeControlsNone.
  ///
  /// In en, this message translates to:
  /// **'NFC cards'**
  String get kidsModeControlsNone;

  /// No description provided for @kidsModeControlsButtons.
  ///
  /// In en, this message translates to:
  /// **'Audio buttons'**
  String get kidsModeControlsButtons;

  /// No description provided for @kidsModeControlsList.
  ///
  /// In en, this message translates to:
  /// **'Screen'**
  String get kidsModeControlsList;

  /// No description provided for @kidsModeControlsNoneDescription.
  ///
  /// In en, this message translates to:
  /// **'No controls on the screen'**
  String get kidsModeControlsNoneDescription;

  /// No description provided for @kidsModeControlsButtonsDescription.
  ///
  /// In en, this message translates to:
  /// **'Kids can pause and skip to the next or previous track'**
  String get kidsModeControlsButtonsDescription;

  /// No description provided for @kidsModeControlsListDescription.
  ///
  /// In en, this message translates to:
  /// **'Kids pick cards from a list and get the audio buttons'**
  String get kidsModeControlsListDescription;

  /// No description provided for @titlePassword.
  ///
  /// In en, this message translates to:
  /// **'Kids Mode Password'**
  String get titlePassword;

  /// No description provided for @descriptionPassword.
  ///
  /// In en, this message translates to:
  /// **'In kids mode, only the essential elements are shown on the screen. To exit, press the four buttons below in the correct order, without pausing too long between taps.'**
  String get descriptionPassword;

  /// No description provided for @textAssignMedia.
  ///
  /// In en, this message translates to:
  /// **'Tap to assign media.'**
  String get textAssignMedia;

  /// No description provided for @textStatistics.
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get textStatistics;

  /// No description provided for @textListeningDuration.
  ///
  /// In en, this message translates to:
  /// **'Listening time (hh:mm)'**
  String get textListeningDuration;

  /// No description provided for @buttonAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get buttonAdd;

  /// No description provided for @textAudioSource.
  ///
  /// In en, this message translates to:
  /// **'Audio source'**
  String get textAudioSource;

  /// No description provided for @textLocal.
  ///
  /// In en, this message translates to:
  /// **'Local audio file'**
  String get textLocal;

  /// No description provided for @textRecordAudio.
  ///
  /// In en, this message translates to:
  /// **'Recorder'**
  String get textRecordAudio;

  /// No description provided for @textRecordSlotName.
  ///
  /// In en, this message translates to:
  /// **'rec'**
  String get textRecordSlotName;

  /// No description provided for @textNotYetRecorded.
  ///
  /// In en, this message translates to:
  /// **'Not recorded yet'**
  String get textNotYetRecorded;

  /// No description provided for @textFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get textFile;

  /// No description provided for @textSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get textSelect;

  /// No description provided for @textRssFeedShort.
  ///
  /// In en, this message translates to:
  /// **'Podcast'**
  String get textRssFeedShort;

  /// No description provided for @textNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get textNone;

  /// No description provided for @textRssFeed.
  ///
  /// In en, this message translates to:
  /// **'Podcast entry'**
  String get textRssFeed;

  /// No description provided for @textLatest.
  ///
  /// In en, this message translates to:
  /// **'Latest entry'**
  String get textLatest;

  /// No description provided for @textRandom.
  ///
  /// In en, this message translates to:
  /// **'Random entry'**
  String get textRandom;

  /// No description provided for @textLatestShort.
  ///
  /// In en, this message translates to:
  /// **'latest'**
  String get textLatestShort;

  /// No description provided for @textRandomShort.
  ///
  /// In en, this message translates to:
  /// **'random'**
  String get textRandomShort;

  /// No description provided for @textEnterUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter the podcast URL (RSS feed)'**
  String get textEnterUrl;

  /// No description provided for @textRssTitleHint.
  ///
  /// In en, this message translates to:
  /// **'Search podcasts by title'**
  String get textRssTitleHint;

  /// Add-podcast sheet: header above podcasts the user added earlier
  ///
  /// In en, this message translates to:
  /// **'Added before'**
  String get textRssKnownHeader;

  /// No description provided for @textRssOnlineResultsHeader.
  ///
  /// In en, this message translates to:
  /// **'Found online'**
  String get textRssOnlineResultsHeader;

  /// No description provided for @textRssOnlineSearchUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Online search not available'**
  String get textRssOnlineSearchUnavailable;

  /// No description provided for @adviceRssLaw.
  ///
  /// In en, this message translates to:
  /// **'Please make sure that you are legally allowed to play the contents of this podcast. By adding it, you confirm that you hold all necessary rights.'**
  String get adviceRssLaw;

  /// No description provided for @passwordNotSet.
  ///
  /// In en, this message translates to:
  /// **'Please first set a password for Kids Mode: Menu → Settings → Kids Mode Password.'**
  String get passwordNotSet;

  /// No description provided for @textCloneSet.
  ///
  /// In en, this message translates to:
  /// **'Clone Set'**
  String get textCloneSet;

  /// No description provided for @textDeleteSet.
  ///
  /// In en, this message translates to:
  /// **'Delete Set'**
  String get textDeleteSet;

  /// No description provided for @textCreateSet.
  ///
  /// In en, this message translates to:
  /// **'Create Set'**
  String get textCreateSet;

  /// No description provided for @textTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get textTitle;

  /// No description provided for @hintNewPlaylist.
  ///
  /// In en, this message translates to:
  /// **'New playlist'**
  String get hintNewPlaylist;

  /// No description provided for @buttonConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get buttonConfirm;

  /// No description provided for @history.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get history;

  /// No description provided for @textSetOverview.
  ///
  /// In en, this message translates to:
  /// **'Create sets to group your cards together into themed collections. Each card can belong to multiple sets, giving you the flexibility to organize content in different ways.'**
  String get textSetOverview;

  /// No description provided for @msgNoCardsInSet.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have any cards in this set. Hold an NFC tag near the top of your phone to scan it. Once scanned, the tag will show up as a card here. No tag at hand? Tap + at the top to add a virtual card.'**
  String get msgNoCardsInSet;

  /// No description provided for @msgNoPasswordMaintained.
  ///
  /// In en, this message translates to:
  /// **'You can\'t start Kids Mode. You need to set a password first so you can exit Kids Mode later. Open Menu → Settings → Kids Mode Password.'**
  String get msgNoPasswordMaintained;

  /// No description provided for @diffNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get diffNow;

  /// No description provided for @diffMinute.
  ///
  /// In en, this message translates to:
  /// **'{input} min ago'**
  String diffMinute(Object input);

  /// No description provided for @diffHour.
  ///
  /// In en, this message translates to:
  /// **'{input} h ago'**
  String diffHour(Object input);

  /// No description provided for @diffDay.
  ///
  /// In en, this message translates to:
  /// **'{input} d ago'**
  String diffDay(Object input);

  /// No description provided for @historyEmpty.
  ///
  /// In en, this message translates to:
  /// **'No media has been played yet.'**
  String get historyEmpty;

  /// No description provided for @historyNothingThisWeek.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been played this week so far.'**
  String get historyNothingThisWeek;

  /// No description provided for @historyDescription.
  ///
  /// In en, this message translates to:
  /// **'Recently played playlists:'**
  String get historyDescription;

  /// No description provided for @unnamedPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Unnamed Playlist'**
  String get unnamedPlaylist;

  /// Label for the maximum volume slider.
  ///
  /// In en, this message translates to:
  /// **'Maximum Volume'**
  String get labelMaxVolume;

  /// No description provided for @textImportSet.
  ///
  /// In en, this message translates to:
  /// **'Import Set'**
  String get textImportSet;

  /// No description provided for @textShareSet.
  ///
  /// In en, this message translates to:
  /// **'Share this Set'**
  String get textShareSet;

  /// No description provided for @textMoveToCards.
  ///
  /// In en, this message translates to:
  /// **'Move to Cards'**
  String get textMoveToCards;

  /// No description provided for @textMoveToCardsConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Move set to Cards?'**
  String get textMoveToCardsConfirmTitle;

  /// No description provided for @textMoveToCardsConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This will replace all cards currently on the Cards page with the cards from this set. This cannot be undone.'**
  String get textMoveToCardsConfirmBody;

  /// No description provided for @textSaveAsSet.
  ///
  /// In en, this message translates to:
  /// **'Save this set as…'**
  String get textSaveAsSet;

  /// No description provided for @errorSetNameExists.
  ///
  /// In en, this message translates to:
  /// **'A set with this name already exists.'**
  String get errorSetNameExists;

  /// No description provided for @errorUnsupportedAudioFile.
  ///
  /// In en, this message translates to:
  /// **'That file isn\'t a supported audio format.'**
  String get errorUnsupportedAudioFile;

  /// No description provided for @errorRssReadFailed.
  ///
  /// In en, this message translates to:
  /// **'That podcast couldn\'t be read. Please check the link.'**
  String get errorRssReadFailed;

  /// No description provided for @errorInvalidSetFile.
  ///
  /// In en, this message translates to:
  /// **'That\'s not a valid Lauti set file.'**
  String get errorInvalidSetFile;

  /// No description provided for @permissionStorageRequiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Storage permission needed'**
  String get permissionStorageRequiredTitle;

  /// No description provided for @permissionStorageRequiredBody.
  ///
  /// In en, this message translates to:
  /// **'Lauti needs permission to access your device\'s audio files to add a local file. You can grant it in Settings.'**
  String get permissionStorageRequiredBody;

  /// No description provided for @buttonOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get buttonOpenSettings;

  /// No description provided for @textTopPlayedThisWeek.
  ///
  /// In en, this message translates to:
  /// **'Top 5 – This Week'**
  String get textTopPlayedThisWeek;

  /// No description provided for @textLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get textLoadMore;

  /// No description provided for @textLastPlayed.
  ///
  /// In en, this message translates to:
  /// **'Last Played'**
  String get textLastPlayed;

  /// No description provided for @historyPlaylistChanged.
  ///
  /// In en, this message translates to:
  /// **'changed'**
  String get historyPlaylistChanged;

  /// No description provided for @historyPlaylistDeleted.
  ///
  /// In en, this message translates to:
  /// **'deleted'**
  String get historyPlaylistDeleted;

  /// No description provided for @textYourStats.
  ///
  /// In en, this message translates to:
  /// **'Your Stats'**
  String get textYourStats;

  /// No description provided for @statsCardsPlayed.
  ///
  /// In en, this message translates to:
  /// **'cards played'**
  String get statsCardsPlayed;

  /// No description provided for @statsPlaybackTime.
  ///
  /// In en, this message translates to:
  /// **'playback time'**
  String get statsPlaybackTime;

  /// No description provided for @statsCosts.
  ///
  /// In en, this message translates to:
  /// **'costs'**
  String get statsCosts;

  /// No description provided for @supportDescription.
  ///
  /// In en, this message translates to:
  /// **'Lauti has no ads, no tracking, and all features are completely free. I built it for my own child; if it brings a little joy to yours, your support keeps me going.'**
  String get supportDescription;

  /// No description provided for @supportOneTime.
  ///
  /// In en, this message translates to:
  /// **'One-time'**
  String get supportOneTime;

  /// No description provided for @supportCta.
  ///
  /// In en, this message translates to:
  /// **'Support Lauti'**
  String get supportCta;

  /// No description provided for @supportThankYou.
  ///
  /// In en, this message translates to:
  /// **'Thank you for your support!'**
  String get supportThankYou;

  /// No description provided for @supportSheetThanks.
  ///
  /// In en, this message translates to:
  /// **'Thank you for considering supporting Lauti! Choose an amount:'**
  String get supportSheetThanks;

  /// No description provided for @textPasswordConfigured.
  ///
  /// In en, this message translates to:
  /// **'Password set'**
  String get textPasswordConfigured;

  /// No description provided for @textPasswordNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Not configured'**
  String get textPasswordNotConfigured;

  /// No description provided for @textPasswordDefaultNote.
  ///
  /// In en, this message translates to:
  /// **'You haven\'t set your own password yet. The default applies: the four buttons from left to right.'**
  String get textPasswordDefaultNote;

  /// No description provided for @extrasGroupSupport.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get extrasGroupSupport;

  /// No description provided for @extrasGroupGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get extrasGroupGeneral;

  /// No description provided for @extrasGroupAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get extrasGroupAdvanced;

  /// No description provided for @titleDarkMode.
  ///
  /// In en, this message translates to:
  /// **'Dark mode'**
  String get titleDarkMode;

  /// No description provided for @textDarkModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Use a dark appearance.'**
  String get textDarkModeDescription;

  /// No description provided for @titleKioskMode.
  ///
  /// In en, this message translates to:
  /// **'Kiosk Mode'**
  String get titleKioskMode;

  /// No description provided for @textKioskModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Prevents leaving the app while in Kids Mode.'**
  String get textKioskModeDescription;

  /// No description provided for @textMusicServer.
  ///
  /// In en, this message translates to:
  /// **'Music server'**
  String get textMusicServer;

  /// No description provided for @textAboutLauti.
  ///
  /// In en, this message translates to:
  /// **'About Lauti'**
  String get textAboutLauti;

  /// No description provided for @textAboutLautiSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Open the Lauti overview page'**
  String get textAboutLautiSubtitle;

  /// No description provided for @snackbarCantOpenLink.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the link'**
  String get snackbarCantOpenLink;

  /// No description provided for @textNfcNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'NFC isn\'t available on this device, so cards can\'t be scanned. Tap + at the top to add virtual cards.'**
  String get textNfcNotAvailable;

  /// No description provided for @textMusicServerNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Not configured'**
  String get textMusicServerNotConfigured;

  /// No description provided for @textMusicServerDescription.
  ///
  /// In en, this message translates to:
  /// **'Connect to a Subsonic-compatible music server (Navidrome, Airsonic, Gonic…) to search and play songs from your personal library.'**
  String get textMusicServerDescription;

  /// No description provided for @textNavidromeServer.
  ///
  /// In en, this message translates to:
  /// **'Server URL'**
  String get textNavidromeServer;

  /// No description provided for @textNavidromeUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get textNavidromeUsername;

  /// No description provided for @textNavidromePassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get textNavidromePassword;

  /// No description provided for @textNavidromeTest.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get textNavidromeTest;

  /// No description provided for @textNavidromeSearch.
  ///
  /// In en, this message translates to:
  /// **'Search songs…'**
  String get textNavidromeSearch;

  /// No description provided for @textNavidromeNoResults.
  ///
  /// In en, this message translates to:
  /// **'No songs found'**
  String get textNavidromeNoResults;

  /// No description provided for @textMusicServerConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get textMusicServerConnected;

  /// No description provided for @textMusicServerNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach server'**
  String get textMusicServerNotConnected;

  /// No description provided for @textMusicServerChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking connection…'**
  String get textMusicServerChecking;

  /// No description provided for @snackbarMusicServerSaved.
  ///
  /// In en, this message translates to:
  /// **'Music server settings saved'**
  String get snackbarMusicServerSaved;

  /// No description provided for @snackbarMusicServerNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Music server not configured. Set it up in Settings.'**
  String get snackbarMusicServerNotConfigured;

  /// No description provided for @textMusicServerCacheSongs.
  ///
  /// In en, this message translates to:
  /// **'Keep songs on device'**
  String get textMusicServerCacheSongs;

  /// No description provided for @textMusicServerCacheSongsDescription.
  ///
  /// In en, this message translates to:
  /// **'Songs are downloaded once and reused instead of being streamed every time. Turning this off keeps songs already saved.'**
  String get textMusicServerCacheSongsDescription;

  /// No description provided for @textMusicServerCacheProgress.
  ///
  /// In en, this message translates to:
  /// **'Downloading {done} of {total}…'**
  String textMusicServerCacheProgress(int done, int total);

  /// No description provided for @snackbarRecorderNeedsEmptyPlaylist.
  ///
  /// In en, this message translates to:
  /// **'The recorder can only be used when there are no other items in the playlist.'**
  String get snackbarRecorderNeedsEmptyPlaylist;

  /// No description provided for @snackbarRecordSlotIsExclusive.
  ///
  /// In en, this message translates to:
  /// **'A recorder card can\'t hold other items. Remove the recording first.'**
  String get snackbarRecordSlotIsExclusive;

  /// No description provided for @buttonUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get buttonUndo;

  /// No description provided for @snackbarCardDeleted.
  ///
  /// In en, this message translates to:
  /// **'Card deleted'**
  String get snackbarCardDeleted;

  /// No description provided for @snackbarMediaDeleted.
  ///
  /// In en, this message translates to:
  /// **'Item removed'**
  String get snackbarMediaDeleted;

  /// No description provided for @snackbarMicPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Microphone permission is required to record'**
  String get snackbarMicPermissionDenied;

  /// No description provided for @snackbarSetDeleted.
  ///
  /// In en, this message translates to:
  /// **'Set deleted'**
  String get snackbarSetDeleted;

  /// Placeholder title in the drawer's audio bar when no media is loaded.
  ///
  /// In en, this message translates to:
  /// **'Nothing playing'**
  String get audioBarNothingPlaying;

  /// Snackbar shown when Start Kids Mode is pressed but no card in the set has any media.
  ///
  /// In en, this message translates to:
  /// **'None of your cards have audio yet. Tap a card to open it and add a song or podcast.'**
  String get msgNoMediaInSet;

  /// Permanent note on the Kids Mode overlay while the default password is still in effect.
  ///
  /// In en, this message translates to:
  /// **'You\'re using the default lock. To leave Kids Mode, quickly tap the four buttons from left to right. Set your own code any time under Menu → Settings → Kids Mode Password.'**
  String get kidsModeDefaultPasswordHint;

  /// No description provided for @tourStepAssignAudio.
  ///
  /// In en, this message translates to:
  /// **'Card added! Tap the card to open it, add an audio file, then come back here.'**
  String get tourStepAssignAudio;

  /// No description provided for @tourStepStartKidsMode.
  ///
  /// In en, this message translates to:
  /// **'All set! You can now start Kids Mode.'**
  String get tourStepStartKidsMode;

  /// No description provided for @tourStepPlaylistAddAudio.
  ///
  /// In en, this message translates to:
  /// **'This card has no audio yet. Tap Add to add audio.'**
  String get tourStepPlaylistAddAudio;

  /// No description provided for @tourStepPlaylistGoBack.
  ///
  /// In en, this message translates to:
  /// **'Nice! Now go back and start Kids Mode.'**
  String get tourStepPlaylistGoBack;

  /// No description provided for @textCoupleSet.
  ///
  /// In en, this message translates to:
  /// **'Couple this Set'**
  String get textCoupleSet;

  /// No description provided for @textShowCoupleCode.
  ///
  /// In en, this message translates to:
  /// **'Show couple code'**
  String get textShowCoupleCode;

  /// No description provided for @textUncouple.
  ///
  /// In en, this message translates to:
  /// **'Uncouple'**
  String get textUncouple;

  /// No description provided for @textUncoupleConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Uncouple this Set?'**
  String get textUncoupleConfirmTitle;

  /// No description provided for @textUncoupleConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This phone stops sending and receiving changes for this set. The cards stay as they are.'**
  String get textUncoupleConfirmBody;

  /// No description provided for @textJoinCoupledSet.
  ///
  /// In en, this message translates to:
  /// **'Join another phone\'s Set'**
  String get textJoinCoupledSet;

  /// No description provided for @textCoupleSheetBody.
  ///
  /// In en, this message translates to:
  /// **'Both phones must be on the same Wi-Fi. On the other phone, open Lauti, choose “Join another phone\'s Set” and scan this code. The code works only once, and only while this window is open. Keep Lauti open on both phones until it\'s done.'**
  String get textCoupleSheetBody;

  /// No description provided for @buttonCopyCode.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get buttonCopyCode;

  /// No description provided for @msgCodeCopied.
  ///
  /// In en, this message translates to:
  /// **'Code copied'**
  String get msgCodeCopied;

  /// No description provided for @textWaitingForPhone.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the other phone…'**
  String get textWaitingForPhone;

  /// No description provided for @msgPhoneJoined.
  ///
  /// In en, this message translates to:
  /// **'Another phone is now coupled with this set'**
  String get msgPhoneJoined;

  /// No description provided for @textScanCoupleHint.
  ///
  /// In en, this message translates to:
  /// **'Both phones must be on the same Wi-Fi, with Lauti open on the other phone showing the code.'**
  String get textScanCoupleHint;

  /// No description provided for @textScanCoupleCode.
  ///
  /// In en, this message translates to:
  /// **'Scan couple code'**
  String get textScanCoupleCode;

  /// No description provided for @buttonPasteCode.
  ///
  /// In en, this message translates to:
  /// **'Paste code'**
  String get buttonPasteCode;

  /// No description provided for @errorInvalidCoupleCode.
  ///
  /// In en, this message translates to:
  /// **'This is not a Lauti couple code'**
  String get errorInvalidCoupleCode;

  /// No description provided for @textConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to the other phone…'**
  String get textConnecting;

  /// No description provided for @textPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing…'**
  String get textPreparing;

  /// No description provided for @errorPhoneUnreachable.
  ///
  /// In en, this message translates to:
  /// **'The other phone can\'t be reached, or the code is no longer valid. Both phones must be on the same Wi-Fi, with Lauti open on the other phone showing the code.'**
  String get errorPhoneUnreachable;

  /// No description provided for @textAllowJoinTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow this phone to join?'**
  String get textAllowJoinTitle;

  /// No description provided for @textAllowJoinBody.
  ///
  /// In en, this message translates to:
  /// **'A phone used this set\'s couple code. Only allow it if you just showed the code to that phone: it will be able to see and change the set.'**
  String get textAllowJoinBody;

  /// No description provided for @buttonAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get buttonAllow;

  /// No description provided for @buttonDeny.
  ///
  /// In en, this message translates to:
  /// **'Deny'**
  String get buttonDeny;

  /// No description provided for @textWaitingForApproval.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the other phone to allow joining…'**
  String get textWaitingForApproval;

  /// No description provided for @errorJoinDenied.
  ///
  /// In en, this message translates to:
  /// **'The other phone didn\'t allow joining. Ask for a new code.'**
  String get errorJoinDenied;

  /// No description provided for @textJoinReplaceCardsTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace your cards?'**
  String get textJoinReplaceCardsTitle;

  /// No description provided for @textJoinReplaceCardsBody.
  ///
  /// In en, this message translates to:
  /// **'The cards on your Cards tab will be replaced by the coupled set.'**
  String get textJoinReplaceCardsBody;

  /// No description provided for @textJoinNameTitle.
  ///
  /// In en, this message translates to:
  /// **'Name of the coupled set'**
  String get textJoinNameTitle;

  /// No description provided for @msgSetReceived.
  ///
  /// In en, this message translates to:
  /// **'Coupled set received'**
  String get msgSetReceived;

  /// No description provided for @msgSyncUnreachable.
  ///
  /// In en, this message translates to:
  /// **'No coupled phone reachable on this Wi-Fi'**
  String get msgSyncUnreachable;

  /// No description provided for @msgSyncFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync failed'**
  String get msgSyncFailed;

  /// No description provided for @msgUncoupled.
  ///
  /// In en, this message translates to:
  /// **'Set uncoupled'**
  String get msgUncoupled;

  /// No description provided for @textConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'Changes on both devices'**
  String get textConflictTitle;

  /// No description provided for @textConflictBody.
  ///
  /// In en, this message translates to:
  /// **'Another phone changed this set while it was changed here too. Overwrite your changes with theirs, or uncouple this set to keep yours?'**
  String get textConflictBody;

  /// No description provided for @buttonOverwriteMine.
  ///
  /// In en, this message translates to:
  /// **'Overwrite my changes'**
  String get buttonOverwriteMine;

  /// No description provided for @tooltipCoupled.
  ///
  /// In en, this message translates to:
  /// **'Coupled set'**
  String get tooltipCoupled;

  /// No description provided for @tooltipChangesAvailable.
  ///
  /// In en, this message translates to:
  /// **'Changes available – pull down to update'**
  String get tooltipChangesAvailable;

  /// No description provided for @tooltipConflict.
  ///
  /// In en, this message translates to:
  /// **'Conflicting changes'**
  String get tooltipConflict;

  /// No description provided for @textReceiving.
  ///
  /// In en, this message translates to:
  /// **'Receiving set… {percent} %'**
  String textReceiving(int percent);

  /// No description provided for @msgSyncModified.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 card modified} other{{count} cards modified}}'**
  String msgSyncModified(int count);

  /// No description provided for @msgSyncAdded.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 card added} other{{count} cards added}}'**
  String msgSyncAdded(int count);

  /// No description provided for @msgSyncDeleted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 card deleted} other{{count} cards deleted}}'**
  String msgSyncDeleted(int count);

  /// No description provided for @msgSyncUpdated.
  ///
  /// In en, this message translates to:
  /// **'Set updated'**
  String get msgSyncUpdated;

  /// No description provided for @msgSyncFiles.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 audio file received} other{{count} audio files received}}'**
  String msgSyncFiles(int count);

  /// No description provided for @cardTrackCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 track} other{{count} tracks}}'**
  String cardTrackCount(int count);

  /// No description provided for @setCardCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 card} other{{count} cards}}'**
  String setCardCount(int count);

  /// No description provided for @titleShowCardId.
  ///
  /// In en, this message translates to:
  /// **'Show card ID'**
  String get titleShowCardId;

  /// No description provided for @textShowCardIdDescription.
  ///
  /// In en, this message translates to:
  /// **'Shows a short ID under each card in the card list.'**
  String get textShowCardIdDescription;

  /// No description provided for @tooltipAddVirtualCard.
  ///
  /// In en, this message translates to:
  /// **'Add a virtual card'**
  String get tooltipAddVirtualCard;

  /// No description provided for @textVirtualCard.
  ///
  /// In en, this message translates to:
  /// **'Virtual'**
  String get textVirtualCard;

  /// No description provided for @textLinkCardWaiting.
  ///
  /// In en, this message translates to:
  /// **'Hold an NFC tag to the phone'**
  String get textLinkCardWaiting;

  /// No description provided for @snackbarCardLinked.
  ///
  /// In en, this message translates to:
  /// **'Card linked with the NFC tag'**
  String get snackbarCardLinked;

  /// No description provided for @textTagInUse.
  ///
  /// In en, this message translates to:
  /// **'This NFC tag already belongs to “{name}”. Try another one.'**
  String textTagInUse(String name);

  /// No description provided for @kidsModeVirtualOnlyTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch controls to “Screen”?'**
  String get kidsModeVirtualOnlyTitle;

  /// No description provided for @kidsModeVirtualOnlyBody.
  ///
  /// In en, this message translates to:
  /// **'Only virtual cards have audio in this set. In Kids Mode, they can only be played from the card list, which needs the “Screen” controls.'**
  String get kidsModeVirtualOnlyBody;

  /// No description provided for @kidsModeVirtualOnlyConfirm.
  ///
  /// In en, this message translates to:
  /// **'Switch and start'**
  String get kidsModeVirtualOnlyConfirm;

  /// No description provided for @textLinkCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Link to an NFC tag'**
  String get textLinkCardTitle;

  /// No description provided for @textLinkCardKeeps.
  ///
  /// In en, this message translates to:
  /// **'The tag will then play this card. Its audio stays as it is.'**
  String get textLinkCardKeeps;

  /// No description provided for @snackbarLinkNeedsNfc.
  ///
  /// In en, this message translates to:
  /// **'Linking needs NFC. Turn it on in your phone\'s settings, if it has NFC.'**
  String get snackbarLinkNeedsNfc;

  /// No description provided for @textUnlinkCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove the NFC tag?'**
  String get textUnlinkCardTitle;

  /// No description provided for @textUnlinkCardBody.
  ///
  /// In en, this message translates to:
  /// **'The tag will no longer play this card. The card stays as a virtual card with all its audio, and you can link a tag again at any time.'**
  String get textUnlinkCardBody;

  /// No description provided for @buttonUnlinkCard.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get buttonUnlinkCard;

  /// No description provided for @snackbarCardUnlinked.
  ///
  /// In en, this message translates to:
  /// **'NFC tag removed, the card is now virtual'**
  String get snackbarCardUnlinked;

  /// No description provided for @textCardIsVirtual.
  ///
  /// In en, this message translates to:
  /// **'Virtual card'**
  String get textCardIsVirtual;

  /// No description provided for @textCardHasTag.
  ///
  /// In en, this message translates to:
  /// **'NFC card'**
  String get textCardHasTag;

  /// No description provided for @cardSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Card'**
  String get cardSettingsTitle;

  /// No description provided for @cardTypeCaption.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get cardTypeCaption;

  /// No description provided for @cardTypeNfcShort.
  ///
  /// In en, this message translates to:
  /// **'NFC'**
  String get cardTypeNfcShort;

  /// No description provided for @cardTypeNfcDescription.
  ///
  /// In en, this message translates to:
  /// **'Plays when its tag is held to the phone'**
  String get cardTypeNfcDescription;

  /// No description provided for @cardTypeVirtualDescription.
  ///
  /// In en, this message translates to:
  /// **'Has no tag; kids pick it from the list on the screen'**
  String get cardTypeVirtualDescription;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en', 'es', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
