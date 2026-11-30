import '../utils/design_system.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

// region 바코드 스캐너 메인
class BarcodeScannerScreen extends StatefulWidget {
  const BarcodeScannerScreen({super.key});

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  final MobileScannerController cameraController = MobileScannerController();
  bool _isScanned = false;
  bool _isTorchOn = false;

  // region 라이프사이클
  @override
  void dispose() {
    cameraController.dispose();
    super.dispose();
  }
  // endregion

  // region 이벤트 및 로직
  void _onDetect(BarcodeCapture capture) {
    if (_isScanned) return;
    final List<Barcode> barcodes = capture.barcodes;
    if (barcodes.isNotEmpty) {
      final barcode = barcodes.first;
      if (barcode.rawValue != null) {
        _isScanned = true;
        Navigator.pop(context, barcode.rawValue);
      }
    }
  }

  Future<void> _toggleTorch() async {
    await cameraController.toggleTorch();
    setState(() {
      _isTorchOn = !_isTorchOn;
    });
  }
  // endregion

  // region 메인 UI
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('바코드 스캔'),
        actions: [
          IconButton(
            icon: Icon(
              _isTorchOn
                  ? CupertinoIcons.bolt_fill
                  : CupertinoIcons.bolt_slash_fill,
            ),
            onPressed: _toggleTorch,
          ),
          IconButton(
            icon: const Icon(CupertinoIcons.camera_rotate),
            onPressed: () => cameraController.switchCamera(),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: cameraController,
            onDetect: _onDetect,
            errorBuilder: (context, error) => _ScannerError(
              code: error.errorCode,
              onRetry: cameraController.start,
            ),
          ),
          // 카메라를 켜지 못하면 스캔 틀·안내 대신 오류 안내만 보인다
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: cameraController,
            builder: (context, state, overlay) =>
                state.error == null ? overlay! : const SizedBox.shrink(),
            child: Stack(children: [_scanFrame(), _scanHint(context)]),
          ),
        ],
      ),
    );
  }

  Widget _scanFrame() => Center(
    child: Container(
      width: 250,
      height: 250,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white, width: 2),
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
    ),
  );

  Widget _scanHint(BuildContext context) => Positioned(
    // 카메라 화면은 바 뒤까지 그려지므로 내비게이션 바 높이만큼 더 띄운다
    bottom: 32 + MediaQuery.viewPaddingOf(context).bottom,
    left: 0,
    right: 0,
    child: Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          '바코드를 스캔하세요',
          style: Theme.of(
            context,
          ).textTheme.bodyLarge?.copyWith(color: Colors.white),
        ),
      ),
    ),
  );
}

/// 카메라를 켜지 못한 이유를 사용자 문구로 바꾼다
String scannerErrorMessage(MobileScannerErrorCode code) => switch (code) {
  MobileScannerErrorCode.permissionDenied =>
    '카메라 권한이 없어 바코드를 읽을 수 없어요.\n'
        '다시 시도해도 안 되면 휴대폰 설정 > 애플리케이션 > MuseArchive > 권한에서 '
        '카메라를 허용해 주세요.',
  MobileScannerErrorCode.unsupported => '이 기기에서는 바코드 스캔을 쓸 수 없어요.',
  _ => '카메라를 켜지 못했어요. 다시 시도해 주세요.',
};

/// 카메라 오류 안내(라이브러리 기본 영어 문구 대신)
class _ScannerError extends StatelessWidget {
  const _ScannerError({required this.code, required this.onRetry});

  final MobileScannerErrorCode code;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final canRetry = code != MobileScannerErrorCode.unsupported;
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Cupertino에 '카메라 사용 불가' 아이콘이 없어 Material을 유지한다
              const Icon(Icons.no_photography, color: Colors.white, size: 40),
              const SizedBox(height: 16),
              Text(
                scannerErrorMessage(code),
                key: const ValueKey('scanner-error'),
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(color: Colors.white),
              ),
              if (canRetry) ...[
                const SizedBox(height: 24),
                FilledButton(onPressed: onRetry, child: const Text('다시 시도')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// endregion
