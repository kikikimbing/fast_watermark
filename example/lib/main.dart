import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:watermarker/watermarker.dart';

void main() {
  runApp(const WatermarkerExampleApp());
}

/// Root widget for the Watermarker example application.
class WatermarkerExampleApp extends StatelessWidget {
  /// Creates the [WatermarkerExampleApp].
  const WatermarkerExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Watermarker Example',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
      ),
      home: const WatermarkerHomePage(),
    );
  }
}

/// Home page demonstrating image selection, watermark configuration, and preview.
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

class _WatermarkerHomePageState extends State<WatermarkerHomePage> {
  final Watermarker _watermarker = Watermarker();
  final ImagePicker _imagePicker = ImagePicker();
  final TextEditingController _textController = TextEditingController(
    text: '© Watermarker',
  );

  Uint8List? _originalBytes;
  Uint8List? _watermarkedBytes;
  String? _selectedFileName;
  String? _errorMessage;
  bool _isProcessing = false;

  WatermarkPosition _position = WatermarkPosition.bottomRight;
  double _fontSize = 36;
  Color _selectedColor = Colors.white;
  bool _bold = false;
  WatermarkOutputFormat _outputFormat = WatermarkOutputFormat.jpeg;
  double _quality = 90;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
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
      Uint8List bytes;
      try {
        bytes = await file.readAsBytes();
      } catch (_) {
        final String? path = file.path;
        if (path == null) rethrow;
        bytes = await File(path).readAsBytes();
      }

      if (!mounted) return;
      setState(() {
        _originalBytes = bytes;
        _watermarkedBytes = null;
        _selectedFileName = file.name;
      });
    } catch (error) {
      _showError('File picker error: $error');
    }
  }

  Future<void> _applyWatermark() async {
    final Uint8List? sourceBytes = _originalBytes;
    if (sourceBytes == null) {
      _showError('Please capture or pick an image first.');
      return;
    }

    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    try {
      final options = TextWatermarkOptions(
        fontSize: _fontSize,
        color: _selectedColor,
        position: _position,
        bold: _bold,
        outputFormat: _outputFormat,
        quality: _quality.round(),
      );

      final Uint8List result = await _watermarker.addTextWatermark(
        imageBytes: sourceBytes,
        text: _textController.text,
        options: options,
      );

      if (!mounted) return;
      setState(() {
        _watermarkedBytes = result;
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

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Watermarker Example'),
      ),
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
              TextField(
                controller: _textController,
                decoration: const InputDecoration(
                  labelText: 'Watermark text',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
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
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Font size',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text('${_fontSize.round()} px'),
                ],
              ),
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
              Text(
                'Text color',
                style: Theme.of(context).textTheme.titleSmall,
              ),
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
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Bold'),
                value: _bold,
                onChanged: _isProcessing
                    ? null
                    : (value) => setState(() => _bold = value),
              ),
              const SizedBox(height: 8),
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'JPEG quality',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text('${_quality.round()}%'),
                  ],
                ),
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
                label: Text(_isProcessing ? 'Watermarking...' : 'Add Watermark'),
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
                emptyMessage: 'Tap "Add Watermark" to render the watermarked image.',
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
  });

  final String title;
  final Uint8List? bytes;
  final String Function(int) byteFormatter;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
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
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (bytes != null)
                  Text(
                    byteFormatter(bytes!.length),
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
                child: Center(
                  child: Image.memory(
                    bytes!,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
