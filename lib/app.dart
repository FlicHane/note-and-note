import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/secret_store.dart';
import 'data/sync_config_store.dart';
import 'data/viewport_state_store.dart';
import 'state/board_controller.dart';
import 'state/font_settings_controller.dart';
import 'state/sync_controller.dart';
import 'state/widget_mode_controller.dart';
import 'ui/board_page.dart';
import 'ui/fluent/fluent_theme.dart';

class FlicsThingApp extends StatefulWidget {
  const FlicsThingApp({
    super.key,
    required this.boardController,
    required this.syncController,
    required this.configStore,
    required this.secretStore,
    this.fontSettingsController,
    this.viewportStateStore,
    this.widgetModeController,
    this.initialViewport = const BoardViewportState(),
  });

  final BoardController boardController;
  final SyncController syncController;
  final SyncConfigStore configStore;
  final SecretStore secretStore;
  final FontSettingsController? fontSettingsController;
  final ViewportStateStore? viewportStateStore;
  final WidgetModeController? widgetModeController;
  final BoardViewportState initialViewport;

  @override
  State<FlicsThingApp> createState() => _FlicsThingAppState();
}

class _FlicsThingAppState extends State<FlicsThingApp>
    with WidgetsBindingObserver {
  late final FontSettingsController _fontSettingsController;
  late final bool _ownsFontSettingsController;

  @override
  void initState() {
    super.initState();
    _ownsFontSettingsController = widget.fontSettingsController == null;
    _fontSettingsController =
        widget.fontSettingsController ?? FontSettingsController();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.syncController.onAppResumed();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.syncController.dispose();
    widget.boardController.dispose();
    if (_ownsFontSettingsController) {
      _fontSettingsController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoApp(
      title: "Note and Note",
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: const [
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: FluentTheme.light(),
      builder: (context, child) {
        return ListenableBuilder(
          listenable: _fontSettingsController,
          builder: (context, _) {
            final settings = _fontSettingsController.settings;
            final theme = CupertinoTheme.of(context);
            return MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(settings.fontSize / 15)),
              child: CupertinoTheme(
                data: theme.copyWith(
                  textTheme: theme.textTheme.copyWith(
                    textStyle: theme.textTheme.textStyle.copyWith(
                      fontFamily: settings.fontFamily,
                    ),
                  ),
                ),
                child: DefaultTextStyle.merge(
                  style: TextStyle(fontFamily: settings.fontFamily),
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            );
          },
        );
      },
      home: BoardPage(
        boardController: widget.boardController,
        syncController: widget.syncController,
        configStore: widget.configStore,
        secretStore: widget.secretStore,
        fontSettingsController: _fontSettingsController,
        viewportStateStore: widget.viewportStateStore,
        widgetModeController: widget.widgetModeController,
        initialViewport: widget.initialViewport,
      ),
    );
  }
}
