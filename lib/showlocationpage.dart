import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'loginuserpage.dart';
// import 'package:google_maps_flutter/google_maps_flutter.dart'; // 👉 ชั่วคราวยังไม่ใช้ แผนที่ เลยคอมเมนท์ import ไว้ก่อน

class ShowLocationPage extends StatefulWidget {
  const ShowLocationPage({super.key});
  @override
  State<ShowLocationPage> createState() => _ShowLocationPageState();
}

class _ShowLocationPageState extends State<ShowLocationPage> {
  final _searchCtrl = TextEditingController();

  // ✅ รายการร้าน (เพิ่มหลายร้าน)
  final List<_Shop> _shops = const [
    _Shop(name: "สวนผักปลอดสาร A", lat: 18.7950, lng: 98.9980),
    _Shop(name: "Green Veggie Market", lat: 18.7820, lng: 98.9905),
    _Shop(name: "Organic Corner", lat: 18.7765, lng: 98.9800),
    _Shop(name: "ร้านผักไร้สารพิษ บ้านสวน", lat: 18.8002, lng: 98.9751),
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openGoogleMaps(double lat, double lng) async {
    final url = Uri.parse("https://www.google.com/maps/dir/?api=1&destination=$lat,$lng");
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      debugPrint("ไม่สามารถเปิด Google Maps ได้");
    }
  }

  void _onSearch(String q) {
    // TODO: ใส่ลอจิกค้นหาร้านจริง (เช่น กรอง _shops ตามคำค้น)
    debugPrint("ค้นหา: $q");
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text("ร้านค้าผักปลอดสารพิษ", style: TextStyle(fontSize: 24)),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        actions: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Colors.black, width: 1.5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              backgroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const Loginuserpage()), // 👈 ไปหน้า Loginuserpage
              );
            },
            child: const Text("เข้าสู่ระบบ", style: TextStyle(color: Colors.black, fontSize: 16)),
          ),
          const SizedBox(width: 8),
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
                  hintText: "ค้นหาร้านขายผักปลอดสารพิษใกล้ฉัน...",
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
          // 🔲 พื้นที่แผนที่เดิม — คอมเมนต์ไว้ก่อนตามที่ขอ
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey, width: 2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Center(
                child: Text(
                  "พื้นที่แผนที่ (ปิดไว้ชั่วคราว)",
                  style: TextStyle(color: Colors.grey, fontSize: 16),
                ),
              ),
            ),
          ),

          // ✅ รายชื่อร้าน + ปุ่มนำทาง (แสดงหลายร้าน)
          Expanded(
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 5)],
              ),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                itemCount: _shops.length,
                separatorBuilder: (_, __) => const Divider(height: 16),
                itemBuilder: (context, index) {
                  final s = _shops[index];
                  return Row(
                    children: [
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
                        onPressed: () => _openGoogleMaps(s.lat, s.lng),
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

// ✅ โมเดลร้านเล็กๆ
class _Shop {
  final String name;
  final double lat;
  final double lng;
  const _Shop({required this.name, required this.lat, required this.lng});
}
