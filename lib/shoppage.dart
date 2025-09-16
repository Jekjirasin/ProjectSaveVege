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

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('shop_id');
    if (!mounted) return;
    Navigator.of(context).pop(); // กลับไปหน้าเดิม (เช่น Login)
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
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text("ย้อนกลับ"),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // มี shop_id แล้ว แสดงหน้า
    return Scaffold(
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
            onPressed: _logout,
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
                    const SizedBox(height: 6),

                    const SizedBox(height: 10),
                    Text(
                      _buildAddress(_shop),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, height: 1.3),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _shop?.phone?.trim().isNotEmpty == true
                          ? _shop!.phone!
                          : "-",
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
                            MaterialPageRoute(
                              builder: (_) => const Shopeditpage(),
                            ),
                          );
                          if (updated == true && mounted) {
                            await _fetchShop(); // ✅ โหลดข้อมูลจาก API ใหม่
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('อัปเดตข้อมูลร้านเรียบร้อย'),
                              ),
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
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const Requestpage()),
                    );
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

              // กล่องสถานะทั้งหมด (เดโม)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: lightBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    const _StatusGroup(
                      title: "คะน้ำ",
                      statusText: "รอตรวจ",
                      statusColor: Color(0xFFFFD54F),
                    ),
                    const SizedBox(height: 8),
                    const _StatusGroup(
                      title: "ผักบุ้ง",
                      statusText: "รอตรวจ",
                      statusColor: Color(0xFFFFD54F),
                    ),
                    const SizedBox(height: 10),

                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            "วันนัดตรวจ",
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.grey.shade300,
                              width: 1,
                            ),
                          ),
                          child: const Text("00/00/0000"),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.grey.shade300,
                          width: 1.2,
                        ),
                      ),
                      child: Column(
                        children: const [
                          _StatusRow(
                            label: "แตงกวา",
                            badgeText: "ผ่าน",
                            badgeColor: Color(0xFF4CAF50),
                          ),
                          SizedBox(height: 8),
                          _StatusRow(
                            label: "มะเขือเทศ",
                            badgeText: "ผ่าน",
                            badgeColor: Color(0xFF4CAF50),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const Certificate(),
                            ),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: const BorderSide(
                            color: Colors.grey,
                            width: 1.2,
                          ),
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

    // จัดรูปแบบให้อ่านง่าย มีข้ามบรรทัด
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
      shopName: (json['shopName'] ?? '').toString(),
      ownerFname: json['ownerFname']?.toString(),
      ownerLname: json['ownerLname']?.toString(),
      houseNumber: json['houseNumber']?.toString(),
      moo: json['moo']?.toString(),
      street: json['street']?.toString(),
      tumbon: json['tumbon']?.toString(),
      amper: json['amper']?.toString(),
      province: json['province']?.toString(),
      phone: json['phone']?.toString(),
    );
  }
}

/// ===== Widgets เดิมสำหรับสถานะ =====
class _StatusRow extends StatelessWidget {
  final String label;
  final String badgeText;
  final Color badgeColor;
  const _StatusRow({
    required this.label,
    required this.badgeText,
    required this.badgeColor,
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
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusGroup extends StatelessWidget {
  final String title;
  final String statusText;
  final Color statusColor;

  const _StatusGroup({
    required this.title,
    required this.statusText,
    required this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade300, width: 1.2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: statusColor,
              borderRadius: BorderRadius.circular(8),
              boxShadow: const [
                BoxShadow(color: Colors.black12, blurRadius: 2),
              ],
            ),
            child: Text(
              statusText,
              style: const TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
