import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:toastification/toastification.dart';
import '../theme/app_colors.dart';

class ConnectivityService extends ChangeNotifier {
  ConnectivityService._internal();
  static final ConnectivityService instance = ConnectivityService._internal();

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _subscription;

  bool _isOnline = true;
  bool get isOnline => _isOnline;

  bool _isInitialized = false;
  ToastificationItem? _currentToast;
  Timer? _pendingStatusTimer;
  DateTime? _lastBackendReachableAt;

  /// An API response is stronger evidence of reachability than a transient
  /// connectivity plugin event. Keep the banner state aligned with reality
  /// when the app has successfully reached the backend.
  void markOnline() {
    // A successful API response is authoritative. Cancel a delayed
    // connectivity callback that was queued before the response arrived so
    // it cannot immediately put the app back into the offline state.
    _pendingStatusTimer?.cancel();
    _lastBackendReachableAt = DateTime.now();
    if (_isOnline) {
      if (_currentToast != null) {
        toastification.dismiss(_currentToast!);
        _currentToast = null;
      }
      return;
    }

    _isOnline = true;
    notifyListeners();
    if (_currentToast != null) {
      toastification.dismiss(_currentToast!);
      _currentToast = null;
    }
  }

  void initialize() {
    if (_isInitialized) return;
    _isInitialized = true;

    _subscription = _connectivity.onConnectivityChanged.listen((results) {
      // Small delay to prevent flapping during network transitions
      _pendingStatusTimer?.cancel();
      _pendingStatusTimer = Timer(
        const Duration(milliseconds: 800),
        () => _updateConnectionStatus(results),
      );
    });

    // Initial check
    _connectivity.checkConnectivity().then(_updateConnectionStatus);
  }

  void _updateConnectionStatus(List<ConnectivityResult> results) {
    // Filter out results that are effectively 'none' or empty
    final bool online =
        results.isNotEmpty &&
        !results.every((r) => r == ConnectivityResult.none);

    // connectivity_plus reports the available link, not end-to-end internet
    // reachability. On iOS it can briefly emit `none` while a request is
    // succeeding over Wi-Fi/cellular. Do not replace a recently confirmed
    // backend connection with a misleading offline banner.
    final lastReachable = _lastBackendReachableAt;
    if (!online &&
        lastReachable != null &&
        DateTime.now().difference(lastReachable) <
            const Duration(seconds: 60)) {
      return;
    }

    if (_isOnline != online) {
      final bool wasInitiallyTrue = _isOnline;
      _isOnline = online;
      notifyListeners();

      // Don't show "Back online" banner on first check if we were already assumed online
      if (!online || wasInitiallyTrue) {
        _showConnectivityBanner(online);
      }
    }
  }

  void _showConnectivityBanner(bool online) {
    debugPrint('Connectivity: Showing banner (online: $online)');

    // Connectivity plugins can emit duplicate `none` events during an iOS
    // radio handoff. Never stack/re-show the same offline banner while the
    // current one is already visible.
    if (!online && _currentToast != null) return;

    // Safety check to ensure we don't try to show UI before the app is ready
    if (WidgetsBinding.instance.lifecycleState == null) {
      debugPrint('Connectivity: Skipping banner, app lifecycle not ready');
      return;
    }

    // Connectivity can emit during runApp, before the router has installed
    // its Navigator. Toastification requires that Navigator to be available.
    final navigatorContext = WidgetsBinding.instance.rootElement
        ?.findRootAncestorStateOfType<NavigatorState>();
    if (navigatorContext == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (WidgetsBinding.instance.lifecycleState != null) {
          _showConnectivityBanner(online);
        }
      });
      return;
    }

    if (_currentToast != null) {
      toastification.dismiss(_currentToast!);
      _currentToast = null;
    }

    try {
      _currentToast = toastification.showCustom(
        autoCloseDuration: online ? const Duration(seconds: 4) : null,
        alignment: Alignment.topCenter,
        builder: (context, holder) {
          return SafeArea(
            child: Material(
              color: Colors.transparent,
              child: Container(
                margin: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: online ? AppColors.success : AppColors.error,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Icon(
                      online ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        online
                            ? 'Back online. Connection restored.'
                            : 'No internet connection. Please check your network.',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (!online)
                      IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () {
                          toastification.dismiss(holder);
                          _currentToast = null;
                        },
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    } catch (e) {
      debugPrint('Connectivity: Failed to show toastification: $e');
    }
  }

  @override
  void dispose() {
    _pendingStatusTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}
