import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safevege/config/api_service.dart';

import 'appointmentpage.dart';
import 'reportpage.dart';

class Adminpage extends StatefulWidget {
  const Adminpage({super.key});

  @override
  State<Adminpage> createState() => _AdminpageState();
}

class _AdminpageState extends State<Adminpage> {
  bool _loading = true;
  String? _error;

  // แยก 2 กลุ่มตามแท็บ
  List<_ShopGroup> _pendingGroups = [];
  List<_ShopGroup> _passedGroups = [];

  @override
  void initState() {
    super.initState();
    _fetchAll();
  }

  Future<void> _fetchAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await ApiService.dio.get('/requests/all');

      // รับทั้งกรณีเป็น array ตรง ๆ หรือห่อใน {data: [...]}
      final raw = (res.data is List)
          ? res.data as List
          : (res.data is Map && res.data['data'] is List)
              ? res.data['data'] as List
              : const [];

      // map -> RequestRow
      final rows = raw
          .whereType<Map<String, dynamic>>()
          .map((m) => RequestRow.fromMap(m))
          .toList();

      // แยกสถานะ
      final pendings =
          rows.where((r) => (r.status ?? '').toLowerCase() == 'pending');
      final passeds =
          rows.where((r) => (r.status ?? '').toLowerCase() == 'passed');

      // จัดกลุ่มตาม shopId (Pending)
      final Map<int, _ShopGroup> groupedPending = {};
      for (final r in pendings) {
        if (r.shopId == null) continue;
        groupedPending.putIfAbsent(
          r.shopId!,
          () => _ShopGroup(
            shopId: r.shopId!,
            shopName: r.shopName ?? '-',
            address: _buildAddress(
              houseNumber: r.shopHouseNumber,
              moo: r.shopMoo,
              street: r.shopStreet,
              tumbon: r.shopTumbon,
              amper: r.shopAmper,
              province: r.shopProvince,
            ),
            phone: r.shopPhone,
            lat: r.lat,
            lng: r.lng,
          ),
        );
        if ((r.vegeName ?? '').trim().isNotEmpty) {
          groupedPending[r.shopId!]!.veggies.add(r.vegeName!.trim());
        }
      }

      // จัดกลุ่มตาม shopId (Passed)
      final Map<int, _ShopGroup> groupedPassed = {};
      for (final r in passeds) {
        if (r.shopId == null) continue;
        groupedPassed.putIfAbsent(
          r.shopId!,
          () => _ShopGroup(
            shopId: r.shopId!,
            shopName: r.shopName ?? '-',
            address: _buildAddress(
              houseNumber: r.shopHouseNumber,
              moo: r.shopMoo,
              street: r.shopStreet,
              tumbon: r.shopTumbon,
              amper: r.shopAmper,
              province: r.shopProvince,
            ),
            phone: r.shopPhone,
            lat: r.lat,
            lng: r.lng,
          ),
        );
        if ((r.vegeName ?? '').trim().isNotEmpty) {
          groupedPassed[r.shopId!]!.veggies.add(r.vegeName!.trim());
        }
      }

