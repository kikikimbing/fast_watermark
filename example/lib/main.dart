import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:fast_watermark/fast_watermark.dart';

void main() {
  runApp(const WatermarkerExampleApp());
}

enum _WatermarkMode { text, image, kycTiled, infoCard }

enum _PositionMode { preset, custom }

/// Root widget for the Watermarker example application.
class WatermarkerExampleApp extends StatelessWidget {
  /// Creates the [WatermarkerExampleApp].
  const WatermarkerExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Watermarker Example',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: const WatermarkerHomePage(),
    );
  }
}

/// Home page demonstrating image selection, watermark presets, pipeline
/// options, latency measurement, and before/after previews.
class WatermarkerHomePage extends StatefulWidget {
  /// Creates the [WatermarkerHomePage].
  const WatermarkerHomePage({super.key});

  @override
  State<WatermarkerHomePage> createState() => _WatermarkerHomePageState();
}

class _ColorSwatchOption {
  const _ColorSwatchOption(this.label, this.color);

  final String label;
  final Color color;
}

const List<_ColorSwatchOption> _colorSwatches = [
  _ColorSwatchOption('White', Colors.white),
  _ColorSwatchOption('Black', Colors.black),
  _ColorSwatchOption('Red', Colors.red),
  _ColorSwatchOption('Yellow', Colors.yellow),
  _ColorSwatchOption('Cyan', Colors.cyan),
];

const List<({String label, int? value})> _maxDimensionOptions = [
  (label: 'Original', value: null),
  (label: '2048 px', value: 2048),
  (label: '1280 px', value: 1280),
  (label: '800 px', value: 800),
];

class _WatermarkerHomePageState extends State<WatermarkerHomePage> {
  final Watermarker _watermarker = Watermarker();
  final ImagePicker _imagePicker = ImagePicker();
  final TextEditingController _textController = TextEditingController(
    text: '© Watermarker',
  );
  final TextEditingController _kycTextController = TextEditingController(
    text: 'FOR KYC VERIFICATION ONLY',
  );
  final TextEditingController _infoCardController = TextEditingController(
    text:
        '2026-04-12 14:32:18 UTC\n'
        '37.7749° N, 122.4194° W\n'
        'Job ID: POD-84920',
  );

  Uint8List? _originalBytes;
  Uint8List? _watermarkImageBytes;
  Uint8List? _watermarkedBytes;
  int? _lastElapsedMs;
  String? _selectedFileName;
  String? _watermarkFileName;
  String? _errorMessage;
  bool _isProcessing = false;

  _WatermarkMode _watermarkMode = _WatermarkMode.text;
  _PositionMode _positionMode = _PositionMode.preset;

  WatermarkPosition _position = WatermarkPosition.bottomRight;
  double _marginX = 24;
  double _marginY = 24;
  double _customX = 0.5;
  double _customY = 0.5;

  // Text mode controls.
  double _fontSize = 36;
  Color _selectedColor = Colors.white;
  bool _bold = false;
  WatermarkTextAlign _textAlign = WatermarkTextAlign.left;
  bool _useScrimPill = false;
  bool _useDropShadow = false;
  double _textRotationDegrees = 0;

  // Image mode controls.
  double _widthFraction = 0.25;
  double _opacity = 1.0;
  double _imageRotationDegrees = 0;

  // KYC Tiled mode controls.
  double _kycAngleDegrees = -30;
  double _kycSpacing = 120;
  bool _kycStagger = true;
  double _kycOpacity = 0.22;

  // Info Card mode controls.
  bool _infoCardIncludeLogo = false;
  double _infoCardScrimOpacity = 0.67;
  double _infoCardCornerRadius = 12;

  // Shared pipeline controls.
  int? _maxDimension;
  ExifPolicy _exifPolicy = ExifPolicy.preserve;
  WatermarkOutputFormat _outputFormat = WatermarkOutputFormat.jpeg;
  double _quality = 90;

  @override
  void dispose() {
    _textController.dispose();
    _kycTextController.dispose();
    _infoCardController.dispose();
    super.dispose();
  }

  Future<Uint8List> _readPlatformFileBytes(PlatformFile file) async {
    try {
      return await file.readAsBytes();
    } catch (_) {
      final String? path = file.path;
      if (path == null) rethrow;
      return File(path).readAsBytes();
    }
  }

