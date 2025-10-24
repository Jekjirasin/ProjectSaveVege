import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

// ✅ หน้าล็อกอิน
import 'loginuserpage.dart';
// ✅ หน้าร้านค้า (มีอยู่แล้ว)
import 'shoppage.dart';

class ShowLocationPage extends StatefulWidget {
  const ShowLocationPage({super.key});
  @override
  State<ShowLocationPage> createState() => _ShowLocationPageState();
}

class _ShowLocationPageState extends State<ShowLocationPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  final Completer<GoogleMapController> _mapCtrl = Completer<GoogleMapController>();

  final List<_Shop> _allShops = [];
  List<_Shop> _visibleShops = [];
  int? _shopId;
  bool _loading = true;

  static const _kInitialCam = CameraPosition(
    target: LatLng(18.7900, 98.9930),
    zoom: 12,
  );

  String _query = "";
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loadShopId();
    _fetchFromApi(); // ✅ ดึงข้อมูลจริงจาก backend
    _searchCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  Future<void> _loadShopId() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _shopId = prefs.getInt('shop_id');
      _loading = false;
    });
  }

  // ✅ รวม URL ให้ปลอดภัย (กัน space / slash เกิน)
  String _joinUrl(String base, String path) {
    final b = base.trim().replaceAll(RegExp(r'/+$'), '');
    final p = path.trim().replaceAll(RegExp(r'^/+'), '');
    return '$b/$p';
  }

  // ✅ ดึงข้อมูลจาก API /results/map-pins
  Future<void> _fetchFromApi() async {
    try {
      final base = (dotenv.env['BACKEND_API_URL'] ?? 'http://10.0.2.2:8081/api').trim();
      final url = _joinUrl(base, '/results/map-pins');
      debugPrint('🌐 GET $url');

      final res = await Dio().get(url);
      if (res.statusCode == 200 && res.data is List) {
        final List data = res.data as List;
        final List<_Shop> shops = [];

        for (final item in data) {
          final name = (item['shopName'] ?? '').toString().trim();
          final loc = (item['location'] ?? '').toString().trim();
          if (name.isEmpty || loc.isEmpty) continue;

          final parts = loc.split(',');
          if (parts.length != 2) continue;
          final lat = double.tryParse(parts[0].trim());
          final lng = double.tryParse(parts[1].trim());
          if (lat == null || lng == null) continue;

          shops.add(_Shop(name: name, pos: LatLng(lat, lng), passed: true));
        }

        setState(() {
          _allShops
            ..clear()
            ..addAll(shops);
          _visibleShops = List.from(shops);
        });

        debugPrint("✅ โหลดข้อมูลร้านสำเร็จ: ${shops.length} ร้าน");
      } else {
        debugPrint("⚠️ ไม่พบข้อมูลร้าน / response ไม่ถูกต้อง (${res.statusCode})");
      }
    } catch (e) {
      debugPrint("❌ เกิดข้อผิดพลาดในการโหลดร้านจาก API: $e");
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openGoogleMaps(LatLng target) async {
    final url = Uri.parse(
      "https://www.google.com/maps/dir/?api=1&destination=${target.latitude},${target.longitude}",
    );
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      debugPrint("ไม่สามารถเปิด Google Maps ได้");
    }
  }

  Future<void> _applyFilterAndZoom({bool animateToFirstIfSingle = true}) async {
    final q = _query.trim().toLowerCase();

    setState(() {
      _visibleShops = _allShops
          .where((s) => s.passed)
          .where((s) => s.name.toLowerCase().contains(q))
          .toList();
    });

    final ctrl = await _mapCtrl.future;

    if (_visibleShops.isEmpty) {
      await ctrl.animateCamera(CameraUpdate.newCameraPosition(_kInitialCam));
      return;
    }

    if (_visibleShops.length == 1 && animateToFirstIfSingle) {
      await ctrl.animateCamera(
        CameraUpdate.newLatLngZoom(_visibleShops.first.pos, 15),
      );
    } else {
      await _fitAllMarkers();
    }
  }

  void _onSearchChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      _query = text;
      await _applyFilterAndZoom(animateToFirstIfSingle: false);
    });
  }

  Future<void> _onSearchSubmitted(String text) async {
    _debounce?.cancel();
    _query = text;
    await _applyFilterAndZoom(animateToFirstIfSingle: true);
  }

  Future<void> _clearSearch() async {
    _debounce?.cancel();
    _searchCtrl.clear();
    _query = "";
    await _applyFilterAndZoom(animateToFirstIfSingle: false);
  }

  Set<Marker> get _markers {
    return _visibleShops.map((s) {
      return Marker(
        markerId: MarkerId('shop_${s.name}_${s.pos.latitude}_${s.pos.longitude}'),
        position: s.pos,
        infoWindow: InfoWindow(
          title: s.name,
          snippet: "แตะเพื่อเปิดเส้นทาง",
          onTap: () => _openGoogleMaps(s.pos),
        ),
      );
    }).toSet();
  }

  Future<void> _fitAllMarkers() async {
    if (_visibleShops.isEmpty) return;
    final ctrl = await _mapCtrl.future;

    if (_visibleShops.length == 1) {
      await ctrl.animateCamera(
        CameraUpdate.newLatLngZoom(_visibleShops.first.pos, 15),
      );
      return;
    }

    try {
      final bounds = _computeBounds(_visibleShops.map((e) => e.pos).toList(), pad: 0.001);
      final cameraUpdate = CameraUpdate.newLatLngBounds(bounds, 80);
      await ctrl.animateCamera(cameraUpdate);
    } catch (_) {
      await ctrl.animateCamera(
        CameraUpdate.newLatLngZoom(_visibleShops.first.pos, 15),
      );
    }
  }

  LatLngBounds _computeBounds(List<LatLng> points, {double pad = 0}) {
    double south = points.first.latitude;
    double north = points.first.latitude;
    double west = points.first.longitude;
    double east = points.first.longitude;

    for (final p in points.skip(1)) {
      if (p.latitude < south) south = p.latitude;
      if (p.latitude > north) north = p.latitude;
      if (p.longitude < west) west = p.longitude;
      if (p.longitude > east) east = p.longitude;
    }

    if ((north - south).abs() < 1e-9) {
      north += pad;
      south -= pad;
    }
    if ((east - west).abs() < 1e-9) {
      east += pad;
      west -= pad;
    }

    return LatLngBounds(
      southwest: LatLng(south, west),
      northeast: LatLng(north, east),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loginButton = OutlinedButton(
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: Colors.black, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        backgroundColor: Colors.white,
      ),
      onPressed: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const Loginuserpage()),
        );
        if (!mounted) return;
        await _loadShopId();
      },
      child: const Text("เข้าสู่ระบบ", style: TextStyle(color: Colors.black, fontSize: 16)),
    );

    final profileIcon = IconButton(
      tooltip: 'ร้านของฉัน',
      onPressed: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const Shoppage()),
        );
        await _loadShopId();
      },
      icon: const Icon(Icons.person, color: Colors.black),
    );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text("ร้านค้าผักปลอดสารพิษ", style: TextStyle(fontSize: 24)),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        actions: [
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Center(
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: (_shopId != null && _shopId! > 0) ? profileIcon : loginButton,
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Material(
              elevation: 2,
              borderRadius: BorderRadius.circular(30),
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: "ค้นหาร้านที่ตรวจผ่าน...",
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: (_searchCtrl.text.isNotEmpty)
                      ? IconButton(
                          tooltip: 'ล้าง',
                          onPressed: _clearSearch,
                          icon: const Icon(Icons.cancel_rounded),
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                ),
                textInputAction: TextInputAction.search,
                onChanged: _onSearchChanged,
                onSubmitted: _onSearchSubmitted,
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            flex: 3,
            child: Stack(
              children: [
                GoogleMap(
                  initialCameraPosition: _kInitialCam,
                  mapType: MapType.normal,
                  markers: _markers,
                  myLocationEnabled: false,
                  myLocationButtonEnabled: true,
                  zoomControlsEnabled: false,
                  onMapCreated: (c) async {
                    if (!_mapCtrl.isCompleted) _mapCtrl.complete(c);
                    await Future.delayed(const Duration(milliseconds: 300));
                    await _fitAllMarkers();
                  },
                ),
                Positioned(
                  right: 12,
                  top: 12,
                  child: FloatingActionButton.extended(
                    heroTag: "fit_all",
                    onPressed: () async {
                      if (_visibleShops.isEmpty) {
                        final ctrl = await _mapCtrl.future;
                        await ctrl.animateCamera(CameraUpdate.newCameraPosition(_kInitialCam));
                      } else {
                        await _fitAllMarkers();
                      }
                    },
                    label: const Text("ดูหมุดทั้งหมด"),
                    icon: const Icon(Icons.center_focus_strong),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 5)],
              ),
              child: (_visibleShops.isEmpty)
                  ? const _EmptyResult()
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      itemCount: _visibleShops.length,
                      separatorBuilder: (_, __) => const Divider(height: 16),
                      itemBuilder: (context, index) {
                        final s = _visibleShops[index];
                        return Row(
                          children: [
                            const Icon(Icons.verified, color: Colors.green, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                s.name,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 12),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              onPressed: () => _openGoogleMaps(s.pos),
                              icon: const Icon(Icons.directions, color: Colors.white),
                              label: const Text("นำทาง", style: TextStyle(color: Colors.white)),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
      backgroundColor: const Color(0xFFEFEFEF),
    );
  }
}

class _Shop {
  final String name;
  final LatLng pos;
  final bool passed;

  const _Shop({required this.name, required this.pos, required this.passed});
}

class _EmptyResult extends StatelessWidget {
  const _EmptyResult();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off_rounded, size: 42, color: Colors.black45),
            SizedBox(height: 12),
            Text("ไม่พบร้านที่ตรงกับคำค้นหา", style: TextStyle(fontSize: 16, color: Colors.black54)),
          ],
        ),
      ),
    );
  }
}