      setState(() {
        _pendingGroups = groupedPending.values.toList()
          ..sort((a, b) => a.shopName.compareTo(b.shopName));
        _passedGroups = groupedPassed.values.toList()
          ..sort((a, b) => a.shopName.compareTo(b.shopName));
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'โหลดข้อมูลไม่สำเร็จ: $e';
        _loading = false;
      });
    }
  }

  // helper: สร้างที่อยู่
  String _buildAddress({
    String? houseNumber,
    String? moo,
    String? street,
    String? tumbon,
    String? amper,
    String? province,
  }) {
    String _orEmpty(String? v) => v?.trim() ?? '';
    final hn = _orEmpty(houseNumber);
    final m = _orEmpty(moo);
    final st = _orEmpty(street);
    final tb = _orEmpty(tumbon);
    final ap = _orEmpty(amper);
    final pv = _orEmpty(province);

    final line1 = [
      if (hn.isNotEmpty) 'บ้านเลขที่ $hn',
      if (m.isNotEmpty) 'หมู่ $m',
      if (st.isNotEmpty) st,
    ].join(' ').trim();

    final line2 = [
      if (tb.isNotEmpty) 'ตำบล $tb',
      if (ap.isNotEmpty) 'อำเภอ $ap',
      if (pv.isNotEmpty) 'จังหวัด $pv',
    ].join(' ').trim();

    final address = [line1, line2].where((x) => x.isNotEmpty).join('\n');
    return address.isEmpty ? '-' : address;
  }

  Future<void> _goAppointment(_ShopGroup g) async {
    // ✅ ตั้งค่า shop_id ให้เหมือนปุ่ม "แจ้งผล"
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('shop_id', g.shopId);

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Appointmentpage(
          shopId: g.shopId, // ✅ ส่งไปด้วยเพื่อกันพลาด
          shopName: g.shopName,
          shopAddress: g.address,
          lat: g.lat ?? 0,
          lng: g.lng ?? 0,
          veggies: g.veggies.toList(),
        ),
      ),
    );
  }

  Future<void> _goReport(_ShopGroup g) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('shop_id', g.shopId);

    if (!mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => const Reportpage()));
  }

  // Badge นับจำนวน
  Widget _tabWithCount({required String label, required int count}) {
    final has = count > 0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(label),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: has ? Colors.green.shade600 : Colors.grey.shade400,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cardBg = const Color(0xFFF6FFF4);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text("คำขอตรวจสอบ adminpage.dart", style: TextStyle(fontSize: 24)),
          backgroundColor: const Color.fromARGB(255, 129, 236, 132),
          centerTitle: true,
          actions: [
            IconButton(
              tooltip: 'รีเฟรช',
              onPressed: _loading ? null : _fetchAll,
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: TabBar(
            indicatorColor: Colors.white,
            tabs: [
              Tab(child: _tabWithCount(label: 'คำขอที่เข้ามา', count: _pendingGroups.length)),
              Tab(child: _tabWithCount(label: 'ร้านที่ผ่านแล้ว', count: _passedGroups.length)),
            ],
          ),
        ),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, style: const TextStyle(color: Colors.red)),
                            const SizedBox(height: 10),
                            OutlinedButton(
                              onPressed: _fetchAll,
                              child: const Text('ลองใหม่'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : TabBarView(
                      children: [
                        // ===== แท็บ 1: คำขอที่เข้ามา (Pending) =====
                        RefreshIndicator(
                          onRefresh: _fetchAll,
                          child: _pendingGroups.isEmpty
                              ? const ListEmpty(label: '— ยังไม่มีคำขอรอตรวจ —')
                              : ListView.separated(
                                  padding: const EdgeInsets.all(12),
                                  itemCount: _pendingGroups.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                                  itemBuilder: (context, i) {
                                    final g = _pendingGroups[i];
                                    return Container(
                                      decoration: BoxDecoration(
                                        color: cardBg,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Colors.green.shade100),
                                        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 2)],
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    g.shopName,
                                                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                                                  ),
                                                ),
                                                if ((g.phone ?? '').trim().isNotEmpty)
                                                  Text(
                                                    g.phone!,
                                                    style: const TextStyle(fontSize: 14, color: Colors.black54),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            if (g.address.trim().isNotEmpty)
                                              Text(g.address, style: const TextStyle(height: 1.3)),
                                            const SizedBox(height: 10),

                                            if (g.veggies.isNotEmpty) ...[
                                              const Text('ผักที่ขอตรวจ', style: TextStyle(fontWeight: FontWeight.w700)),
                                              const SizedBox(height: 8),
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 8,
                                                children: g.veggies
                                                    .toSet()
                                                    .map(
                                                      (v) => Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                        decoration: BoxDecoration(
                                                          color: Colors.white,
                                                          borderRadius: BorderRadius.circular(10),
                                                          border: Border.all(color: Colors.green.shade200),
                                                        ),
                                                        child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600)),
                                                      ),
                                                    )
                                                    .toList(),
                                              ),
                                              const SizedBox(height: 12),
                                            ],

                                            Row(
                                              children: [
                                                Expanded(
                                                  child: ElevatedButton.icon(
                                                    onPressed: () => _goAppointment(g),
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: Colors.blue,
                                                      padding: const EdgeInsets.symmetric(vertical: 12),
                                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                                    ),
                                                    icon: const Icon(Icons.event, color: Colors.white),
                                                    label: const Text("นัดวันตรวจ", style: TextStyle(color: Colors.white)),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: OutlinedButton.icon(
                                                    onPressed: () => _goReport(g),
                                                    style: OutlinedButton.styleFrom(
                                                      padding: const EdgeInsets.symmetric(vertical: 12),
                                                      side: const BorderSide(color: Colors.green, width: 1.2),
                                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                                    ),
                                                    icon: const Icon(Icons.assignment_turned_in, color: Colors.green),
                                                    label: const Text("แจ้งผล", style: TextStyle(color: Colors.green)),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),

                        // ===== แท็บ 2: ร้านที่ผ่านแล้ว (Passed) =====
                        RefreshIndicator(
                          onRefresh: _fetchAll,
                          child: _passedGroups.isEmpty
                              ? const ListEmpty(label: '— ยังไม่มีร้านที่ผ่านการตรวจ —')
                              : ListView.separated(
                                  padding: const EdgeInsets.all(12),
                                  itemCount: _passedGroups.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                                  itemBuilder: (context, i) {
                                    final g = _passedGroups[i];
                                    return Container(
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Colors.green.shade100),
                                        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 2)],
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    g.shopName,
                                                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                                                  ),
                                                ),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                  decoration: BoxDecoration(
                                                    color: Colors.green.shade600,
                                                    borderRadius: BorderRadius.circular(8),
                                                  ),
                                                  child: const Text(
                                                    'ผ่านการตรวจแล้ว',
                                                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            if (g.address.trim().isNotEmpty)
                                              Text(g.address, style: const TextStyle(height: 1.3, color: Colors.black87)),
                                            if ((g.phone ?? '').trim().isNotEmpty) ...[
                                              const SizedBox(height: 6),
                                              Text('โทร: ${g.phone!}', style: const TextStyle(color: Colors.black54)),
                                            ],
                                            if (g.veggies.toSet().isNotEmpty) ...[
                                              const SizedBox(height: 10),
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 8,
                                                children: g.veggies
                                                    .toSet()
                                                    .map((v) => Chip(
                                                          label: Text(v),
                                                          backgroundColor: const Color(0xFFF0FFF0),
                                                          side: BorderSide(color: Colors.green.shade200),
                                                        ))
                                                    .toList(),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
        ),
        backgroundColor: const Color(0xFFF5F5F5),
      ),
    );
  }
}

/// ===== Widgets ย่อย =====

class ListEmpty extends StatelessWidget {
  final String label;
  const ListEmpty({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 120),
        Center(child: Text(label)),
      ],
    );
  }
}

