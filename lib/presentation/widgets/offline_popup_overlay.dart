import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/constants/app_colors.dart';


class OfflinePopupOverlay extends StatefulWidget {
  final Widget child;

  const OfflinePopupOverlay({super.key, required this.child});

  @override
  State<OfflinePopupOverlay> createState() => _OfflinePopupOverlayState();
}

class _OfflinePopupOverlayState extends State<OfflinePopupOverlay>
    with WidgetsBindingObserver {
  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  Timer? _offlineDebounce;

  bool _isOffline = false;
  bool _dismissedForOutage = false;
  bool _isChecking = false;
  bool _showStillOfflineHint = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkInitialConnectivity();
    _subscription = _connectivity.onConnectivityChanged.listen(
      _handleConnectivityChange,
      onError: (_) {},
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkConnectivityNow(fromRetry: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _offlineDebounce?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  bool _hasConnection(List<ConnectivityResult> results) {
    return results.any((r) => r != ConnectivityResult.none);
  }

  Future<void> _checkInitialConnectivity() async {
    await _checkConnectivityNow(fromRetry: false);
  }

  void _handleConnectivityChange(List<ConnectivityResult> results) {
    if (_hasConnection(results)) {
      _offlineDebounce?.cancel();
      if (!mounted) return;
      if (_isOffline || _dismissedForOutage || _showStillOfflineHint) {
        setState(() {
          _isOffline = false;
          _dismissedForOutage = false;
          _showStillOfflineHint = false;
        });
      }
      return;
    }

    _offlineDebounce?.cancel();
    _offlineDebounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      setState(() {
        _isOffline = true;
        _showStillOfflineHint = false;
      });
    });
  }

  Future<void> _checkConnectivityNow({required bool fromRetry}) async {
    if (_isChecking) return;
    if (fromRetry && mounted) {
      setState(() {
        _isChecking = true;
        _showStillOfflineHint = false;
      });
    } else {
      _isChecking = true;
    }

    try {
      final results = await _connectivity.checkConnectivity();
      if (!mounted) return;
      final online = _hasConnection(results);
      _offlineDebounce?.cancel();
      setState(() {
        _isOffline = !online;
        if (online) {
          _dismissedForOutage = false;
          _showStillOfflineHint = false;
        } else if (fromRetry) {
          _showStillOfflineHint = true;
        }
      });
    } catch (_) {
    } finally {
      if (mounted) {
        setState(() => _isChecking = false);
      } else {
        _isChecking = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final showPopup = _isOffline && !_dismissedForOutage;

    return Stack(
      children: [
        widget.child,
        if (showPopup) ...[
          const ModalBarrier(
            dismissible: false,
            color: Colors.black54,
          ),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: Material(
                    color: Colors.white,
                    elevation: 16,
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: AppColors.alertRed.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.wifi_off_rounded,
                              color: AppColors.alertRed,
                              size: 30,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            "You're Offline",
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textDark,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Your internet connection is gone. Please check your Wi-Fi or mobile data and try again.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              color: AppColors.textGrey,
                              height: 1.4,
                            ),
                          ),
                          if (_showStillOfflineHint) ...[
                            const SizedBox(height: 10),
                            Text(
                              'Still offline. Waiting for connection...',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.alertRed,
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () {
                                    setState(() {
                                      _dismissedForOutage = true;
                                      _showStillOfflineHint = false;
                                    });
                                  },
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.textGrey,
                                    side: BorderSide(color: Colors.grey.shade300),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  child: Text(
                                    'OK',
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: _isChecking
                                      ? null
                                      : () => _checkConnectivityNow(fromRetry: true),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  child: _isChecking
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : Text(
                                          'Retry',
                                          style: GoogleFonts.poppins(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
