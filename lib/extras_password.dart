import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:lauti/card_settings.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/onboarding/onboarding_service.dart';
import 'package:lauti/widgets/audio_player_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PasswordListTile extends StatefulWidget {
  final Lauti lauti;
  const PasswordListTile({super.key, required this.lauti});

  @override
  State<PasswordListTile> createState() => _PasswordListTileState();
}

class _PasswordListTileState extends State<PasswordListTile> {
  Future<void> _navigate() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => PasswordSettingsPage(lauti: widget.lauti)),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isSet = widget.lauti.passwordService.isPasswordUserDefined;
    return Material(
      child: InkWell(
        onTap: _navigate,
        child: Padding(
          padding: kSettingsRowPadding,
          child: Row(
            children: [
              SettingsIconAvatar('setting:password', Icons.lock),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.titlePassword,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        overflow: TextOverflow.ellipsis,
                      ),
                      maxLines: 1,
                    ),
                    const SizedBox(height: 6),
                    CardProperty(
                      isSet
                          ? l10n.textPasswordConfigured
                          : l10n.textPasswordNotConfigured,
                      isSet ? Icons.lock : Icons.lock_open,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: kRowChevronGap),
              const RowChevron(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full page used when drilling into the password settings from a page that
/// already has its own back stack (e.g. the Extras page list tile). Wraps
/// [PasswordSettingsBody] in its own [Scaffold]/[LautiAppBar], so a back
/// button is appropriate here.
class PasswordSettingsPage extends StatelessWidget {
  final Lauti lauti;
  const PasswordSettingsPage({super.key, required this.lauti});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: LautiAppBar(title: Text(l10n.titlePassword)),
      body: PasswordSettingsBody(lauti: lauti),
    );
  }
}

/// Password settings content without its own [Scaffold]/app bar, so it can
/// also be shown as one of [LautiHome]'s top-level pages (reached via the
/// navigation drawer), keeping just the hamburger icon instead of a back
/// button.
class PasswordSettingsBody extends StatefulWidget {
  final Lauti lauti;
  const PasswordSettingsBody({super.key, required this.lauti});

  @override
  State<PasswordSettingsBody> createState() => _PasswordSettingsBodyState();
}

class _PasswordSettingsBodyState extends State<PasswordSettingsBody> {
  void _onPasswordChanged() => setState(() {});

  @override
  void initState() {
    super.initState();
    widget.lauti.passwordService.onPasswordChanged(_onPasswordChanged);
  }

  @override
  void dispose() {
    widget.lauti.passwordService.offPasswordChanged(_onPasswordChanged);
    if (widget.lauti.passwordService.mode == PasswordMode.edit) {
      widget.lauti.passwordService.rollback();
    }
    super.dispose();
  }

  void _onEdit() {
    widget.lauti.passwordService.edit();
    setState(() {});
  }

  void _onCancel() {
    widget.lauti.passwordService.rollback();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isEditing = widget.lauti.passwordService.mode == PasswordMode.edit;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LautiEmptyState(
        imageAsset: 'assets/images/SetPassword.png',
        message: l10n.descriptionPassword,
        // The buttons show 1-2-3-4, which looks like a chosen code.
        header: isEditing || widget.lauti.passwordService.isPasswordUserDefined
            ? null
            : Padding(
                key: const ValueKey('passwordDefaultNote'),
                padding: const EdgeInsets.all(16),
                child: LautiStatusBanner(
                  icon: Icons.info_outline,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  label: l10n.textPasswordDefaultNote,
                ),
              ),
        child: PasswordButtonWidget(lauti: widget.lauti),
      ),
      bottomNavigationBar: AudioPlayerBar(lauti: widget.lauti),
      floatingActionButton: FloatingActionButton.extended(
        key:
            ValueKey(isEditing ? 'password_card_cancel' : 'password_card_edit'),
        icon: Icon(isEditing ? Icons.close : Icons.edit),
        label: Text(isEditing ? l10n.buttonTextCancel : l10n.buttonTextEdit),
        onPressed: isEditing ? _onCancel : _onEdit,
      ),
    );
  }
}

enum PasswordMode { edit, display, kids }

class PasswordButtonWidget extends StatefulWidget {
  final Color? backgroundColor;
  final Lauti lauti;
  const PasswordButtonWidget(
      {super.key, this.backgroundColor, required this.lauti});

  @override
  State<PasswordButtonWidget> createState() => _PasswordButtonWidgetState();
}

class _PasswordButtonWidgetState extends State<PasswordButtonWidget> {
  void _onTap(int index) {
    widget.lauti.passwordService.addToPassword(index);

    //widget.lauti.testCardAttached(DateTime.now().toString());
    setState(() {});
  }

  String _getNumber(int buttonIndex) {
    if (widget.lauti.passwordService.mode == PasswordMode.kids) {
      return '';
    }
    int indexOfNumber =
        widget.lauti.passwordService.password.indexOf(buttonIndex);
    if (indexOfNumber == -1) {
      return '';
    }
    return (indexOfNumber + 1).toString();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Row(
        children: [
          const Spacer(),
          ...List.generate(4, (index) {
            return PasswordButton(
              lauti: widget.lauti,
              key: ValueKey('password_button_$index'),
              number: _getNumber(index),
              onTap: () => _onTap(index),
              backgroundColor: widget.backgroundColor,
            );
          }),
          const Spacer(),
        ],
      ),
    );
  }
}