/// ===== Models / Helpers =====

/// แถวคำขอตรวจ 1 รายการจาก /requests/all
/// รองรับโครงสร้างที่แนบ shop object
class RequestRow {
  final int id;
  final int? shopId;
  final String? shopName;
  final String? shopHouseNumber;
  final String? shopMoo;
  final String? shopStreet;
  final String? shopTumbon;
  final String? shopAmper;
  final String? shopProvince;
  final String? shopPhone;

  final String? vegeName;
  final String? status; // pending, passed, ...
  final String? shopLocation; // "lat,lng"

  double? get lat {
    final p = (shopLocation ?? '').split(',');
    if (p.length != 2) return null;
    return double.tryParse(p[0].trim());
  }

  double? get lng {
    final p = (shopLocation ?? '').split(',');
    if (p.length != 2) return null;
    return double.tryParse(p[1].trim());
  }

  RequestRow({
    required this.id,
    required this.shopId,
    required this.shopName,
    required this.shopHouseNumber,
    required this.shopMoo,
    required this.shopStreet,
    required this.shopTumbon,
    required this.shopAmper,
    required this.shopProvince,
    required this.shopPhone,
    required this.vegeName,
    required this.status,
    required this.shopLocation,
  });

  factory RequestRow.fromMap(Map<String, dynamic> json) {
    final shop = json['shop'];
    String? _s(v) => v == null ? null : v.toString();

    int? parseInt(v) {
      if (v is int) return v;
      return int.tryParse('$v');
    }

    return RequestRow(
      id: parseInt(json['id']) ?? 0,
      shopId: shop is Map<String, dynamic> ? parseInt(shop['id']) : parseInt(json['shop_id']),
      shopName: shop is Map<String, dynamic> ? _s(shop['shopName'] ?? shop['shop_name']) : _s(json['shopName']),
      shopHouseNumber: shop is Map<String, dynamic> ? _s(shop['houseNumber']) : _s(json['shop_houseNumber']),
      shopMoo: shop is Map<String, dynamic> ? _s(shop['moo']) : _s(json['shop_moo']),
      shopStreet: shop is Map<String, dynamic> ? _s(shop['street']) : _s(json['shop_street']),
      shopTumbon: shop is Map<String, dynamic> ? _s(shop['tumbon']) : _s(json['shop_tumbon']),
      shopAmper: shop is Map<String, dynamic> ? _s(shop['amper']) : _s(json['shop_amper']),
      shopProvince: shop is Map<String, dynamic> ? _s(shop['province']) : _s(json['shop_province']),
      shopPhone: shop is Map<String, dynamic> ? _s(shop['phone']) : _s(json['shop_phone']),
      vegeName: _s(json['vegeName'] ?? json['req_vegename']),
      status: _s(json['status']),
      shopLocation: _s(json['shopLocation']),
    );
  }
}

/// กลุ่มคำขอตรวจตามร้าน
class _ShopGroup {
  final int shopId;
  final String shopName;
  final String address;
  final String? phone;
  final double? lat;
  final double? lng;

  // รายชื่อผักของร้านนี้ (ใช้ใน pending เป็นหลัก)
  final List<String> veggies = [];

  _ShopGroup({
    required this.shopId,
    required this.shopName,
    required this.address,
    this.phone,
    this.lat,
    this.lng,
  });
}
