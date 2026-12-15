import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/messages.dart';
import '../../../app/routes.dart';
import '../../../core/imaging/render_geometry.dart';
import '../../../core/units/unit_preference.dart';
import '../../export/data/render_service.dart';
import '../../export/domain/export_options.dart';
import '../../export/ui/export_sheet.dart' show downloadingOriginal;
import '../../photo_viewer/photo_page.dart' show PhotoMissingNotice;
import '../../photos/data/image_providers.dart';
import '../../photos/data/image_renderer.dart';
import '../../photos/domain/project_image.dart';
import '../../projects/data/project_providers.dart';
import '../../projects/domain/project.dart';
import '../../sync/data/blob_availability.dart';
import '../../sync/data/sync_providers.dart';
import '../../view_aids/data/view_aids_providers.dart';
import '../../view_aids/domain/view_aids.dart';
import '../data/print_service.dart';
import '../data/print_settings_store.dart';
import '../domain/paper_size.dart';
import '../domain/print_layout.dart';
import '../domain/print_settings.dart';
import '../domain/print_sheets.dart';
import 'print_sheet_painter.dart';

/// How big the picture prints (m5-design §3.2).
enum PrintSizeMode { trueSize, custom, fitToPage }

/// Print setup (m5-design §3): options on the left, the pages on the right,
/// Save PDF… and Print… below the options.
class PrintScreen extends ConsumerWidget {
  const PrintScreen({
    super.key,
    required this.projectId,
    required this.imageId,
  });

  final String projectId;
  final String imageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.watch(projectProvider(projectId)).value;
    final image = ref
        .watch(projectImagesProvider(projectId))
        .value
        ?.where((i) => i.id == imageId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () => context.go(Routes.photo(projectId, imageId)),
        ),
        title: const Text('Print setup'),
      ),
      body: project == null || image == null
          ? const Center(child: CircularProgressIndicator())
          : _PrintSetup(
              key: ValueKey(image.id),
              project: project,
              image: image,
            ),
    );
  }
}

class _PrintSetup extends ConsumerStatefulWidget {
  const _PrintSetup({super.key, required this.project, required this.image});

  final Project project;
  final ProjectImage image;

  @override
  ConsumerState<_PrintSetup> createState() => _PrintSetupState();
}

enum _Item { grid, tone, compare }

class _PrintSetupState extends ConsumerState<_PrintSetup> {
  PrintSizeMode? _mode;
  PrintSettings? _settings;

  /// Custom size: the picture's width, in inches.
  double? _customWidth;

  /// Left out of each side, in inches (§3.2); none each time it opens.
  var _edges = PrintEdges.none;
  final _unchecked = <_Item>{};
  var _busy = false;

  /// Counts Print and Save runs, so a cancelled one's result is dropped.
  var _run = 0;

  ui.Image? _picture;
  String? _pictureFor;
  var _pictureGeneration = 0;

  final _widthField = TextEditingController();
  final _heightField = TextEditingController();
  final _widthFocus = FocusNode();
  final _heightFocus = FocusNode();

