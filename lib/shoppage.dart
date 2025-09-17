import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safevege/config/api_service.dart'; // ✅ ใช้ Dio ที่ตั้งค่าไว้

import 'requestpage.dart';
import 'certificatepage.dart';
import 'shopeditpage.dart';

class Shoppage extends StatefulWidget {
  const Shoppage({super.key});

  @override
  State<Shoppage> createState() => _ShoppageState();
}

class _ShoppageState extends State<Shoppage> {
  int? _shopId;
  Shop? _shop; // ✅ เก็บข้อมูลร้านจาก API
  bool _loading = true; // โหลดค่า shop_id ครั้งแรก
  bool _fetching = false; // กำลังโหลดข้อมูลร้านจาก API
  String? _error; // เก็บ error ขณะดึงข้อมูล

  /// 🔖 ตัวอย่างข้อมูลสถานะผัก (ถ้าคุณมี API จริง ให้แทนที่ส่วนนี้ด้วยข้อมูลจาก API)
  final List<String> _pendingVeggies = const ["คะน้า", "ผักบุ้ง"];
  final List<String> _passedVeggies = const ["แตงกวา", "มะเขือเทศ"];
  final String _appointmentDateText = "00/00/0000";

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _loadShopId();
    if (_shopId != null && _shopId! > 0) {
      await _fetchShop();
    }
  }

  Future<void> _loadShopId() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getInt('shop_id');
    setState(() {
      _shopId = id;
      _loading = false;
    });
  }

  Future<void> _fetchShop() async {
    if (_shopId == null || _shopId! <= 0) return;

    setState(() {
      _fetching = true;
      _error = null;
    });

    try {
      final res = await ApiService.dio.get('/shops/$_shopId');
      final data = res.data;

      if (data is Map<String, dynamic>) {
        setState(() => _shop = Shop.fromMap(data));
      } else {
        setState(() => _error = 'รูปแบบข้อมูลไม่ถูกต้อง');
      }
    } catch (e) {
      setState(() => _error = 'โหลดข้อมูลไม่สำเร็จ: $e');
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  /// ✅ แสดงป๊อปอัปยืนยันการออกจากระบบ
  Future<void> _confirmLogout() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false, // ต้องกดปุ่มเท่านั้นถึงจะปิด
      builder: (ctx) {
        return AlertDialog(
          title: const Text('ยืนยันการออกจากระบบ'),
          content: const Text('คุณต้องการออกจากระบบใช่หรือไม่?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('ยกเลิก'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('ยืนยัน'),
            ),
          ],
        );
      },
    );

    if (ok == true) {
      await _logout(); // ถ้ายืนยันค่อยไปลบค่าและนำทาง
    }
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('shop_id');
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/loginuserpage', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final lightBg = const Color(0xFFE7F5E7);

    // ช่วงกำลังโหลด shop_id จาก SharedPreferences
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    // ไม่พบ shop_id
    if (_shopId == null || _shopId! <= 0) {
      return Scaffold(
        appBar: AppBar(
          title: const Text(
            "ข้อมูลร้านค้าของฉัน",
            style: TextStyle(fontSize: 24),
          ),
          backgroundColor: const Color.fromARGB(255, 129, 236, 132),
          centerTitle: true,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  "ไม่พบ shop_id กรุณาเข้าสู่ระบบใหม่",
                  style: TextStyle(fontSize: 18, color: Colors.red),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pushNamedAndRemoveUntil(
                        context, '/loginuserpage', (route) => false);
                  },
                  child: const Text("ไปหน้าเข้าสู่ระบบ"),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // ✅ ครอบด้วย WillPopScope: กด Back แล้วให้กลับหน้า showlocation
    return WillPopScope(
      onWillPop: () async {
        Navigator.pushNamedAndRemoveUntil(context, '/showlocation', (route) => false);
        return false;
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            "ข้อมูลร้านค้าของฉัน",
            style: TextStyle(fontSize: 24),
          ),
          backgroundColor: const Color.fromARGB(255, 129, 236, 132),
          centerTitle: true,
          actions: [
            IconButton(
              tooltip: 'ออกจากระบบ',
              icon: const Icon(Icons.logout),
              onPressed: _confirmLogout, // ⬅ ใช้ป๊อปอัปยืนยันก่อน
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _fetchShop,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                // การ์ดข้อมูลร้าน
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: lightBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _shop?.shopName ?? "ร้านของฉัน",
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _buildAddress(_shop),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 16, height: 1.3),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _shop?.phone?.trim().isNotEmpty == true ? _shop!.phone! : "-",
                        style: const TextStyle(fontSize: 16),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(_error!, style: const TextStyle(color: Colors.red)),
                        const SizedBox(height: 6),
                        OutlinedButton(
                          onPressed: _fetching ? null : _fetchShop,
                          child: const Text("ลองใหม่"),
                        ),
                      ],
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () async {
                            final bool? updated = await Navigator.push<bool>(
                              context,
                              MaterialPageRoute(builder: (_) => const Shopeditpage()),
                            );
                            if (updated == true && mounted) {
                              await _fetchShop(); // ✅ โหลดข้อมูลจาก API ใหม่
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('อัปเดตข้อมูลร้านเรียบร้อย')),
                              );
                            }
                          },
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            side: const BorderSide(color: Colors.grey),
                            backgroundColor: Colors.white,
                          ),
                          child: const Text(
                            "แก้ไขข้อมูล",
                            style: TextStyle(color: Colors.black),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // ปุ่มส่งคำขอตรวจ
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const Requestpage()));
                    },
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      backgroundColor: const Color(0xFF47A7F5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      "ส่งคำขอตรวจ",
                      style: TextStyle(fontSize: 16, color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // =======================
                // SECTION สถานะผัก แยกหมวด
                // =======================
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: lightBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // หมวด: รอตรวจ
                      const Text(
                        "ผักที่รอตรวจ",
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                      const SizedBox(height: 10),
                      _PendingCard(
                        items: _pendingVeggies,
                        appointmentDateText: _appointmentDateText,
                      ),
                      const SizedBox(height: 16),

                      // หมวด: ตรวจผ่านแล้ว
                      const Text(
                        "ผักที่ตรวจผ่าน",
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                      const SizedBox(height: 10),
                      _PassedCard(items: _passedVeggies),

                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const Certificate()),
                            );
                          },
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            side: const BorderSide(color: Colors.grey, width: 1.2),
                            backgroundColor: Colors.white,
                          ),
                          child: const Text(
                            "ดาวน์โหลดใบรับรอง",
                            style: TextStyle(color: Colors.black),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
        backgroundColor: const Color(0xFFF5F5F5),
      ),
    );
  }

  String _buildAddress(Shop? s) {
    if (s == null) return "-";
    final hn = _orEmpty(s.houseNumber);
    final moo = _orEmpty(s.moo);
    final street = _orEmpty(s.street);
    final tumbon = _orEmpty(s.tumbon);
    final amper = _orEmpty(s.amper);
    final province = _orEmpty(s.province);

    final line1 = [
      if (hn.isNotEmpty) "บ้านเลขที่ $hn",
      if (moo.isNotEmpty) "หมู่ $moo",
      if (street.isNotEmpty) street,
    ].join(" ");

    final line2 = [
      if (tumbon.isNotEmpty) "ตำบล $tumbon",
      if (amper.isNotEmpty) "อำเภอ $amper",
      if (province.isNotEmpty) "จังหวัด $province",
    ].join(" ");

    final address = [line1, line2].where((e) => e.trim().isNotEmpty).join("\n");
    return address.isNotEmpty ? address : "-";
  }

  String _orEmpty(String? v) => v?.trim() ?? "";
}

