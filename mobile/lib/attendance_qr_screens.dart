import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'services/api_client.dart';

class FacultyAttendanceQrScreen extends StatefulWidget {
  const FacultyAttendanceQrScreen({
    super.key,
    required this.api,
    required this.offeringId,
    required this.courseName,
    required this.attendedOn,
  });

  final ApiClient api;
  final int offeringId;
  final String courseName;
  final String attendedOn;

  @override
  State<FacultyAttendanceQrScreen> createState() =>
      _FacultyAttendanceQrScreenState();
}

class _FacultyAttendanceQrScreenState extends State<FacultyAttendanceQrScreen> {
  String? _token;
  String? _error;
  bool _loading = false;
  Timer? _rotationTimer;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.api.post(
        '/api/v1/offerings/${widget.offeringId}/attendance/qr',
        {'attended_on': widget.attendedOn},
      );
      if (!mounted) return;
      setState(() {
        _token = result['token'] as String;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _rotationTimer = Timer(const Duration(seconds: 5), _refresh);
      }
    }
  }

  @override
  void dispose() {
    _rotationTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Attendance check-in')),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.courseName,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text('Attendance date: ${widget.attendedOn}'),
            const SizedBox(height: 24),
            if (_loading && _token == null)
              const CircularProgressIndicator()
            else if (_token != null)
              Card(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: QrImageView(data: _token!, size: 260),
                ),
              ),
            const SizedBox(height: 12),
            const Text(
              'This code changes every 5 seconds and expires after 8 seconds. Students scan it to mark themselves present.',
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            if (_loading && _token != null)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class StudentAttendanceQrScanner extends StatefulWidget {
  const StudentAttendanceQrScanner({super.key, required this.api});
  final ApiClient api;

  @override
  State<StudentAttendanceQrScanner> createState() =>
      _StudentAttendanceQrScannerState();
}

class _StudentAttendanceQrScannerState
    extends State<StudentAttendanceQrScanner> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool _submitting = false;
  String? _error;

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_submitting) return;
    String? token;
    for (final barcode in capture.barcodes) {
      if (barcode.rawValue != null) {
        token = barcode.rawValue;
        break;
      }
    }
    if (token == null) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.api.post('/api/v1/attendance/check-in', {'token': token});
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      await _controller.stop();
      setState(() {
        _submitting = false;
        _error = error.toString();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scan attendance QR')),
    body: Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              MobileScanner(controller: _controller, onDetect: _onDetect),
              if (_submitting)
                const ColoredBox(
                  color: Color(0x99000000),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Text(
                _error ??
                    'Point your camera at the code shown by your faculty member.',
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () async {
                    setState(() => _error = null);
                    await _controller.start();
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Scan again'),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}