  ProjectImage get _image => widget.image;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _widthFocus.addListener(() => _syncFields(force: !_widthFocus.hasFocus));
    _heightFocus.addListener(() => _syncFields(force: !_heightFocus.hasFocus));
  }

  @override
  void dispose() {
    _widthField.dispose();
    _heightField.dispose();
    _widthFocus.dispose();
    _heightFocus.dispose();
    _picture?.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final unit = ref.read(preferredLengthUnitProvider);
    final settings = await ref.read(printSettingsStoreProvider).read(unit);
    if (mounted) setState(() => _settings = settings);
  }

  void _changeSettings(PrintSettings settings) {
    setState(() => _settings = settings);
    unawaited(ref.read(printSettingsStoreProvider).write(settings));
  }

  // --- Geometry ---

  PhysicalSize? get _canvas => switch (widget.project.size) {
    final PhysicalSize s => s,
    _ => null,
  };

  /// The unit sizes are shown in: the project's, else the app's.
  LengthUnit get _sizeUnit =>
      _canvas?.unit ?? ref.watch(preferredLengthUnitProvider);

  /// The edited photo's width ÷ height.
  double get _aspect {
    final (w, h) = RenderPlan.forEdits(
      sourceWidth: _image.width,
      sourceHeight: _image.height,
      edits: _image.edits,
      maxLongEdge: 1 << 20,
    ).outputSize;
    return w / h;
  }

  PrintSizeMode get _effectiveMode =>
      _mode ??
      (_canvas != null ? PrintSizeMode.trueSize : PrintSizeMode.fitToPage);

  /// True size (§3.2), in inches.
  (double, double)? get _trueSize {
    final c = _canvas;
    if (c == null) return null;
    return PrintLayout.trueSize(
      _aspect,
      PrintSettings.toInches(c.width, c.unit),
      PrintSettings.toInches(c.height, c.unit),
    );
  }

  /// The photo's proportions differ from the canvas's by more than 2%.
  bool get _canvasMismatch {
    final c = _canvas;
    if (c == null) return false;
    final canvasAspect = _aspect >= 1
        ? math.max(c.width, c.height) / math.min(c.width, c.height)
        : math.min(c.width, c.height) / math.max(c.width, c.height);
    return (_aspect / canvasAspect - 1).abs() > 0.02;
  }

  double get _defaultCustomWidth {
    final t = _trueSize;
    if (t != null) return t.$1;
    final long = _sizeUnit == LengthUnit.inches ? 8.0 : 20 / 2.54;
    return _aspect >= 1 ? long : long * _aspect;
  }

  double get _customW => _customWidth ?? _defaultCustomWidth;

  PrintLayout _layout(PrintSettings settings) => switch (_effectiveMode) {
    PrintSizeMode.fitToPage => PrintLayout.fitToPage(_aspect, settings),
    PrintSizeMode.trueSize => PrintLayout.of(
      pictureWidth: _trueSize!.$1,
      pictureHeight: _trueSize!.$2,
      settings: settings,
      edges: _edges,
    ),
    PrintSizeMode.custom => PrintLayout.of(
      pictureWidth: _customW,
      pictureHeight: _customW / _aspect,
      settings: settings,
      edges: _edges,
    ),
  };

  // --- Custom size fields ---

  String _fmt(double inches) => PrintSheets.formatLength(inches, _sizeUnit);

  void _syncFields({bool force = false}) {
    if (force || !_widthFocus.hasFocus) {
      _widthField.text = _fmt(_customW);
    }
    if (force || !_heightFocus.hasFocus) {
      _heightField.text = _fmt(_customW / _aspect);
    }
  }

  void _onWidthTyped(String text) {
    final v = double.tryParse(text);
    if (v == null || v <= 0) return;
    setState(
      () => _customWidth = _clampWidth(PrintSettings.toInches(v, _sizeUnit)),
    );
    _syncFields();
  }

  void _onHeightTyped(String text) {
    final v = double.tryParse(text);
    if (v == null || v <= 0) return;
    setState(
      () => _customWidth = _clampWidth(
        PrintSettings.toInches(v, _sizeUnit) * _aspect,
      ),
    );
    _syncFields();
  }

  /// Between 1 in and 200 in on the longer side.
  double _clampWidth(double width) {
    final long = _aspect >= 1 ? width : width / _aspect;
    final clamped = long.clamp(1.0, 200.0);
    return _aspect >= 1 ? clamped : clamped * _aspect;
  }

  // --- Include ---

  ExportOptions? _baseOptions() {
    final prefs = ref.watch(viewPrefsProvider(_image.projectId)).value;
    if (prefs == null) return null;
    final aids = ref.watch(viewAidsStateProvider(_image.projectId));
    return ExportOptions.fromAids(
      aids,
      prefs,
      size: widget.project.size,
      compareWith: ref.watch(compareTargetProvider(_image))?.overlay,
    );
  }

  ExportOptions _options(ExportOptions base) => base.without(
    grid: _unchecked.contains(_Item.grid),
    tone: _unchecked.contains(_Item.tone),
    compare: _unchecked.contains(_Item.compare),
  );

  // --- The picture for the preview ---

  /// The preview shows the same render the PDF uses, scaled down; the plain
  /// photo's preview stands in until it's ready (§3.6).
  void _loadPicture(ExportOptions options, {required bool original}) {
    final key = '${_image.id}:${options.cacheKey}:$original';
    if (_pictureFor == key) return;
    _pictureFor = key;
    final generation = ++_pictureGeneration;
    Future<void> show(Future<File> file) async {
      try {
        final bytes = await (await file).readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: 1600);
        final image = (await codec.getNextFrame()).image;
        if (!mounted || generation != _pictureGeneration) {
          image.dispose();
          return;
        }
        setState(() {
          _picture?.dispose();
          _picture = image;
        });
      } on Object catch (e) {
        debugPrint('Print preview picture failed: $e');
      }
    }

    if (_picture == null) {
      unawaited(show(ref.read(imageRendererProvider).preview(_image)));
    }
    if (original) {
      unawaited(show(ref.read(renderServiceProvider).export(_image, options)));
    }
  }

  // --- Output ---

  String get _pdfName {
    final name = widget.project.name
        .replaceAll(RegExp(r'[/\\:*?"<>|]'), '-')
        .trim();
    return '${name.isEmpty ? 'Filbert' : name} print.pdf';
  }

  Future<void> _output(
    ExportOptions options,
    PrintLayout layout,
    PrintSettings settings, {
    required bool print,
  }) async {
    final navigator = rootNavigator(context);
    final service = ref.read(printServiceProvider);
    final sheetCount = layout.sheetCount(overview: settings.overview);
    if (layout.exceedsLimit(overview: settings.overview)) {
      final go = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(
            'This print needs $sheetCount pages. '
            '${print ? 'Print' : 'Save'} anyway?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(print ? 'Print' : 'Save'),
            ),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    String? location;
    if (!print) {
      location = await service.choosePdfLocation(_pdfName);
      if (location == null || !mounted) return;
    }
    final run = ++_run;
    setState(() => _busy = true);
    // Cancel starts a new run; this one's result is then dropped.
    bool cancelled() => !mounted || run != _run;
    Uint8List pdf;
    try {
      final file = await ref
          .read(renderServiceProvider)
          .export(_image, options);
      if (cancelled()) return;
      final jpeg = await file.readAsBytes();
      if (cancelled()) return;
      final sheets = PrintSheets.of(
        layout,
        unit: _effectiveMode == PrintSizeMode.fitToPage
            ? settings.unit
            : _sizeUnit,
        overview: settings.overview,
        projectName: widget.project.name,
        paperLabel: settings.paper.label,
      );
      pdf = await ref.read(printPdfBuildProvider)(
        sheets: sheets.sheets,
        jpeg: jpeg,
        pictureWidth: layout.pictureWidth,
        pictureHeight: layout.pictureHeight,
        title: widget.project.name,
      );
    } on Object catch (e) {
      if (cancelled()) return;
      debugPrint('Preparing pages failed: $e');
      setState(() => _busy = false);
      await showMessage(navigator, "Couldn't prepare the pages.");
      return;
    }
    if (cancelled()) return;
    setState(() => _busy = false);
    try {
      if (print) {
        await service.printPdf(
          pdf,
          name: _pdfName,
          paperWidth: layout.paperWidth,
          paperHeight: layout.paperHeight,
        );
      } else {
        await service.savePdf(pdf, location!);
      }
    } on Object catch (e) {
      debugPrint('${print ? 'Print' : 'Save PDF'} failed: $e');
      await showMessage(
        navigator,
        print ? "Couldn't open the print dialog." : "Couldn't save the PDF.",
      );
    }
  }

  /// Stops waiting for the pages (§5.2). The render and the PDF build go on
  /// in the background and are dropped.
  void _cancel() => setState(() {
    _run++;
    _busy = false;
  });

  // --- Build ---

  @override
  Widget build(BuildContext context) {
    final settings =
        _settings ??
        PrintSettings.defaults(ref.watch(preferredLengthUnitProvider));
    final base = _baseOptions();
    final layout = _layout(settings);
    final availability = ref
        .watch(blobAvailabilityProvider(_image.blobId, _image.mimeType))
        .value;
    final waitingFor =
        availability == null || availability == BlobAvailability.original
        ? null
        : availability;
    if (waitingFor != null && waitingFor != BlobAvailability.missing) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => ref.read(blobDownloaderProvider).prioritize(_image.blobId),
      );
    }
    final options = base == null ? null : _options(base);
    if (options != null) {
      _loadPicture(options, original: waitingFor == null);
    }
    final ready = options != null && waitingFor == null && !_busy;

    final optionsColumn = _OptionsColumn(
      children: [
        ..._sizeSection(layout, settings),
        const SizedBox(height: 20),
        ..._paperSection(layout, settings),
        if (base != null) ..._includeSection(base),
        const SizedBox(height: 20),
        if (waitingFor != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              waitingFor == BlobAvailability.missing
                  ? PhotoMissingNotice.text
                  : downloadingOriginal,
            ),
          ),
        if (_busy) ...[
          Row(
            children: [
              const Expanded(child: Text('Preparing pages…')),
              TextButton(
                key: const ValueKey('print-cancel'),
                onPressed: _cancel,
                child: const Text('Cancel'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const LinearProgressIndicator(),
        ] else
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('print-save-pdf'),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('Save PDF…'),
                  onPressed: ready
                      ? () => _output(options, layout, settings, print: false)
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('print-print'),
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Print…'),
                  onPressed: ready
                      ? () => _output(options, layout, settings, print: true)
                      : null,
                ),
              ),
            ],
          ),
      ],
    );

    final sheets = PrintSheets.of(
      layout,
      unit: _effectiveMode == PrintSizeMode.fitToPage
          ? settings.unit
          : _sizeUnit,
      overview: settings.overview,
      projectName: widget.project.name,
      paperLabel: settings.paper.label,
    );
    final preview = _Preview(layout: layout, sheets: sheets, picture: _picture);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          return ListView(
            children: [
              SizedBox(height: 360, child: preview),
              optionsColumn,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 340,
              child: SingleChildScrollView(child: optionsColumn),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: preview),
          ],
        );
      },
    );
  }

  List<Widget> _sizeSection(PrintLayout layout, PrintSettings settings) {
    final theme = Theme.of(context);
    final mode = _effectiveMode;
    final unit = mode == PrintSizeMode.fitToPage ? settings.unit : _sizeUnit;
    final code = unit.code;
    final printed =
        '${PrintSheets.formatLength(layout.printedWidth, unit)} × '
        '${PrintSheets.formatLength(layout.printedHeight, unit)} $code';
    final whole =
        '${PrintSheets.formatLength(layout.pictureWidth, unit)} × '
        '${PrintSheets.formatLength(layout.pictureHeight, unit)} $code';
    final pages = layout.isTiled
        ? '${layout.tileCount} pages, ${layout.rows} × ${layout.cols}'
              '${settings.overview ? ', plus the overview' : ''}'
        : '1 page';
    final edges = layout.edges;
    final sizeLine = edges.isNone
        ? 'Prints $printed · $pages'
        : edges.isEven
        ? 'Prints $printed of $whole '
              '(${PrintSheets.formatLength(edges.top, unit)} $code left out on '
              'each side) · $pages'
        : 'Prints $printed of $whole '
              '(left out: ${PrintSheets.describeEdges(edges, unit)}) · $pages';
    final edgeStep = PrintSettings.step(_sizeUnit);
    final edgeLimit = PrintSettings.toInches(
      _sizeUnit == LengthUnit.inches ? 2 : 5,
      _sizeUnit,
    );
    // Each side: at most 2 in / 5 cm, and leaving 1 in with the opposite
    // side's.
    double maxFor(double size, double opposite) => math.max(
      0.0,
      math.min(edgeLimit, size - PrintLayout.minPrinted - opposite),
    );
    Widget edgeStepper(
      String side,
      double value,
      double max,
      PrintEdges Function(double v) change,
    ) => _Stepper(
      key: ValueKey('print-edge-${side.toLowerCase()}'),
      label: side,
      indent: true,
      value: PrintSettings.fromInches(value, _sizeUnit),
      unit: _sizeUnit,
      step: edgeStep,
      min: 0,
      max: PrintSettings.fromInches(max, _sizeUnit),
      onChanged: (v) =>
          setState(() => _edges = change(PrintSettings.toInches(v, _sizeUnit))),
    );
    final w = layout.pictureWidth, h = layout.pictureHeight;
    return [
      Text('Size', style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      SegmentedButton<PrintSizeMode>(
        key: const ValueKey('print-size-mode'),
        showSelectedIcon: false,
        segments: [
          if (_canvas != null)
            const ButtonSegment(
              value: PrintSizeMode.trueSize,
              label: Text('True size'),
            ),
          const ButtonSegment(
            value: PrintSizeMode.custom,
            label: Text('Custom'),
          ),
          const ButtonSegment(
            value: PrintSizeMode.fitToPage,
            label: Text('Fit to page'),
          ),
        ],
        selected: {mode},
        onSelectionChanged: (s) {
          setState(() => _mode = s.single);
          if (s.single == PrintSizeMode.custom) _syncFields(force: true);
        },
      ),
      if (mode == PrintSizeMode.custom) ...[
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('print-width'),
                controller: _widthField,
                focusNode: _widthFocus,
                decoration: InputDecoration(
                  labelText: 'Width',
                  suffixText: _sizeUnit.code,
                  isDense: true,
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                onChanged: _onWidthTyped,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text('×'),
            ),
            Expanded(
              child: TextField(
                key: const ValueKey('print-height'),
                controller: _heightField,
                focusNode: _heightFocus,
                decoration: InputDecoration(
                  labelText: 'Height',
                  suffixText: _sizeUnit.code,
                  isDense: true,
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                onChanged: _onHeightTyped,
              ),
            ),
          ],
        ),
      ],
      if (mode != PrintSizeMode.fitToPage) ...[
        const SizedBox(height: 8),
        const Text('Leave out edges'),
        edgeStepper(
          'Top',
          edges.top,
          maxFor(h, edges.bottom),
          (v) => _edges.copyWith(top: v),
        ),
        edgeStepper(
          'Bottom',
          edges.bottom,
          maxFor(h, edges.top),
          (v) => _edges.copyWith(bottom: v),
        ),
        edgeStepper(
          'Left',
          edges.left,
          maxFor(w, edges.right),
          (v) => _edges.copyWith(left: v),
        ),
        edgeStepper(
          'Right',
          edges.right,
          maxFor(w, edges.left),
          (v) => _edges.copyWith(right: v),
        ),
      ],
      const SizedBox(height: 8),
      Text(sizeLine, key: const ValueKey('print-size-line')),
      if (mode == PrintSizeMode.trueSize && _canvasMismatch)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            "Crop to the project's size for an exact fit.",
            style: theme.textTheme.bodySmall,
          ),
        ),
    ];
  }

  List<Widget> _paperSection(PrintLayout layout, PrintSettings settings) {
    final theme = Theme.of(context);
    final unit = settings.unit;
    final sheets = PrintSheets.of(
      layout,
      unit: unit,
      overview: settings.overview,
      projectName: '',
      paperLabel: '',
    );
    final noRuler =
        !sheets.rulerOnTiles && !(settings.overview && layout.isTiled);
    return [
      Text('Paper', style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      DropdownButtonFormField<PaperSize>(
        key: const ValueKey('print-paper'),
        initialValue: settings.paper,
        isExpanded: true,
        decoration: const InputDecoration(isDense: true),
        items: [
          for (final p in PaperSize.values)
            DropdownMenuItem(
              value: p,
              child: Text(p.menuLabel, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (p) {
          if (p != null) _changeSettings(settings.copyWith(paper: p));
        },
      ),
      const SizedBox(height: 12),
      SegmentedButton<PrintOrientation>(
        key: const ValueKey('print-orientation'),
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: PrintOrientation.auto, label: Text('Auto')),
          ButtonSegment(
            value: PrintOrientation.portrait,
            label: Text('Portrait'),
          ),
          ButtonSegment(
            value: PrintOrientation.landscape,
            label: Text('Landscape'),
          ),
        ],
        selected: {settings.orientation},
        onSelectionChanged: (s) =>
            _changeSettings(settings.copyWith(orientation: s.single)),
      ),
      const SizedBox(height: 8),
      _Stepper(
        key: const ValueKey('print-margin'),
        label: 'Margins',
        value: settings.margin,
        unit: unit,
        step: PrintSettings.step(unit),
        min: PrintSettings.minMargin(unit),
        max: PrintSettings.maxMargin(unit),
        onChanged: (v) => _changeSettings(settings.copyWith(margin: v)),
      ),
      if (layout.isTiled) ...[
        _Stepper(
          key: const ValueKey('print-overlap'),
          label: 'Overlap',
          value: settings.overlap,
          unit: unit,
          step: PrintSettings.step(unit),
          min: 0,
          max: PrintSettings.maxOverlap(unit),
          onChanged: (v) => _changeSettings(settings.copyWith(overlap: v)),
        ),
        CheckboxListTile(
          key: const ValueKey('print-overview'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Overview page'),
          value: settings.overview,
          onChanged: (on) =>
              _changeSettings(settings.copyWith(overview: on ?? true)),
        ),
      ],
      if (noRuler)
        Text(
          'Margins too small for the ruler.',
          style: theme.textTheme.bodySmall,
        ),
    ];
  }

  List<Widget> _includeSection(ExportOptions base) {
    final items = [
      if (base.grid != null) (_Item.grid, 'Grid'),
      if (base.tone != ToneAid.none)
        (
          _Item.tone,
          switch (base.tone) {
            ToneAid.gray => 'Gray',
            ToneAid.valueBands => 'Values (${base.bands} bands)',
            ToneAid.colors => 'Colors (${base.colors} colors)',
            ToneAid.none => '',
          },
        ),
      if (base.compareWith != null) (_Item.compare, 'Compare overlay'),
    ];
    if (items.isEmpty) return const [];
    return [
      const SizedBox(height: 20),
      Text('Include', style: Theme.of(context).textTheme.titleSmall),
      for (final (item, label) in items)
        CheckboxListTile(
          key: ValueKey('print-include-${item.name}'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(label),
          value: !_unchecked.contains(item),
          onChanged: _busy
              ? null
              : (on) => setState(
                  () => on == true
                      ? _unchecked.remove(item)
                      : _unchecked.add(item),
                ),
        ),
    ];
  }
}

class _OptionsColumn extends StatelessWidget {
  const _OptionsColumn({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// A length with − and + buttons, in [unit] and steps of [step].
class _Stepper extends StatelessWidget {
  const _Stepper({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    required this.step,
    required this.min,
    required this.max,
    required this.onChanged,
    this.indent = false,
  });

  final String label;
  final bool indent;
  final double value;
  final LengthUnit unit;
  final double step;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  double _snap(double v) =>
      ((v / step).round() * step).clamp(min, max).toDouble();

  @override
  Widget build(BuildContext context) {
    final shown = PrintSheets.formatLength(
      PrintSettings.toInches(value, unit),
      unit,
    );
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: indent ? 16 : 0),
            child: Text(label),
          ),
        ),
        IconButton(
          tooltip: 'Less',
          icon: const Icon(Icons.remove),
          onPressed: value > min + 1e-9
              ? () => onChanged(_snap(value - step))
              : null,
        ),
        SizedBox(
          width: 64,
          child: Text('$shown ${unit.code}', textAlign: TextAlign.center),
        ),
        IconButton(
          tooltip: 'More',
          icon: const Icon(Icons.add),
          onPressed: value < max - 1e-9
              ? () => onChanged(_snap(value + step))
              : null,
        ),
      ],
    );
  }
}

/// The pages as they will be assembled (§3.6), the overview first.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.layout,
    required this.sheets,
    required this.picture,
  });

  final PrintLayout layout;
  final PrintSheets sheets;
  final ui.Image? picture;

  static const gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overview = sheets.sheets.where((s) => s.isOverview).firstOrNull;
    final tiles = sheets.sheets.where((s) => !s.isOverview).toList();
    final aspect = layout.paperWidth / layout.paperHeight;

    Widget sheet(Sheet s, double width) => Container(
      key: ValueKey('print-sheet-${s.label ?? 'overview'}'),
      width: width,
      height: width / aspect,
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: CustomPaint(
        painter: PrintSheetPainter(
          sheet: s,
          picture: picture,
          pictureWidth: layout.pictureWidth,
          pictureHeight: layout.pictureHeight,
        ),
      ),
    );

    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const pad = 24.0;
          final availW = constraints.maxWidth - 2 * pad;
          final availH = constraints.maxHeight - 2 * pad - 60;
          // Pages as large as fit, at most 360 wide.
          final byWidth = (availW - gap * (layout.cols - 1)) / layout.cols;
          final byHeight =
              (availH - gap * (layout.rows - 1)) / layout.rows * aspect;
          final tileW = math.max(
            40.0,
            math.min(360.0, math.min(byWidth, byHeight)),
          );
          return SingleChildScrollView(
            padding: const EdgeInsets.all(pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'Print at 100% (Actual size). '
                  'Check the ruler on the first page.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                if (overview != null) ...[
                  sheet(overview, math.min(tileW * 1.2, availW)),
                  const SizedBox(height: 24),
                ],
                for (var r = 0; r < layout.rows; r++)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: r < layout.rows - 1 ? gap : 0,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var c = 0; c < layout.cols; c++) ...[
                          if (c > 0) const SizedBox(width: gap),
                          sheet(tiles[r * layout.cols + c], tileW),
                        ],
                      ],
                    ),
                  ),
                if (layout.isTiled) ...[
                  const SizedBox(height: 16),
                  Text(
                    'To assemble: trim the left and top margins of each page '
                    'that has a neighbour there, lay it over that neighbour '
                    'so the picture edge meets the ticks, and tape.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