/// ===== Model ง่าย ๆ สำหรับร้านค้า =====
class Shop {
  final int id;
  final String shopName;
  final String? ownerFname;
  final String? ownerLname;
  final String? houseNumber;
  final String? moo;
  final String? street;
  final String? tumbon;
  final String? amper;
  final String? province;
  final String? phone;

  Shop({
    required this.id,
    required this.shopName,
    this.ownerFname,
    this.ownerLname,
    this.houseNumber,
    this.moo,
    this.street,
    this.tumbon,
    this.amper,
    this.province,
    this.phone,
  });

  factory Shop.fromMap(Map<String, dynamic> json) {
    return Shop(
      id: (json['id'] ?? json['shop_id']) is int
          ? (json['id'] ?? json['shop_id'])
          : int.tryParse((json['id'] ?? json['shop_id']).toString()) ?? 0,
      // ✅ รองรับทั้ง camelCase และ snake_case
      shopName: (json['shopName'] ?? json['shop_name'] ?? '').toString(),
      ownerFname: (json['ownerFname'] ?? json['shop_ownerfname'])?.toString(),
      ownerLname: (json['ownerLname'] ?? json['shop_ownerlname'])?.toString(),
      houseNumber: (json['houseNumber'] ?? json['shop_housenumber'])?.toString(),
      moo: (json['moo'] ?? json['shop_moo'])?.toString(),
      street: (json['street'] ?? json['shop_street'])?.toString(),
      tumbon: (json['tumbon'] ?? json['shop_tumbon'])?.toString(),
      amper: (json['amper'] ?? json['shop_amper'])?.toString(),
      province: (json['province'] ?? json['shop_province'])?.toString(),
      phone: (json['phone'] ?? json['shop_phone'])?.toString(),
    );
  }
}

/// ===============================
/// Widgets สำหรับแยก Section สถานะ
/// ===============================
class _PendingCard extends StatelessWidget {
  final List<String> items;
  final String? appointmentDateText;

  const _PendingCard({
    required this.items,
    this.appointmentDateText,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300, width: 1.2),
      ),
      child: Column(
        children: [
          ...items.map(
            (name) => Padding(
              padding: const EdgeInsets.only(bottom: 8.0),
              child: _StatusRow(
                label: name,
                badgeText: "รอตรวจ",
                badgeColor: const Color(0xFFFFD54F), // เหลือง
                badgeTextColor: Colors.black,
              ),
            ),
          ),
          if (items.isNotEmpty) const SizedBox(height: 6),
          Row(
            children: [
              const Expanded(
                child: Text(
                  "วันนัดตรวจ",
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300, width: 1),
                ),
                child: Text(appointmentDateText ?? "00/00/0000"),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PassedCard extends StatelessWidget {
  final List<String> items;

  const _PassedCard({required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300, width: 1.2),
      ),
      child: Column(
        children: items
            .map(
              (name) => Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: _StatusRow(
                  label: name,
                  badgeText: "ผ่าน",
                  badgeColor: const Color(0xFF4CAF50), // เขียว
                  badgeTextColor: Colors.white,
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  final String label;
  final String badgeText;
  final Color badgeColor;
  final Color badgeTextColor;

  const _StatusRow({
    required this.label,
    required this.badgeText,
    required this.badgeColor,
    this.badgeTextColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: badgeColor,
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 2)],
          ),
          child: Text(
            badgeText,
            style: TextStyle(
              color: badgeTextColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
