import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'loginuserpage.dart';
import 'shoppage.dart';
import 'package:geolocator/geolocator.dart';

class ShowLocationPage extends StatefulWidget {
  const ShowLocationPage({super.key});
  @override
  State<ShowLocationPage> createState() => _ShowLocationPageState();
}

class _ShowLocationPageState extends State<ShowLocationPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  final Completer<GoogleMapController> _mapCtrl =
      Completer<GoogleMapController>();

  // ✅ ตัวอย่างข้อมูลร้าน: มี flag passed = ตรวจผ่านหรือไม่
  final List<_Shop> _allShops = const [
    _Shop(name: "สวนผักปลอดสาร A", pos: LatLng(18.7950, 98.9980), passed: true),
    _Shop(
      name: "Green Veggie Market",
      pos: LatLng(19.685705120322442, 99.74614903831981),
      passed: true,
    ),
    _Shop(
      name: "Organic Corner",
      pos: LatLng(19.962894575302546, 99.85369052951904),
      passed: true,
    ),
    _Shop(
      name: "ร้านผักไร้สารพิษ บ้านสวน",
      pos: LatLng(19.96250129170795, 99.85480096407295),
      passed: true,
    ),
  ];

  List<_Shop> _visibleShops = [];
  int? _shopId;
  bool _loading = true;

  // กล้องเริ่มต้น: โฟกัสเชียงใหม่โดยประมาณ
  static const _kInitialCam = CameraPosition(
    target: LatLng(18.7900, 98.9930),
    zoom: 12,
  );

  @override
  void initState() {
    super.initState();
    _visibleShops = _allShops.where((s) => s.passed).toList(); // แสดงเฉพาะที่ "ตรวจผ่าน"
    _loadShopId();
  }

  Future<void> _loadShopId() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _shopId = prefs.getInt('shop_id');
      _loading = false;
    });
  }

  @override
  void dispose() {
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

  void _onSearch(String q) async {
    final query = q.trim().toLowerCase();
    setState(() {
      _visibleShops = _allShops
          .where((s) => s.passed)
          .where((s) => s.name.toLowerCase().contains(query))
          .toList();
    });
    await _fitAllMarkers();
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
        onTap: () {
          // แตะที่หมุดก็เปิดได้เช่นกัน (เผื่ออยากทำอย่างอื่นในอนาคต)
        },
      );
    }).toSet();
  }

  Future<void> _fitAllMarkers() async {
    if (_visibleShops.isEmpty) return;
    final ctrl = await _mapCtrl.future;

    final bounds = _computeBounds(_visibleShops.map((e) => e.pos).toList());
    final cameraUpdate = CameraUpdate.newLatLngBounds(bounds, 80); // padding
    await ctrl.animateCamera(cameraUpdate);
  }

  LatLngBounds _computeBounds(List<LatLng> points) {
    // ✅ ใช้จุดแรกเป็นค่าเริ่มต้น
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
        _loadShopId(); // refresh เมื่อกลับจากหน้า login
      },
      child: const Text(
        "เข้าสู่ระบบ",
        style: TextStyle(color: Colors.black, fontSize: 16),
      ),
    );

    final profileIcon = IconButton(
      tooltip: 'ร้านของฉัน',
      onPressed: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const Shoppage()),
        );
        _loadShopId();
      },
      icon: const Icon(Icons.person, color: Colors.black),
    );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(
          "ร้านค้าผักปลอดสารพิษshowlocationpage.dart",
          style: TextStyle(fontSize: 24),
        ),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        actions: [
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: (_shopId != null && _shopId! > 0)
                  ? profileIcon
                  : loginButton,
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
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                ),
                textInputAction: TextInputAction.search,
                onSubmitted: _onSearch,
              ),
            ),
          ),
        ),
      ),

      body: Column(
        children: [
          // 🔎 แผนที่จริง
          Expanded(
            flex: 3,
            child: Stack(
              children: [
                GoogleMap(
                  initialCameraPosition: _kInitialCam,
                  mapType: MapType.normal,
                  markers: _markers,
                  myLocationEnabled:
                      false, // ถ้าจะเปิดตำแหน่งปัจจุบัน ให้ขอ permission ก่อน
                  myLocationButtonEnabled: true,
                  zoomControlsEnabled: false,
                  onMapCreated: (c) async {
                    if (!_mapCtrl.isCompleted) _mapCtrl.complete(c);
                    // ซูมเห็นทุกหมุดเมื่อโหลดแผนที่เสร็จ
                    await Future.delayed(const Duration(milliseconds: 300));
                    await _fitAllMarkers();
                  },
                ),

                // ปุ่มดูหมุดทั้งหมด
                Positioned(
                  right: 12,
                  top: 12,
                  child: FloatingActionButton.extended(
                    heroTag: "fit_all",
                    onPressed: _fitAllMarkers,
                    label: const Text("ดูหมุดทั้งหมด"),
                    icon: const Icon(Icons.center_focus_strong),
                  ),
                ),
              ],
            ),
          ),

          // 📃 รายการร้าน (เฉพาะที่ตรวจผ่าน + ตามผลค้นหา)
          Expanded(
            flex: 2,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 5)],
              ),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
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
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () => _openGoogleMaps(s.pos),
                        icon: const Icon(Icons.directions, color: Colors.white),
                        label: const Text(
                          "นำทาง",
                          style: TextStyle(color: Colors.white),
                        ),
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
  final LatLng pos; // ✅ เก็บละติจูด+ลองจิจูดไว้ในตัวแปรเดียว
  final bool passed;

  const _Shop({
    required this.name,
    required this.pos,
    required this.passed,
  });
}
