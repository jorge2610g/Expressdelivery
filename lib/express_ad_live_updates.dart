import 'dart:async';
import 'package:flutter/widgets.dart' show WidgetsBinding, AppLifecycleState;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/supabase_client.dart';

/// Changes carry only revision metadata. Creatives are re-read via scoped RPCs.
class ExpressAdLiveUpdates {
  static final _zones = <(String?, String), AdRevisionHub>{};
  late final void Function() dispose;

  ExpressAdLiveUpdates(String zoneId, void Function() refresh) {
    final key = (supabase.auth.currentUser?.id, zoneId);
    final hub = _zones.putIfAbsent(
      key,
      () => AdRevisionHub(
        (notify) => _ZoneWatch(zoneId, notify).dispose,
        () => _zones.remove(key),
      ),
    );
    dispose = hub.listen(refresh);
  }
}

/// Share only revision events. Each placement still reads its own authorized data.
class AdRevisionHub {
  AdRevisionHub(this.start, this.onEmpty);
  final void Function() Function(void Function()) start;
  final void Function() onEmpty;
  final _listeners = <Object, void Function()>{};
  void Function()? _stop;

  void Function() listen(void Function() refresh) {
    final id = Object();
    _listeners[id] = refresh;
    _stop ??= start(() {
      for (final key in _listeners.keys.toList()) {
        _listeners[key]?.call();
      }
    });
    return () {
      if (_listeners.remove(id) == null || _listeners.isNotEmpty) return;
      onEmpty();
      _stop?.call();
      _stop = null;
    };
  }
}

bool allowAdRefresh(AppLifecycleState? state) =>
    state != AppLifecycleState.hidden &&
    state != AppLifecycleState.paused &&
    state != AppLifecycleState.detached;

class _ZoneWatch {
  RealtimeChannel? _channel;
  Timer? _debounce;
  Timer? _recovery;
  bool _disposed = false;

  _ZoneWatch(String zoneId, void Function() refresh) {
    void changed() {
      if (_disposed) return;
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 150), () {
        final state = WidgetsBinding.instance.lifecycleState;
        if (!_disposed && allowAdRefresh(state)) refresh();
      });
    }

    _channel = supabase
        .channel('ads-$zoneId-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'express_ad_revisions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'zone_id',
            value: zoneId,
          ),
          callback: (_) => changed(),
        )
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) changed();
        });
    // Scheduled campaigns and reconnects still reconcile if a socket was lost.
    _recovery = Timer.periodic(const Duration(seconds: 30), (_) => changed());
  }

  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _recovery?.cancel();
    final channel = _channel;
    if (channel != null) unawaited(supabase.removeChannel(channel));
  }
}
