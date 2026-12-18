import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show DeviceGestureSettings, kTouchSlop;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/language.dart';

enum _PhotoAction { share, save, details }

class TongueImageViewer extends StatefulWidget {
  const TongueImageViewer({
    super.key,
    required this.buildArtwork,
    required this.onSettings,
    required this.layers,
    required this.aspectRatio,
    required this.imageSize,
    this.coverage,
    this.regionCount = 0,
  });

  final WidgetBuilder buildArtwork;
  final ValueChanged<BuildContext> onSettings;
  final Listenable layers;
  final double aspectRatio;
  final Size imageSize;
  final double? coverage;
  final int regionCount;

  @override
  State<TongueImageViewer> createState() => _TongueImageViewerState();
}

class _TongueImageViewerState extends State<TongueImageViewer> {
  bool _opening = false;

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    try {
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => _FullPhoto(photo: widget),
        ),
      );
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    explicitChildNodes: true,
    label: context.tr('Mở ảnh toàn màn hình'),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _open,
      child: _ZoomablePhoto(child: widget.buildArtwork(context)),
    ),
  );
}

class _FullPhoto extends StatefulWidget {
  const _FullPhoto({required this.photo});
  final TongueImageViewer photo;

  @override
  State<_FullPhoto> createState() => _FullPhotoState();
}

class _FullPhotoState extends State<_FullPhoto> {
  static const _channel = MethodChannel('com.example.mobileapp/tongue_export');
  final _viewport = GlobalKey();
  final _zoom = GlobalKey<_ZoomablePhotoState>();
  bool _busy = false;

  void _details() {
    final photo = widget.photo;
    final size = photo.imageSize;
    final view = _viewport.currentContext!.size!;
    final scale = 2048 / view.longestSide;
    final zoom = _zoom.currentState!._transform.value.getMaxScaleOnAxis();
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(context.tr('Chi tiết ảnh')),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr(
                'Ảnh phân tích  ${size.width.round()} × ${size.height.round()} px',
              ),
            ),
            Text(
              context.tr(
                'Ảnh xuất  PNG · ${(view.width * scale).ceil()} × ${(view.height * scale).ceil()} px',
              ),
            ),
            Text(context.tr('Thu phóng  ${zoom.toStringAsFixed(1)}×')),
            if (photo.regionCount > 0)
              Text(context.tr('Số vùng  ${photo.regionCount}')),
            if (photo.coverage != null)
              Text(
                context.tr(
                  'Độ phủ rêu ước tính  ${photo.coverage!.toStringAsFixed(1)}%',
                ),
              ),
            const SizedBox(height: 12),
            Text(
              context.tr(
                'Ảnh lưu và chia sẻ gồm phần đang xem và các lớp đang bật.',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Đóng')),
          ),
        ],
      ),
    );
  }

  Future<void> _handle(_PhotoAction action) async {
    if (_busy) return;
    if (action == _PhotoAction.details) {
      _details();
      return;
    }
    final share = action == _PhotoAction.share;
    setState(() => _busy = true);
    String message;
    try {
      // Chỉ xuất vùng ảnh đang xem, không lấy thanh công cụ.
      final view =
          _viewport.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = view.toImageSync(pixelRatio: 2048 / view.size.longestSide);
      final ByteData? data;
      try {
        data = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      if (data == null) throw StateError('PNG encoding failed');
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final destination = await _channel.invokeMethod<String>(
        share ? 'sharePng' : 'savePng',
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      if (share || destination == 'cancelled') return;
      message = switch (destination) {
        'gallery' => 'Đã lưu ảnh vào thư viện, trong album BreathCare.',
        'photos' => 'Đã lưu ảnh vào thư viện Ảnh.',
        'file' => 'Đã lưu ảnh vào vị trí bạn chọn.',
        _ => 'Không thể lưu ảnh. Vui lòng thử lại.',
      };
    } on PlatformException catch (error) {
      message = share
          ? 'Không thể mở bảng chia sẻ. Vui lòng thử lại.'
          : error.code == 'denied'
          ? 'Hãy cho phép BreathCare thêm ảnh trong Cài đặt của máy.'
          : 'Không thể lưu ảnh. Hãy kiểm tra dung lượng máy và thử lại.';
    } on MissingPluginException {
      message = share
          ? 'Thiết bị này chưa hỗ trợ chia sẻ ảnh.'
          : 'Thiết bị này chưa hỗ trợ lưu ảnh.';
    } catch (_) {
      message = 'Không thể tạo ảnh. Vui lòng thử lại.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.tr(message))));
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        leading: IconButton(
          tooltip: context.tr('Đóng ảnh'),
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close),
        ),
        actions: [
          IconButton(
            tooltip: context.tr('Cài đặt hiển thị ảnh lưỡi'),
            onPressed: () => photo.onSettings(context),
            icon: const Icon(Icons.settings_outlined),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
            )
          else
            PopupMenuButton<_PhotoAction>(
              tooltip: context.tr('Tùy chọn ảnh'),
              icon: const Icon(Icons.more_vert),
              position: PopupMenuPosition.under,
              onSelected: _handle,
              itemBuilder: (context) => [
                for (final (value, icon, title) in [
                  (_PhotoAction.share, Icons.share_outlined, 'Chia sẻ'),
                  (_PhotoAction.save, Icons.download_outlined, 'Lưu vào máy'),
                  (_PhotoAction.details, Icons.info_outline, 'Chi tiết'),
                ])
                  PopupMenuItem(
                    value: value,
                    child: Row(
                      children: [
                        Icon(
                          icon,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                        const SizedBox(width: 12),
                        Flexible(child: Text(context.tr(title))),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: AspectRatio(
            aspectRatio: photo.aspectRatio,
            child: _ZoomablePhoto(
              key: _zoom,
              viewport: _viewport,
              child: ListenableBuilder(
                listenable: photo.layers,
                builder: (context, _) => photo.buildArtwork(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({super.key, required this.child, this.viewport});
  final Widget child;
  final GlobalKey? viewport;
  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto> {
  final _transform = TransformationController();
  bool _zoomed = false;
  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _syncZoom() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.001;
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  void _resetZoom() {
    _transform.value = Matrix4.identity();
    _syncZoom();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final touchSlop = media.gestureSettings.touchSlop ?? kTouchSlop;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          key: widget.viewport,
          child: MediaQuery(
            data: media.copyWith(
              gestureSettings: _zoomed
                  ? DeviceGestureSettings(touchSlop: touchSlop / 3)
                  : media.gestureSettings,
            ),
            child: InteractiveViewer(
              transformationController: _transform,
              maxScale: 6,
              panEnabled: _zoomed,
              onInteractionUpdate: (_) => _syncZoom(),
              onInteractionEnd: (_) {
                if (!_zoomed) _resetZoom();
              },
              child: widget.child,
            ),
          ),
        ),
        if (_zoomed)
          Positioned(
            top: 8,
            right: 8,
            child: IconButton.filled(
              style: IconButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
              ),
              tooltip: context.tr('Đặt lại thu phóng'),
              onPressed: _resetZoom,
              icon: const Icon(Icons.fit_screen_outlined),
            ),
          ),
      ],
    );
  }
}