class PasswordButton extends StatelessWidget {
  final Function() onTap;
  final Lauti lauti;
  final String number;
  final Color? backgroundColor;
  const PasswordButton(
      {super.key,
      required this.lauti,
      required this.number,
      required this.onTap,
      this.backgroundColor});

  @override
  Widget build(BuildContext context) {
    backgroundColor ?? Theme.of(context).colorScheme.primaryContainer;
    return Container(
        margin: EdgeInsets.only(left: 4, right: 4, top: 8, bottom: 8),
        child: ElevatedButton(
          onPressed: onTap, //SetOperations.stopKidsMode,
          style: ElevatedButton.styleFrom(
            splashFactory: lauti.passwordService.mode == PasswordMode.kids
                ? NoSplash.splashFactory
                : null,
            backgroundColor:
                backgroundColor, //const Color.fromARGB(255, 53, 53, 53), // background color
            shape: CircleBorder(), // makes the button round
            padding: EdgeInsets.all(20),
          ),
          child: Text(number), // you can put any child widget here
        ));
  }
}

class PasswordService {
  final Lauti lauti;
  static final List<int> _initialPassword = [];

  /// The lock beginners get out of the box: the four buttons in left-to-right
  /// order. Used until the user sets their own code.
  static const List<int> _defaultPassword = [0, 1, 2, 3];

  static List<int> _password = _initialPassword;
  static List<int> _passwordTransient = _initialPassword;

  /// `false` while [_password] is still [_defaultPassword] (nothing stored yet).
  static bool _isUserDefined = false;

  static Function()? _passwordChangedCallback;
  static Preferences? _core;
  DateTime _lastSuccessfulPasswordButtonTap = DateTime.now();

  PasswordMode _mode = PasswordMode.display;
  PasswordMode get mode {
    return _mode;
  }

  PasswordService({required this.lauti});

  bool isSaveAllowed() {
    return [4].contains(_passwordTransient.length);
  }

  bool isSwitchTabsAllowed() {
    return _mode != PasswordMode.edit;
  }

  void edit() {
    _resetTransientPassword();
    _mode = PasswordMode.edit;
  }

  void kids() {
    _resetTransientPassword();
    _mode = PasswordMode.kids;
  }

  void display() {
    _resetTransientPassword();
    _mode = PasswordMode.display;
  }

  void _resetTransientPassword({DateTime? lastSuccessfulTap}) {
    if (lastSuccessfulTap != null &&
        lastSuccessfulTap != _lastSuccessfulPasswordButtonTap) {
      return;
    }
    _passwordTransient = [];
  }

  void _solvePasswordInKidsMode(int buttonIndex) {
    int currentIndex = _passwordTransient.length;
    if (buttonIndex != _password[currentIndex]) {
      _resetTransientPassword();
    }
    _lastSuccessfulPasswordButtonTap = DateTime.now();
    final dt = _lastSuccessfulPasswordButtonTap;
    Future.delayed(Duration(seconds: 1),
        () => _resetTransientPassword(lastSuccessfulTap: dt));
    _passwordTransient.add(buttonIndex);

    if (ListEquality<int>().equals(_password, _passwordTransient)) {
      _mode = PasswordMode.display;
      lauti.setMode(LautiMode.parent);
      unawaited(OnboardingService.instance.markKidsModeCompleted());
    }
  }

  List<int> get password {
    if (_mode == PasswordMode.edit) {
      return _passwordTransient;
    }
    return _password;
  }

  List<int> get initialPassword {
    return _initialPassword;
  }

  void addToPassword(int buttonIndex) {
    switch (_mode) {
      case PasswordMode.edit:
        if (_passwordTransient.contains(buttonIndex)) {
          return;
        }
        _passwordTransient.add(buttonIndex);
        _passwordChangedCallback?.call();
        if (_passwordTransient.length == 4) {
          save();
        }
        break;
      case PasswordMode.kids:
        _solvePasswordInKidsMode(buttonIndex);
        break;
      default:
        break;
    }
  }

  static Future<void> initialize({Preferences? core}) async {
    _core = core ??= Preferences();
    await _loadPassword();
    return;
  }

  static Future<void> _loadPassword() async {
    List<String>? pwd = await _core!.getStringList('password');
    if (pwd != null && pwd.isNotEmpty) {
      _password = pwd.map(int.parse).toList();
      _isUserDefined = true;
    } else {
      _password = List<int>.from(_defaultPassword);
      _isUserDefined = false;
    }
  }

  /// Whether the user has set their own code. `false` means the default
  /// left-to-right lock is still in effect.
  bool get isPasswordUserDefined => _isUserDefined;

  void save() {
    _password = _passwordTransient;
    _passwordTransient = [];
    _isUserDefined = true;
    _save();
    _mode = PasswordMode.display;
  }

  void rollback() {
    _resetTransientPassword();
    _mode = PasswordMode.display;
  }

  Future<void> _save() async {
    _core!
        .setStringList('password', _password.map((n) => n.toString()).toList());
  }

  void onPasswordChanged(Function() callback) {
    _passwordChangedCallback = callback;
  }

  /// Unregisters [callback] if it is still the active one (a newer page may
  /// already have replaced it).
  void offPasswordChanged(Function() callback) {
    if (_passwordChangedCallback == callback) _passwordChangedCallback = null;
  }
}

class Preferences {
  static final Preferences _instance = Preferences._();
  Preferences._();
  factory Preferences() {
    return _instance;
  }

  Future<void> setStringList(String preference, List<String> value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(preference, value);
  }

  Future<List<String>?> getStringList(String preference) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(preference);
  }
}
