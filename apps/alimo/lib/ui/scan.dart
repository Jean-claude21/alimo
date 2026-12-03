import 'dart:async';

import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Lecture d'un code-barres par la caméra (spec 004). Rend le code lu ;
/// la saisie au clavier reste possible si la caméra n'est pas disponible.
class ScanView extends StatefulWidget {
  const new({super.key});

  @override
  State<ScanView> createState() => _ScanViewState();
}

class _ScanViewState extends State<ScanView> {
  final controller = MobileScannerController(
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
    ],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool done = false;

  void _onDetect(BarcodeCapture capture) {
    if (done) return;
    for (final b in capture.barcodes) {
      final v = b.rawValue?.replaceAll(RegExp(r'\D'), '') ?? '';
      if (v.length >= 8) {
        done = true;
        unawaited(controller.stop());
        Navigator.of(context).pop(v);
        return;
      }
    }
  }

  @override
  void dispose() {
    unawaited(controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlimoScreen(
    header: 'Scanner',
    title: 'Vise le code-barres',
    subtitle: 'Le produit s’ouvre dès que le code est lu.',
    actions: [
      OutlineAction(
        'Taper le code à la place',
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(AlimoRadius.card),
        child: AspectRatio(
          aspectRatio: 3 / 4,
          child: Stack(
            fit: StackFit.expand,
            children: [
              MobileScanner(
                controller: controller,
                onDetect: _onDetect,
                errorBuilder: (context, error) => ColoredBox(
                  color: AlimoColors.sage,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        error.errorCode ==
                                MobileScannerErrorCode.permissionDenied
                            ? 'La caméra est refusée. Autorise-la dans les réglages, ou tape le code.'
                            : 'La caméra n’est pas disponible ici. Tape le code à la place.',
                        textAlign: TextAlign.center,
                        style: AlimoText.body,
                      ),
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: Center(
                  child: Container(
                    width: 240,
                    height: 130,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
