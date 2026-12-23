import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/entities/charging_cycle.dart';
import '../../domain/entities/charging_prediction.dart';
import '../../domain/entities/charging_session.dart';
import '../widgets/cycle_history_grid.dart';

/// Keeps the Android home screen widget showing the dashboard's top card.
///
/// Home screen widgets cannot host Flutter, so the real [CycleHistoryGrid], in
/// its compact one row form, is drawn to a PNG that the native widget displays. Sessions only change inside
/// the app, so refreshing the image from there keeps it current. The progress
/// fill also changes with the date, so the native widget paints that part over
/// the image and refreshes it every day.
abstract final class ChargingHomeWidget {
  static const _imageKey = 'charging_card';
  static const _progressKey = 'charging_progress';
  static const _androidProvider =
      'com.rubin.chargingtracker.ChargingCardWidgetProvider';
  static const _logChargeHost = 'log';

  /// Roughly a four cell wide widget, so the card keeps its in-app proportions.
  static const double _cardWidth = 360;
  static const double _pixelRatio = 2;

  static final ThemeData _theme = AppTheme.dark;

  static Future<void> _pendingUpdate = Future.value();

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  /// Taps on the widget while the app is already running.
  static Stream<Uri?> get clicks => HomeWidget.widgetClicked;

  /// The tap that started the app, if there was one.
  static Future<Uri?> initialClick() =>
      HomeWidget.initiallyLaunchedFromHomeWidget();

  static bool isLogCharge(Uri? uri) => uri?.host == _logChargeHost;

  /// Redraws the widget. Updates run one at a time so the newest sessions are
  /// always the last ones written, and a failure never reaches the app.
  static void update(List<ChargingSession> sessions) {
    if (!isSupported) {
      return;
    }

    _pendingUpdate = _pendingUpdate.then((_) async {
      try {
        final prediction = ChargingPrediction.fromSessions(sessions);
        final (:image, :track) = await _renderCard(sessions, prediction);
        await HomeWidget.saveFile(_imageKey, image, extension: 'png');
        await HomeWidget.saveWidgetData<String>(
          _progressKey,
          prediction == null || track == null
              ? null
              : _encodeProgress(prediction, track),
        );
        await HomeWidget.updateWidget(qualifiedAndroidName: _androidProvider);
      } catch (error, stackTrace) {
        developer.log(
          'Could not update the home screen widget',
          name: 'ChargingHomeWidget',
          error: error,
          stackTrace: stackTrace,
        );
      }
    });
  }

  /// What the native widget needs to paint the fill for any given day: where
  /// the track is in the image, its colour, and the dates it runs between.
  static String _encodeProgress(ChargingPrediction prediction, Rect track) =>
      jsonEncode({
        'left': track.left * _pixelRatio,
        'top': track.top * _pixelRatio,
        'right': track.right * _pixelRatio,
        'bottom': track.bottom * _pixelRatio,
        'color': _theme.colorScheme.primary.toARGB32(),
        'lastChargeDay': _epochDay(prediction.lastChargedAt),
        'nextChargeDay': _epochDay(prediction.nextChargeDate),
      });

  /// The calendar date as days since 1970, whatever the time zone.
  static int _epochDay(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

  static Widget _buildCard(
    List<ChargingSession> sessions,
    ChargingPrediction? prediction,
  ) => MediaQuery(
    data: const MediaQueryData(
      size: Size(_cardWidth, 1000),
      devicePixelRatio: _pixelRatio,
      textScaler: TextScaler.noScaling,
    ),
    child: Theme(
      data: _theme,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: _cardWidth,
          child: CycleHistoryGrid(
            sessions: sessions,
            cycle: ChargingCycle.fromSessions(sessions),
            prediction: prediction,
            onLogCharge: () {},
            compact: true,
          ),
        ),
      ),
    ),
  );

  /// Draws the card offscreen at its natural height, so the image has no blank
  /// space around it however many rows the card has.
  static Future<({Uint8List image, Rect? track})> _renderCard(
    List<ChargingSession> sessions,
    ChargingPrediction? prediction,
  ) async {
    final boundary = RenderRepaintBoundary();
    final pipelineOwner = PipelineOwner();
    final buildOwner = BuildOwner(focusManager: FocusManager());
    final renderView = RenderView(
      view: ui.PlatformDispatcher.instance.implicitView!,
      child: RenderPositionedBox(
        alignment: Alignment.topCenter,
        child: boundary,
      ),
      configuration: ViewConfiguration(
        logicalConstraints: BoxConstraints.tight(const Size(_cardWidth, 1000)),
        devicePixelRatio: _pixelRatio,
      ),
    );

    pipelineOwner.rootNode = renderView;
    renderView.prepareInitialFrame();

    final root = RenderObjectToWidgetAdapter<RenderBox>(
      container: boundary,
      child: _buildCard(sessions, prediction),
    ).attachToRenderTree(buildOwner);

    try {
      buildOwner
        ..buildScope(root)
        ..finalizeTree();
      pipelineOwner
        ..flushLayout()
        ..flushCompositingBits()
        ..flushPaint();

      final track = _findTrack(root, boundary);
      final image = await boundary.toImage(pixelRatio: _pixelRatio);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null) {
        throw StateError('The card could not be encoded.');
      }
      return (image: bytes.buffer.asUint8List(), track: track);
    } finally {
      RenderObjectToWidgetAdapter<RenderBox>(
        container: boundary,
        child: const SizedBox.shrink(),
      ).attachToRenderTree(buildOwner, root);
      buildOwner
        ..buildScope(root)
        ..finalizeTree();
      buildOwner.focusManager.dispose();
    }
  }

  /// Where the progress track sits in the card. A [GlobalKey] cannot be used, as
  /// those only resolve in the app's own tree and not in this offscreen one.
  static Rect? _findTrack(Element root, RenderObject boundary) {
    Rect? track;
    void visit(Element element) {
      if (track != null) return;
      if (element.widget.key == CycleHistoryGrid.progressTrackKey) {
        final box = element.renderObject! as RenderBox;
        track = box.localToGlobal(Offset.zero, ancestor: boundary) & box.size;
        return;
      }
      element.visitChildren(visit);
    }

    root.visitChildren(visit);
    return track;
  }
}