  Future<void> _pickFromCamera() async {
    setState(() => _errorMessage = null);
    try {
      final XFile? photo = await _imagePicker.pickImage(
        source: ImageSource.camera,
      );
      if (photo == null) return;
      final Uint8List bytes = await photo.readAsBytes();
      if (!mounted) return;
      setState(() {
        _originalBytes = bytes;
        _watermarkedBytes = null;
        _lastElapsedMs = null;
        _selectedFileName = photo.name;
      });
    } catch (error) {
      _showError('Camera error: $error');
    }
  }

  Future<void> _pickFromFilePicker() async {
    setState(() => _errorMessage = null);
    try {
      final List<PlatformFile> files = await FilePicker.pickFiles(
        type: FileType.image,
      );
      if (files.isEmpty) return;

      final PlatformFile file = files.first;
      final Uint8List bytes = await _readPlatformFileBytes(file);

      if (!mounted) return;
      setState(() {
        _originalBytes = bytes;
        _watermarkedBytes = null;
        _lastElapsedMs = null;
        _selectedFileName = file.name;
      });
    } catch (error) {
      _showError('File picker error: $error');
    }
  }

  Future<void> _pickWatermarkImage() async {
    setState(() => _errorMessage = null);
    try {
      final List<PlatformFile> files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['png', 'webp'],
      );
      if (files.isEmpty) return;

      final PlatformFile file = files.first;
      final Uint8List bytes = await _readPlatformFileBytes(file);

      if (detectWatermarkImageFormat(bytes) == null) {
        _showError('Please choose a valid PNG or WebP watermark image.');
        return;
      }

      if (!mounted) return;
      setState(() {
        _watermarkImageBytes = bytes;
        _watermarkFileName = file.name;
        _watermarkedBytes = null;
        _lastElapsedMs = null;
      });
    } catch (error) {
      _showError('Watermark picker error: $error');
    }
  }

  Future<void> _applyWatermark() async {
    final Uint8List? sourceBytes = _originalBytes;
    if (sourceBytes == null) {
      _showError('Please capture or pick an image first.');
      return;
    }

    if (_watermarkMode == _WatermarkMode.image &&
        _watermarkImageBytes == null) {
      _showError('Please pick a PNG or WebP watermark image first.');
      return;
    }

    if (_watermarkMode == _WatermarkMode.infoCard &&
        _infoCardIncludeLogo &&
        _watermarkImageBytes == null) {
      _showError('Please pick a PNG or WebP logo or turn off logo overlay.');
      return;
    }

    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    final Stopwatch stopwatch = Stopwatch()..start();

    try {
      final WatermarkCustomPosition? customPosition =
          _positionMode == _PositionMode.custom
          ? WatermarkCustomPosition.normalized(x: _customX, y: _customY)
          : null;

      final WatermarkComposeOptions composeOptions = WatermarkComposeOptions(
        outputFormat: _outputFormat,
        quality: _quality.round(),
        maxDimension: _maxDimension,
        exifPolicy: _exifPolicy,
      );

      final Uint8List result = switch (_watermarkMode) {
        _WatermarkMode.text => await _watermarker.addTextWatermark(
          imageBytes: sourceBytes,
          text: _textController.text,
          options: TextWatermarkOptions(
            fontSize: _fontSize,
            color: _selectedColor,
            position: _position,
            customPosition: customPosition,
            marginX: _marginX,
            marginY: _marginY,
            bold: _bold,
            textAlign: _textAlign,
            rotationDegrees: _textRotationDegrees,
            background: _useScrimPill ? const WatermarkBackgroundStyle() : null,
            shadow: _useDropShadow ? const WatermarkShadow() : null,
            outputFormat: _outputFormat,
            quality: _quality.round(),
            maxDimension: _maxDimension,
            exifPolicy: _exifPolicy,
          ),
        ),
        _WatermarkMode.image => await _watermarker.addImageWatermark(
          imageBytes: sourceBytes,
          watermarkBytes: _watermarkImageBytes!,
          options: ImageWatermarkOptions(
            position: _position,
            customPosition: customPosition,
            marginX: _marginX,
            marginY: _marginY,
            opacity: _opacity,
            widthFraction: _widthFraction,
            rotationDegrees: _imageRotationDegrees,
            outputFormat: _outputFormat,
            quality: _quality.round(),
            maxDimension: _maxDimension,
            exifPolicy: _exifPolicy,
          ),
        ),
        _WatermarkMode.kycTiled => await _watermarker.compose(
          imageBytes: sourceBytes,
          layers: WatermarkPresets.kycTiled(
            text: _kycTextController.text,
            color: Colors.white.withValues(alpha: _kycOpacity),
            angleDegrees: _kycAngleDegrees,
            horizontalSpacing: _kycSpacing,
            verticalSpacing: _kycSpacing,
            stagger: _kycStagger,
          ),
          options: composeOptions,
        ),
        _WatermarkMode.infoCard => await _watermarker.compose(
          imageBytes: sourceBytes,
          layers: WatermarkPresets.infoCard(
            lines: _infoCardController.text.split('\n'),
            logoBytes: _infoCardIncludeLogo ? _watermarkImageBytes : null,
            position: _position,
            marginX: _marginX,
            marginY: _marginY,
            backgroundColor: Colors.black.withValues(
              alpha: _infoCardScrimOpacity,
            ),
            borderRadius: _infoCardCornerRadius,
          ),
          options: composeOptions,
        ),
      };

      stopwatch.stop();
      if (!mounted) return;
      setState(() {
        _watermarkedBytes = result;
        _lastElapsedMs = stopwatch.elapsedMilliseconds;
      });
    } on UnsupportedError catch (error) {
      _showError(
        error.message ?? 'Watermarking is only supported on Android and iOS.',
      );
    } on WatermarkerException catch (error) {
      _showError(error.message);
    } on ArgumentError catch (error) {
      _showError(error.message?.toString() ?? error.toString());
    } catch (error) {
      _showError('Failed to apply watermark: $error');
    } finally {
      stopwatch.stop();
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _errorMessage = message;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
  }

  String _formatPositionLabel(WatermarkPosition position) {
    return switch (position) {
      WatermarkPosition.topLeft => 'Top Left',
      WatermarkPosition.topCenter => 'Top Center',
      WatermarkPosition.topRight => 'Top Right',
      WatermarkPosition.centerLeft => 'Center Left',
      WatermarkPosition.center => 'Center',
      WatermarkPosition.centerRight => 'Center Right',
      WatermarkPosition.bottomLeft => 'Bottom Left',
      WatermarkPosition.bottomCenter => 'Bottom Center',
      WatermarkPosition.bottomRight => 'Bottom Right',
    };
  }

  String _formatBytes(int byteLength) {
    if (byteLength < 1024) {
      return '$byteLength B';
    }
    final double kb = byteLength / 1024;
    if (kb < 1024) {
      return '${kb.toStringAsFixed(1)} KB ($byteLength B)';
    }
    final double mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB ($byteLength B)';
  }

  Widget _buildSliderHeader(String title, String valueLabel) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        Text(valueLabel),
      ],
    );
  }

  Widget _buildWatermarkImagePickerSection({required String buttonLabel}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.tonalIcon(
          onPressed: _isProcessing ? null : _pickWatermarkImage,
          icon: const Icon(Icons.layers_outlined),
          label: Text(buttonLabel),
        ),
        if (_watermarkFileName != null && _watermarkImageBytes != null) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  _watermarkImageBytes!,
                  width: 48,
                  height: 48,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '$_watermarkFileName '
                  '(${_formatBytes(_watermarkImageBytes!.length)})',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildTextModeControls(ColorScheme colorScheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _textController,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Watermark text',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        _buildSliderHeader('Font size', '${_fontSize.round()} px'),
        Slider(
          value: _fontSize,
          min: 12,
          max: 96,
          divisions: 84,
          label: '${_fontSize.round()}',
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _fontSize = value),
        ),
        const SizedBox(height: 8),
        Text('Text color', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: _colorSwatches.map((swatch) {
            final bool isSelected = _selectedColor == swatch.color;
            final bool isLight = swatch.color.computeLuminance() > 0.5;
            return Tooltip(
              message: swatch.label,
              child: InkWell(
                onTap: _isProcessing
                    ? null
                    : () => setState(() => _selectedColor = swatch.color),
                customBorder: const CircleBorder(),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: swatch.color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.outline,
                      width: isSelected ? 3 : 1,
                    ),
                  ),
                  child: isSelected
                      ? Icon(
                          Icons.check,
                          size: 18,
                          color: isLight ? Colors.black : Colors.white,
                        )
                      : null,
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        Text('Text align', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<WatermarkTextAlign>(
          segments: const [
            ButtonSegment<WatermarkTextAlign>(
              value: WatermarkTextAlign.left,
              label: Text('Left'),
            ),
            ButtonSegment<WatermarkTextAlign>(
              value: WatermarkTextAlign.center,
              label: Text('Center'),
            ),
            ButtonSegment<WatermarkTextAlign>(
              value: WatermarkTextAlign.right,
              label: Text('Right'),
            ),
          ],
          selected: {_textAlign},
          onSelectionChanged: _isProcessing
              ? null
              : (selection) {
                  setState(() => _textAlign = selection.first);
                },
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Bold'),
          value: _bold,
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _bold = value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Scrim Pill'),
          value: _useScrimPill,
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _useScrimPill = value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Drop Shadow'),
          value: _useDropShadow,
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _useDropShadow = value),
        ),
        const SizedBox(height: 8),
        _buildSliderHeader('Rotation', '${_textRotationDegrees.round()}°'),
        Slider(
          value: _textRotationDegrees,
          min: -45,
          max: 45,
          divisions: 90,
          label: '${_textRotationDegrees.round()}°',
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _textRotationDegrees = value),
        ),
      ],
    );
  }

  Widget _buildImageModeControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildWatermarkImagePickerSection(
          buttonLabel: 'Pick Watermark (PNG / WebP)',
        ),
        const SizedBox(height: 16),
        _buildSliderHeader(
          'Watermark width',
          '${(_widthFraction * 100).round()}%',
        ),
        Slider(
          value: _widthFraction,
          min: 0.05,
          max: 0.80,
          divisions: 75,
          label: '${(_widthFraction * 100).round()}%',
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _widthFraction = value),
        ),
        _buildSliderHeader('Opacity', '${(_opacity * 100).round()}%'),
        Slider(
          value: _opacity,
          min: 0.1,
          max: 1.0,
          divisions: 90,
          label: '${(_opacity * 100).round()}%',
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _opacity = value),
        ),
        _buildSliderHeader('Rotation', '${_imageRotationDegrees.round()}°'),
        Slider(
          value: _imageRotationDegrees,
          min: -45,
          max: 45,
          divisions: 90,
          label: '${_imageRotationDegrees.round()}°',
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _imageRotationDegrees = value),
        ),
      ],
    );
  }

  Widget _buildKycTiledControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _kycTextController,
          decoration: const InputDecoration(
            labelText: 'KYC stamp text',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        _buildSliderHeader('Angle', '${_kycAngleDegrees.round()}°'),
        Slider(
          value: _kycAngleDegrees,
          min: -60,
          max: 60,
          divisions: 120,
          label: '${_kycAngleDegrees.round()}°',
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _kycAngleDegrees = value),
        ),
        _buildSliderHeader('Spacing', '${_kycSpacing.round()} px'),
        Slider(
          value: _kycSpacing,
          min: 40,
          max: 240,
          divisions: 100,
          label: '${_kycSpacing.round()} px',
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _kycSpacing = value),
        ),
        _buildSliderHeader('Opacity', '${(_kycOpacity * 100).round()}%'),
        Slider(
          value: _kycOpacity,
          min: 0.10,
          max: 0.60,
          divisions: 50,
          label: '${(_kycOpacity * 100).round()}%',
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _kycOpacity = value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Stagger odd rows'),
          value: _kycStagger,
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _kycStagger = value),
        ),
      ],
    );
  }

  Widget _buildInfoCardControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _infoCardController,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Telemetry lines',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Include logo overlay'),
          value: _infoCardIncludeLogo,
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _infoCardIncludeLogo = value),
        ),
        if (_infoCardIncludeLogo) ...[
          const SizedBox(height: 4),
          _buildWatermarkImagePickerSection(
            buttonLabel: 'Pick Logo (PNG / WebP)',
          ),
          const SizedBox(height: 16),
        ],
        _buildSliderHeader(
          'Scrim opacity',
          '${(_infoCardScrimOpacity * 100).round()}%',
        ),
        Slider(
          value: _infoCardScrimOpacity,
          min: 0.10,
          max: 0.95,
          divisions: 85,
          label: '${(_infoCardScrimOpacity * 100).round()}%',
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _infoCardScrimOpacity = value),
        ),
        _buildSliderHeader(
          'Corner radius',
          '${_infoCardCornerRadius.round()} px',
        ),
        Slider(
          value: _infoCardCornerRadius,
          min: 0,
          max: 32,
          divisions: 32,
          label: '${_infoCardCornerRadius.round()} px',
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _infoCardCornerRadius = value),
        ),
      ],
    );
  }

  Widget _buildPresetPositionControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<WatermarkPosition>(
          initialValue: _position,
          decoration: const InputDecoration(
            labelText: 'Watermark position',
            border: OutlineInputBorder(),
          ),
          items: WatermarkPosition.values
              .map(
                (position) => DropdownMenuItem<WatermarkPosition>(
                  value: position,
                  child: Text(_formatPositionLabel(position)),
                ),
              )
              .toList(),
          onChanged: _isProcessing
              ? null
              : (value) {
                  if (value != null) {
                    setState(() => _position = value);
                  }
                },
        ),
        const SizedBox(height: 12),
        _buildSliderHeader('Margin X', '${_marginX.round()} px'),
        Slider(
          value: _marginX,
          min: 0,
          max: 120,
          divisions: 120,
          label: '${_marginX.round()} px',
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _marginX = value),
        ),
        _buildSliderHeader('Margin Y', '${_marginY.round()} px'),
        Slider(
          value: _marginY,
          min: 0,
          max: 120,
          divisions: 120,
          label: '${_marginY.round()} px',
          onChanged: _isProcessing
              ? null
              : (value) => setState(() => _marginY = value),
        ),
      ],
    );
  }

  Widget _buildPositionControls() {
    if (_watermarkMode == _WatermarkMode.kycTiled) {
      return const SizedBox.shrink();
    }

    if (_watermarkMode == _WatermarkMode.infoCard) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [const SizedBox(height: 12), _buildPresetPositionControls()],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Text('Position mode', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<_PositionMode>(
          segments: const [
            ButtonSegment<_PositionMode>(
              value: _PositionMode.preset,
              label: Text('Preset'),
            ),
            ButtonSegment<_PositionMode>(
              value: _PositionMode.custom,
              label: Text('Custom'),
            ),
          ],
          selected: {_positionMode},
          onSelectionChanged: _isProcessing
              ? null
              : (selection) {
                  setState(() => _positionMode = selection.first);
                },
        ),
        const SizedBox(height: 16),
        if (_positionMode == _PositionMode.preset)
          _buildPresetPositionControls()
        else ...[
          _buildSliderHeader('Custom X', '${(_customX * 100).round()}%'),
          Slider(
            value: _customX,
            min: 0.0,
            max: 1.0,
            divisions: 100,
            label: '${(_customX * 100).round()}%',
            onChanged: _isProcessing
                ? null
                : (value) => setState(() => _customX = value),
          ),
          _buildSliderHeader('Custom Y', '${(_customY * 100).round()}%'),
          Slider(
            value: _customY,
            min: 0.0,
            max: 1.0,
            divisions: 100,
            label: '${(_customY * 100).round()}%',
            onChanged: _isProcessing
                ? null
                : (value) => setState(() => _customY = value),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Watermarker Example')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _isProcessing ? null : _pickFromCamera,
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camera'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _isProcessing ? null : _pickFromFilePicker,
                    icon: const Icon(Icons.folder_open_outlined),
                    label: const Text('File Picker'),
                  ),
                ],
              ),
              if (_selectedFileName != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Selected: $_selectedFileName',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                MaterialBanner(
                  backgroundColor: colorScheme.errorContainer,
                  content: Text(
                    _errorMessage!,
                    style: TextStyle(color: colorScheme.onErrorContainer),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => setState(() => _errorMessage = null),
                      child: const Text('Dismiss'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'Watermark mode',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<_WatermarkMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment<_WatermarkMode>(
                      value: _WatermarkMode.text,
                      label: Text('Text'),
                      icon: Icon(Icons.text_fields),
                    ),
                    ButtonSegment<_WatermarkMode>(
                      value: _WatermarkMode.image,
                      label: Text('Image'),
                      icon: Icon(Icons.image_outlined),
                    ),
                    ButtonSegment<_WatermarkMode>(
                      value: _WatermarkMode.kycTiled,
                      label: Text('KYC Tiled'),
                      icon: Icon(Icons.grid_on_outlined),
                    ),
                    ButtonSegment<_WatermarkMode>(
                      value: _WatermarkMode.infoCard,
                      label: Text('Info Card'),
                      icon: Icon(Icons.badge_outlined),
                    ),
                  ],
                  selected: {_watermarkMode},
                  onSelectionChanged: _isProcessing
                      ? null
                      : (selection) {
                          setState(() => _watermarkMode = selection.first);
                        },
                ),
              ),
              const SizedBox(height: 16),
              switch (_watermarkMode) {
                _WatermarkMode.text => _buildTextModeControls(colorScheme),
                _WatermarkMode.image => _buildImageModeControls(),
                _WatermarkMode.kycTiled => _buildKycTiledControls(),
                _WatermarkMode.infoCard => _buildInfoCardControls(),
              },
              _buildPositionControls(),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: _maxDimension,
                decoration: const InputDecoration(
                  labelText: 'Max Dimension',
                  border: OutlineInputBorder(),
                ),
                items: _maxDimensionOptions
                    .map(
                      (option) => DropdownMenuItem<int?>(
                        value: option.value,
                        child: Text(option.label),
                      ),
                    )
                    .toList(),
                onChanged: _isProcessing
                    ? null
                    : (value) => setState(() => _maxDimension = value),
              ),
              const SizedBox(height: 16),
              Text(
                'EXIF Policy',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              SegmentedButton<ExifPolicy>(
                segments: const [
                  ButtonSegment<ExifPolicy>(
                    value: ExifPolicy.preserve,
                    label: Text('Preserve'),
                  ),
                  ButtonSegment<ExifPolicy>(
                    value: ExifPolicy.strip,
                    label: Text('Strip'),
                  ),
                ],
                selected: {_exifPolicy},
                onSelectionChanged: _isProcessing
                    ? null
                    : (selection) {
                        setState(() => _exifPolicy = selection.first);
                      },
              ),
              const SizedBox(height: 16),
              Text(
                'Output format',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              SegmentedButton<WatermarkOutputFormat>(
                segments: const [
                  ButtonSegment<WatermarkOutputFormat>(
                    value: WatermarkOutputFormat.jpeg,
                    label: Text('JPEG'),
                  ),
                  ButtonSegment<WatermarkOutputFormat>(
                    value: WatermarkOutputFormat.png,
                    label: Text('PNG'),
                  ),
                ],
                selected: {_outputFormat},
                onSelectionChanged: _isProcessing
                    ? null
                    : (selection) {
                        setState(() => _outputFormat = selection.first);
                      },
              ),
              if (_outputFormat == WatermarkOutputFormat.jpeg) ...[
                const SizedBox(height: 16),
                _buildSliderHeader('JPEG quality', '${_quality.round()}%'),
                Slider(
                  value: _quality,
                  min: 10,
                  max: 100,
                  divisions: 90,
                  label: '${_quality.round()}',
                  onChanged: _isProcessing
                      ? null
                      : (value) => setState(() => _quality = value),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _isProcessing ? null : _applyWatermark,
                icon: _isProcessing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_fix_high_outlined),
                label: Text(
                  _isProcessing ? 'Watermarking...' : 'Add Watermark',
                ),
              ),
              const SizedBox(height: 24),
              _ImagePreviewCard(
                title: 'Original Image',
                bytes: _originalBytes,
                byteFormatter: _formatBytes,
                emptyMessage: 'Capture or pick an image to preview it here.',
              ),
              const SizedBox(height: 16),
              _ImagePreviewCard(
                title: 'Watermarked Image',
                bytes: _watermarkedBytes,
                byteFormatter: _formatBytes,
                elapsedMs: _lastElapsedMs,
                emptyMessage:
                    'Tap "Add Watermark" to render the watermarked image.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImagePreviewCard extends StatelessWidget {
  const _ImagePreviewCard({
    required this.title,
    required this.bytes,
    required this.byteFormatter,
    required this.emptyMessage,
    this.elapsedMs,
  });

  final String title;
  final Uint8List? bytes;
  final String Function(int) byteFormatter;
  final String emptyMessage;
  final int? elapsedMs;

  @override
  Widget build(BuildContext context) {
    final String? metadataText = bytes == null
        ? null
        : elapsedMs != null
        ? '${byteFormatter(bytes!.length)} • $elapsedMs ms'
        : byteFormatter(bytes!.length);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                if (metadataText != null)
                  Text(
                    metadataText,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (bytes == null)
              Text(
                emptyMessage,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: Center(child: Image.memory(bytes!, fit: BoxFit.contain)),
              ),
          ],
        ),
      ),
    );
  }
}
