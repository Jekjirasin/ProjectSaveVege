import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safevege/config/api_service.dart';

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

  Shop? _shop;
  bool _loading = true;
  bool _fetching = false;
  String? _error;

  // กลุ่มคำขอ แยกตาม "วันที่ส่งตรวจ"
  List<RequestGroup> _groups = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _loadShopId();
    if (_shopId != null && _shopId! > 0) {
      await Future.wait([_fetchShop(), _fetchGroupedRequests()]);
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

      // ให้เป็น non-nullable Map<String,dynamic> เสมอ
      Map<String, dynamic> shopMap = {};
      if (data is Map) {
        final root = Map<String, dynamic>.from(data as Map);
        if (root['data'] is Map) {
          shopMap = Map<String, dynamic>.from(root['data'] as Map);
        } else if (root['shop'] is Map) {
          shopMap = Map<String, dynamic>.from(root['shop'] as Map);
        } else {
          shopMap = root;
        }
      }

      if (shopMap.isEmpty) {
        setState(() => _error = 'รูปแบบข้อมูลร้านไม่ถูกต้อง');
      } else {
        setState(() => _shop = Shop.fromMap(shopMap));
      }
    } catch (e) {
      setState(() => _error = 'โหลดข้อมูลร้านไม่สำเร็จ: $e');
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  /// โหลดกลุ่มคำขอ แยกตาม "วันที่ส่งตรวจ"
  Future<void> _fetchGroupedRequests() async {
    if (_shopId == null || _shopId! <= 0) return;

    setState(() {
      _fetching = true;
      _error = null;
    });

    try {
      // 1) ใช้ endpoint แบบกลุ่มโดยตรง
      final res = await ApiService.dio.get(
        '/requests/grouped-by-date',
        queryParameters: {'shop_id': _shopId},
      );
      final parsed = _parseGroups(res.data);

      if (parsed.isEmpty) {
        // 2) fallback: ดึงทั้งหมดแล้วจัดกลุ่มเอง
        final fallbackGroups = await _fetchAndGroupLocally();
        _applyGroupsSorted(fallbackGroups);
      } else {
        _applyGroupsSorted(parsed);
      }
    } catch (_) {
      // 3) ถ้าล้มเหลว ➜ fallback
      final fallbackGroups = await _fetchAndGroupLocally();
      _applyGroupsSorted(fallbackGroups);
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  void _applyGroupsSorted(List<RequestGroup> groups) {
    groups.sort((a, b) {
      final da = a.dateAsDate;
      final db = b.dateAsDate;
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return db.compareTo(da); // ใหม่ก่อน-เก่าทีหลัง
    });
    setState(() => _groups = groups);
  }

  /// fallback: ดึงคำขอของร้าน แล้วจัดกลุ่มตาม dateInspection (หรือ created_at ถ้ามี)
  Future<List<RequestGroup>> _fetchAndGroupLocally() async {
    List<dynamic> arr = [];

    try {
      final r2 = await ApiService.dio.get('/requests/shop/$_shopId');
      arr = _extractList(r2.data);
    } catch (_) {
      final r3 =
          await ApiService.dio.get('/requests', queryParameters: {'shop_id': _shopId});
      arr = _extractList(r3.data);
    }

    final items = arr
        .whereType<Map>()
        .map((m) => RequestItem.fromMap(Map<String, dynamic>.from(m)))
        .toList();

    // กรอง shop_id ให้ตรงร้านนี้ (กันข้อมูลปะปน)
    final sid = _shopId;
    final filtered = (sid == null)
        ? items
        : items.where((it) => it.shopId == null || it.shopId == sid).toList();

    // group by "วันที่ส่งตรวจ" => ใช้ dateInspection (หรือ createdAt ถ้ามี)
    final Map<String, List<RequestItem>> byDate = {};
    for (final it in filtered) {
      final dateKey = it.dateInspection ?? 'ไม่ระบุวัน';
      byDate.putIfAbsent(dateKey, () => []);
      byDate[dateKey]!.add(it);
    }

    final List<RequestGroup> groups = [];
    for (final entry in byDate.entries) {
      final all = entry.value;
      final pending = all.where((e) => e.status == 'pending').toList();
      final passed = all.where((e) => e.status == 'passed').toList();
      if (pending.isEmpty && passed.isEmpty) continue;
      groups.add(RequestGroup(entry.key, pending: pending, passed: passed));
    }
    return groups;
  }

  List<dynamic> _extractList(dynamic data) {
    if (data is List) return data;
    if (data is Map && data['data'] is List) return data['data'] as List;
    return const [];
  }

  /// แปลงผลจาก /requests/grouped-by-date ให้ยืดหยุ่น และกรองเฉพาะ shop_id ปัจจุบัน
  List<RequestGroup> _parseGroups(dynamic data) {
    final List<RequestGroup> out = [];
    final sid = _shopId;

    // A) รูป List<group>
    if (data is List) {
      for (final e in data.whereType<Map>()) {
        final m = Map<String, dynamic>.from(e);
        final dateRaw = _pickFirst(m, const [
          'date',
          'dateInspection',
          'submittedDate',
          'submissionDate',
          'createdDate',
          'day',
          'created_at',
          'createdAt',
        ])?.toString();

        final pendingArr = m['pending'];
        final passedArr = m['passed'];
        final reqArr = m['requests'] ?? m['items'];

        List<RequestItem> pending = [];
        List<RequestItem> passed = [];

        if (pendingArr is List || passedArr is List) {
          if (pendingArr is List) {
            pending = pendingArr
                .whereType<Map>()
                .map((mm) => RequestItem.fromMap(
                      Map<String, dynamic>.from(mm),
                      defaultStatus: 'pending',
                    ))
                .toList();
          }
          if (passedArr is List) {
            passed = passedArr
                .whereType<Map>()
                .map((mm) => RequestItem.fromMap(
                      Map<String, dynamic>.from(mm),
                      defaultStatus: 'passed',
                    ))
                .toList();
          }
        } else if (reqArr is List) {
          final all = reqArr
              .whereType<Map>()
              .map((mm) => RequestItem.fromMap(Map<String, dynamic>.from(mm)))
              .toList();
          pending = all.where((r) => r.status == 'pending').toList();
          passed = all.where((r) => r.status == 'passed').toList();
        }

        // ✅ กรองเฉพาะ shop_id ปัจจุบัน
        if (sid != null) {
          pending = pending.where((r) => r.shopId == sid).toList();
          passed  = passed .where((r) => r.shopId == sid).toList();
        }

        if (pending.isEmpty && passed.isEmpty) continue;
        out.add(RequestGroup(dateRaw, pending: pending, passed: passed));
      }
      return out;
    }

    // B) รูป Map keyed-by-date
    if (data is Map) {
      final mm = Map<dynamic, dynamic>.from(data);
      for (final entry in mm.entries) {
        final dateKey = '${entry.key}';
        final val = entry.value;

        List<RequestItem> pending = [];
        List<RequestItem> passed = [];

        if (val is List) {
          final all = val
              .whereType<Map>()
              .map((mm) => RequestItem.fromMap(Map<String, dynamic>.from(mm)))
              .toList();
          pending = all.where((r) => r.status == 'pending').toList();
          passed = all.where((r) => r.status == 'passed').toList();
        } else if (val is Map) {
          final vmap = Map<String, dynamic>.from(val);
          if (vmap['pending'] is List) {
            pending = (vmap['pending'] as List)
                .whereType<Map>()
                .map((mm) => RequestItem.fromMap(
                      Map<String, dynamic>.from(mm),
                      defaultStatus: 'pending',
                    ))
                .toList();
          }
          if (vmap['passed'] is List) {
            passed = (vmap['passed'] as List)
                .whereType<Map>()
                .map((mm) => RequestItem.fromMap(
                      Map<String, dynamic>.from(mm),
                      defaultStatus: 'passed',
                    ))
                .toList();
          }
          if (pending.isEmpty && passed.isEmpty && vmap['requests'] is List) {
            final all = (vmap['requests'] as List)
                .whereType<Map>()
                .map((mm) => RequestItem.fromMap(Map<String, dynamic>.from(mm)))
                .toList();
            pending = all.where((r) => r.status == 'pending').toList();
            passed = all.where((r) => r.status == 'passed').toList();
          }
        }

        // ✅ กรองเฉพาะ shop_id ปัจจุบัน
        if (sid != null) {
          pending = pending.where((r) => r.shopId == sid).toList();
          passed  = passed .where((r) => r.shopId == sid).toList();
        }

        if (pending.isEmpty && passed.isEmpty) continue;
        out.add(RequestGroup(dateKey, pending: pending, passed: passed));
      }
      return out;
    }

    return out;
  }

  dynamic _pickFirst(Map<String, dynamic> m, List<String> keys) {
    for (final k in keys) {
      if (m[k] != null) return m[k];
    }
    return null;
  }

  Future<void> _refreshAll() async {
    await Future.wait([_fetchShop(), _fetchGroupedRequests()]);
  }

  // ---------------- UI ----------------

  @override
  Widget build(BuildContext context) {
    final lightBg = const Color(0xFFE7F5E7);

    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_shopId == null || _shopId! <= 0) {
      return Scaffold(
        appBar: AppBar(
          title: const Text("ข้อมูลร้านค้าของฉัน", style: TextStyle(fontSize: 24)),
          backgroundColor: const Color.fromARGB(255, 129, 236, 132),
          centerTitle: true,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text("ไม่พบ shop_id กรุณาเข้าสู่ระบบใหม่",
                    style: TextStyle(fontSize: 18, color: Colors.red)),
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

    return WillPopScope(
      onWillPop: () async {
        Navigator.pushNamedAndRemoveUntil(context, '/showlocation', (route) => false);
        return false;
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text("ข้อมูลร้านค้าของฉัน", style: TextStyle(fontSize: 24)),
          backgroundColor: const Color.fromARGB(255, 129, 236, 132),
          centerTitle: true,
          actions: [
            IconButton(
              tooltip: 'ออกจากระบบ',
              icon: const Icon(Icons.logout),
              onPressed: _confirmLogout,
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _refreshAll,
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
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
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
                          onPressed: _fetching ? null : _refreshAll,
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
                              await _refreshAll();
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
                          child:
                              const Text("แก้ไขข้อมูล", style: TextStyle(color: Colors.black)),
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
                    child: const Text("ส่งคำขอตรวจ",
                        style: TextStyle(fontSize: 16, color: Colors.white)),
                  ),
                ),
                const SizedBox(height: 12),

                // SECTION: แสดง "เหมือนเดิม" แต่แยกตาม "วันที่ส่งตรวจ"
                ..._buildGroupedSections(context),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
        backgroundColor: const Color(0xFFF5F5F5),
      ),
    );
  }

  List<Widget> _buildGroupedSections(BuildContext context) {
    final lightBg = const Color(0xFFE7F5E7);

    if (_groups.isEmpty) {
      return [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: lightBg,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Text("— ยังไม่มีคำขอที่ส่งเข้ามา —"),
        ),
      ];
    }

    return _groups.map((g) {
      final appt = _pickAppointmentDay(g);
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: lightBg,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // หัวข้อ Section: "วันที่ส่งตรวจ"
            Row(
              children: [
                const Icon(Icons.today, color: Colors.black54, size: 20),
                const SizedBox(width: 8),
                Text(
                  "วันที่ส่งตรวจ: ${g.displayDate}",
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ผักที่รอตรวจ (ชื่อซ้าย / ป้ายสถานะขวา)
            const Text("ผักที่รอตรวจ",
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 8),
            if (g.pending.isEmpty)
              const Text("— ไม่มี —", style: TextStyle(fontSize: 16))
            else
              Column(
                children: g.pending
                    .map(
                      (e) => Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: _StatusRow(
                          label: e.vegeName,
                          badgeText: "รอตรวจ",
                          badgeColor: const Color(0xFFFFD54F),
                          badgeTextColor: Colors.black,
                        ),
                      ),
                    )
                    .toList(),
              ),
            const SizedBox(height: 10),

            // วันนัดตรวจ (รวมของกลุ่ม)
            Row(
              children: [
                const Expanded(
                  child: Text(
                    "วันนัดตรวจ",
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade300, width: 1),
                  ),
                  child: Text(appt), // ถ้าไม่มี ➜ 'DD/MM/YYYY'
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ผักที่ตรวจผ่าน (ชื่อซ้าย / ป้ายสถานะขวา)
            const Text("ผักที่ตรวจผ่าน",
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 8),
            if (g.passed.isEmpty)
              const Text("— ไม่มี —", style: TextStyle(fontSize: 16))
            else
              Column(
                children: g.passed
                    .map(
                      (e) => Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: _StatusRow(
                          label: e.vegeName,
                          badgeText: "ผ่าน",
                          badgeColor: const Color(0xFF4CAF50),
                          badgeTextColor: Colors.white,
                        ),
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
      );
    }).toList();
  }

  /// คืนค่าวันนัดตรวจของกลุ่ม (ถ้าไม่มี ➜ 'DD/MM/YYYY')
  String _pickAppointmentDay(RequestGroup g) {
    // เลือกจาก pending ก่อน ถ้าไม่มีใช้ passed
    final src = g.pending.isNotEmpty ? g.pending : g.passed;
    if (src.isEmpty) return 'DD/MM/YYYY';
    final iso = src.first.appointmentDay;
    return _fmtAppt(iso);
  }

  String _fmtAppt(String? iso) {
    if (iso == null || iso.trim().isEmpty) return 'DD/MM/YYYY';
    final parts = iso.split('-'); // คาดว่า YYYY-MM-DD
    if (parts.length == 3) {
      final y = parts[0];
      final m = parts[1].padLeft(2, '0');
      final d = parts[2].padLeft(2, '0');
      return '$d/$m/$y';
    }
    return 'DD/MM/YYYY';
  }

  Future<void> _confirmLogout() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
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
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('shop_id');
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(
          context, '/loginuserpage', (route) => false);
    }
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

//// ===== Models =====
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

//// แถวคำขอเดียว
class RequestItem {
  final int id;
  final int? shopId;               // อาจไม่มีใน payload บางแบบ
  final String vegeName;
  final String status;             // 'pending' | 'passed' | ...
  final String? appointmentDay;
  final String? dateInspection;    // ใช้เป็น "วันที่ส่งตรวจ"

  RequestItem({
    required this.id,
    required this.vegeName,
    required this.status,
    this.shopId,
    this.appointmentDay,
    this.dateInspection,
  });

  factory RequestItem.fromMap(
    Map<String, dynamic> json, {
    String? defaultStatus,
  }) {
    String _s(v) => v?.toString() ?? '';
    int? _i(v) => (v is int) ? v : int.tryParse('$v');

    final st = (_s(json['status']).isEmpty ? (defaultStatus ?? 'pending') : _s(json['status']))
        .toLowerCase();

    // รองรับทั้ง vegeName และ req_vegename
    final name = _s(json['vegeName']).isNotEmpty
        ? _s(json['vegeName'])
        : _s(json['req_vegename']);

    // shop_id อาจอยู่หลายรูปแบบ
    int? sid = _i(json['shop_id']);
    if (sid == null && json['shop'] is Map) {
      final m = Map<String, dynamic>.from(json['shop'] as Map);
      sid = _i(m['id'] ?? m['shop_id']);
    }
    sid ??= _i(json['shopId']);

    // วันที่ส่งตรวจ: ใช้คีย์ที่พบบ่อย
    final dateInsp = _s(json['dateInspection']).isNotEmpty
        ? _s(json['dateInspection'])
        : (_s(json['submittedDate']).isNotEmpty
            ? _s(json['submittedDate'])
            : (_s(json['created_at']).isNotEmpty
                ? _s(json['created_at'])
                : (_s(json['createdAt']).isNotEmpty ? _s(json['createdAt']) : null)));

    return RequestItem(
      id: _i(json['id']) ?? 0,
      shopId: sid,
      vegeName: name,
      status: st,
      appointmentDay: _s(json['appointmentDay']).isEmpty ? null : _s(json['appointmentDay']),
      dateInspection: dateInsp,
    );
  }
}

//// กลุ่มตาม "วันที่ส่งตรวจ"
class RequestGroup {
  final String? dateRaw;                // คาดรูป YYYY-MM-DD หรือ string อื่น
  final List<RequestItem> pending;
  final List<RequestItem> passed;

  RequestGroup(this.dateRaw, {this.pending = const [], this.passed = const []});

  DateTime? get dateAsDate {
    if (dateRaw == null || dateRaw!.trim().isEmpty) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(dateRaw!);
    if (m != null) {
      final y = int.tryParse(m.group(1)!);
      final mo = int.tryParse(m.group(2)!);
      final d = int.tryParse(m.group(3)!);
      if (y != null && mo != null && d != null) {
        return DateTime.tryParse(
            '$y-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}');
      }
    }
    return null; // ถ้า backend ส่ง "ไม่ระบุวัน" ก็จะได้ null → ไปแสดง "ไม่ระบุวัน"
  }

  String get displayDate {
    final dt = dateAsDate;
    if (dt == null) return 'ไม่ระบุวัน';
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = dt.year.toString();
    return '$d/$m/$y';
  }
}

//// ชิพรายการผัก (ไม่ได้ใช้แล้ว แต่เก็บไว้เผื่อ)
class _ChipList extends StatelessWidget {
  final List<String> items;
  final String emptyText;
  final Color badgeColor;
  final Color borderColor;
  final Color textColor;

  const _ChipList({
    required this.items,
    this.emptyText = "— ไม่มี —",
    required this.badgeColor,
    required this.borderColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Text(emptyText, style: const TextStyle(fontSize: 16));
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: items
          .map(
            (v) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: badgeColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor),
              ),
              child: Text(
                v,
                style: TextStyle(fontWeight: FontWeight.w600, color: textColor),
              ),
            ),
          )
          .toList(),
    );
  }
}

//// แถวแสดง “ชื่อผักซ้าย / ป้ายสถานะขวา”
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
