import 'dart:async';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter/foundation.dart';

import '../core/table_host.dart';

const _serviceType = '_bluffgame._tcp';

/// A table someone nearby is hosting.
typedef NearbyTable = ({String id, String host, String address, int port});

/// Announces a hosted table on the local network. If the network or platform
/// won't allow it, the room code still works.
class TableAnnouncer {
  BonsoirBroadcast? _broadcast;

  Future<void> start({
    required String hostName,
    required String address,
    required int port,
  }) async {
    try {
      final broadcast = BonsoirBroadcast(
        printLogs: false,
        service: BonsoirService(
          // The address keeps two hosts with the same name apart.
          name: 'Bluff $hostName ${address.split('.').last}',
          type: _serviceType,
          port: port,
          attributes: {
            'v': '$protocolVersion',
            'host': hostName,
            'ip': address,
          },
        ),
      );
      _broadcast = broadcast;
      await broadcast.initialize();
      await broadcast.start();
    } catch (e) {
      debugPrint('Announcing the table failed: $e');
      _broadcast = null;
    }
  }

  Future<void> stop() async {
    final b = _broadcast;
    _broadcast = null;
    try {
      await b?.stop();
    } catch (_) {
      // Already gone.
    }
  }
}

/// Keeps a live list of tables on this network.
class TableFinder extends ValueNotifier<List<NearbyTable>> {
  TableFinder() : super(const []);

  BonsoirDiscovery? _discovery;
  StreamSubscription<BonsoirDiscoveryEvent>? _events;
  bool _wanted = false;

  Future<void> start() async {
    if (_wanted) return;
    _wanted = true;
    value = const [];
    try {
      final discovery = BonsoirDiscovery(type: _serviceType, printLogs: false);
      await discovery.initialize();
      if (!_wanted) return;
      _discovery = discovery;
      _events = discovery.eventStream?.listen((event) {
        final service = event.service;
        if (service == null) return;
        switch (event) {
          case BonsoirDiscoveryServiceFoundEvent():
            service.resolve(discovery.serviceResolver);
          case BonsoirDiscoveryServiceResolvedEvent():
          case BonsoirDiscoveryServiceUpdatedEvent():
            _add(service);
          case BonsoirDiscoveryServiceLostEvent():
            value = [
              for (final t in value)
                if (t.id != service.name) t,
            ];
          default:
        }
      });
      await discovery.start();
    } catch (e) {
      debugPrint('Looking for tables failed: $e');
    }
  }

  void _add(BonsoirService service) {
    final a = service.attributes;
    final address = a['ip'] ?? service.hostAddress;
    if (address == null || a['v'] != '$protocolVersion') return;
    final table = (
      id: service.name,
      host: a['host'] ?? service.name,
      address: address,
      port: service.port,
    );
    value = [
      for (final t in value)
        if (t.id != table.id) t,
      table,
    ];
  }

  Future<void> stop() async {
    _wanted = false;
    final d = _discovery;
    _discovery = null;
    await _events?.cancel();
    _events = null;
    try {
      await d?.stop();
    } catch (_) {
      // Already gone.
    }
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
