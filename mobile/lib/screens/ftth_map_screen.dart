import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class FtthMapScreen extends StatefulWidget {
  const FtthMapScreen({super.key});

  @override
  State<FtthMapScreen> createState() => _FtthMapScreenState();
}

class _FtthMapScreenState extends State<FtthMapScreen> {
  final MapController _mapCtrl = MapController();
  bool _loading = true;
  bool _satellite = false;
  bool _addOdpMode = false;
  List<Map<String, dynamic>> _odps = [];
  List<Map<String, dynamic>> _customers = [];

  LatLng _center = const LatLng(-7.6494, 111.3396); // Default Magetan / Jawa Timur

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([
        ApiService.instance.getOdps().catchError((_) => <Map<String, dynamic>>[]),
        ApiService.instance.getCustomers().catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      final odps = res[0];
      final custs = res[1];
      LatLng? firstPos;
      for (final o in odps) {
        final lat = double.tryParse(o['latitude']?.toString() ?? '');
        final lng = double.tryParse(o['longitude']?.toString() ?? '');
        if (lat != null && lng != null) {
          firstPos = LatLng(lat, lng);
          break;
        }
      }
      setState(() {
        _odps = odps;
        _customers = custs;
        if (firstPos != null) _center = firstPos;
        _loading = false;
      });
      if (firstPos != null) {
        _mapCtrl.move(firstPos, 15.5);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _goToMyLocation() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Izin lokasi GPS ditolak')),
        );
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      _mapCtrl.move(LatLng(pos.latitude, pos.longitude), 17);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('GPS Error: $e')));
    }
  }

  Future<void> _promptCreateOdp(LatLng point) async {
    final nameCtrl = TextEditingController();
    final capCtrl = TextEditingController(text: '8');
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Titik ODP Baru'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Koordinat: ${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}',
              style: const TextStyle(fontSize: 11.5, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Nama ODP (Misal: ODP-01-UTARA)')),
            const SizedBox(height: 10),
            TextField(controller: capCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Kapasitas Port (8/16)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx);
              try {
                await ApiService.instance.createOdp(
                  name: nameCtrl.text.trim(),
                  latitude: point.latitude,
                  longitude: point.longitude,
                  capacity: int.tryParse(capCtrl.text) ?? 8,
                );
                if (!mounted) return;
                setState(() => _addOdpMode = false);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('ODP berhasil ditambahkan!'), backgroundColor: AppColors.success),
                );
                _load();
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: AppColors.danger),
                );
              }
            },
            child: const Text('Simpan ODP'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Map<int, LatLng> odpCoordMap = {};
    final List<Marker> markers = [];
    final List<Polyline> fiberLines = [];

    for (final o in _odps) {
      final lat = double.tryParse(o['latitude']?.toString() ?? '');
      final lng = double.tryParse(o['longitude']?.toString() ?? '');
      if (lat == null || lng == null) continue;
      final id = (o['id'] as num?)?.toInt();
      final pos = LatLng(lat, lng);
      if (id != null) odpCoordMap[id] = pos;

      markers.add(
        Marker(
          point: pos,
          width: 44,
          height: 44,
          child: GestureDetector(
            onTap: () => _showInfoSheet(
              title: o['name']?.toString() ?? 'ODP',
              subtitle: 'Port Terpakai: ${o['used_ports'] ?? 0} / ${o['capacity'] ?? 8}\nKoordinat: $lat, $lng',
              color: AppColors.primary,
              icon: Icons.hub_rounded,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.5), blurRadius: 8)],
              ),
              child: const Icon(Icons.hub_rounded, color: Colors.white, size: 22),
            ),
          ),
        ),
      );
    }

    // Garis Backbone antar ODP jika ada parent_id
    for (final o in _odps) {
      final id = (o['id'] as num?)?.toInt();
      final parentId = (o['parent_id'] as num?)?.toInt();
      if (id != null && parentId != null && odpCoordMap.containsKey(id) && odpCoordMap.containsKey(parentId)) {
        fiberLines.add(
          Polyline(
            points: [odpCoordMap[parentId]!, odpCoordMap[id]!],
            color: AppColors.warning,
            strokeWidth: 3.5,
          ),
        );
      }
    }

    // Marker pelanggan & dropcore fiber ke ODP
    for (final c in _customers) {
      final lat = double.tryParse(c['latitude']?.toString() ?? '');
      final lng = double.tryParse(c['longitude']?.toString() ?? '');
      if (lat == null || lng == null) continue;
      final pos = LatLng(lat, lng);
      final isIsolated = (c['status'] ?? '').toString().toUpperCase() == 'ISOLATED';
      final color = isIsolated ? AppColors.danger : AppColors.success;

      final odpId = (c['odp_id'] as num?)?.toInt();
      if (odpId != null && odpCoordMap.containsKey(odpId)) {
        fiberLines.add(
          Polyline(
            points: [odpCoordMap[odpId]!, pos],
            color: AppColors.primary.withValues(alpha: 0.85),
            strokeWidth: 2.2,
          ),
        );
      }

      markers.add(
        Marker(
          point: pos,
          width: 34,
          height: 34,
          child: GestureDetector(
            onTap: () => _showInfoSheet(
              title: c['name']?.toString() ?? 'Pelanggan',
              subtitle: 'PPPoE: ${c['pppoe_username'] ?? '-'}\nStatus: ${c['status'] ?? 'ACTIVE'}\nRx Power: ${c['rx'] ?? '-'} dBm',
              color: color,
              icon: Icons.home_rounded,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(Icons.home_rounded, color: Colors.white, size: 17),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Peta FTTH & Fiber Optic'),
        actions: [
          IconButton(
            onPressed: () => setState(() => _satellite = !_satellite),
            icon: Icon(_satellite ? Icons.map_rounded : Icons.satellite_alt_rounded),
            tooltip: 'Mode Satelit / Jalan',
          ),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.small(
            heroTag: 'gps',
            onPressed: _goToMyLocation,
            backgroundColor: AppColors.cardDark,
            child: const Icon(Icons.my_location_rounded, color: AppColors.primary),
          ),
          const SizedBox(height: 10),
          FloatingActionButton.extended(
            heroTag: 'odp',
            onPressed: () => setState(() => _addOdpMode = !_addOdpMode),
            backgroundColor: _addOdpMode ? AppColors.warning : AppColors.primary,
            foregroundColor: Colors.white,
            icon: Icon(_addOdpMode ? Icons.close_rounded : Icons.add_location_alt_rounded),
            label: Text(_addOdpMode ? 'Batal Tap Peta' : 'Tambah ODP'),
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapCtrl,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 14.5,
              onTap: (_, point) {
                if (_addOdpMode) _promptCreateOdp(point);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: _satellite
                    ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
                    : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.jarfi.noc.jarfi_mobile',
              ),
              PolylineLayer(polylines: fiberLines),
              MarkerLayer(markers: markers),
            ],
          ),
          if (_addOdpMode)
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warning,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'Mode Tambah ODP Aktif: Ketuk lokasi pada peta untuk menempatkan ODP baru.',
                  style: TextStyle(color: Colors.black, fontWeight: FontWeight.w800, fontSize: 12.5),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          Positioned(
            bottom: 16,
            left: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceDark.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderDark),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _legend(AppColors.primary, 'ODP (${_odps.length})'),
                  const SizedBox(width: 10),
                  _legend(AppColors.success, 'Aktif'),
                  const SizedBox(width: 10),
                  _legend(AppColors.danger, 'Isolir'),
                ],
              ),
            ),
          ),
          if (_loading) const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }

  Widget _legend(Color c, String label) {
    return Row(
      children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w700)),
      ],
    );
  }

  void _showInfoSheet({required String title, required String subtitle, required Color color, required IconData icon}) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            CircleAvatar(radius: 26, backgroundColor: color.withValues(alpha: 0.2), child: Icon(icon, color: color, size: 28)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: const TextStyle(fontSize: 13, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
