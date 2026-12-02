import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

Widget buildInternalIFrameView({
  required String url,
  required String viewType,
  required VoidCallback onFrameLoaded,
  required ValueChanged<String> onFrameError,
}) {
  return _MobileWebView(
    url: url,
    onFrameLoaded: onFrameLoaded,
    onFrameError: onFrameError,
  );
}

class _MobileWebView extends StatefulWidget {
  final String url;
  final VoidCallback onFrameLoaded;
  final ValueChanged<String> onFrameError;

  const _MobileWebView({
    required this.url,
    required this.onFrameLoaded,
    required this.onFrameError,
  });

  @override
  State<_MobileWebView> createState() => _MobileWebViewState();
}

class _MobileWebViewState extends State<_MobileWebView> {
  WebViewController? _controller;

  bool get _isSupportedMobilePlatform =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    if (!_isSupportedMobilePlatform) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onFrameError(
          'This screen is available only in Web, Android, and iOS.',
        );
      });
      return;
    }

    final uri = Uri.tryParse(widget.url);
    if (uri == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onFrameError('Invalid URL: ${widget.url}');
      });
      return;
    }

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) => widget.onFrameLoaded(),
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? true) {
              widget.onFrameError(
                error.description.isNotEmpty
                    ? error.description
                    : 'Unable to load the page inside the app.',
              );
            }
          },
          onNavigationRequest: (request) {
            if (request.url.startsWith('mailto:') ||
                request.url.startsWith('tel:') ||
                request.url.startsWith('sms:') ||
                request.url.startsWith('whatsapp:')) {
              launchUrl(
                Uri.parse(request.url),
                mode: LaunchMode.externalApplication,
              );
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(uri);
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return const SizedBox.shrink();
    }
    return WebViewWidget(controller: controller);
  }
}
