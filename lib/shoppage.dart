import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safevege/config/api_service.dart';
import 'package:dio/dio.dart';
import 'package:url_launcher/url_launcher.dart';
import 'showlocationpage.dart';
import 'requestpage.dart';
import 'certificatepage.dart'; // เผื่อใช้
import 'shopeditpage.dart';

class Shoppage extends StatefulWidget {
  const Shoppage({super.key});

  @override
  State<Shoppage> createState() => _ShoppageState();
}

class _ShoppageState extends State<Shoppage> {
  int? _shopId;

  Shop? _shop;
  bool _loading = true; // โหลด shop_id ครั้งแรก
  bool _fetching = false; // กำลังเรียก API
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
      await Future.wait([_fetchShop(), _fetchGroupedFromApi()]);
    }
  }

  Future<void> _openCertificate(int resultId) async {
  final baseUri = Uri.parse(ApiService.dio.options.baseUrl);
  final uri = baseUri.resolve('api/results/$resultId/certificate');
  // (ออปชัน) print ดูค่าที่จะเปิด
  // debugPrint('Open certificate resu_id=$resultId -> $uri');
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}



  Future<void> _loadShopId() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getInt('shop_id');
    setState(() {
      _shopId = id;
      _loading = false;
    });
  }

  Map<String, dynamic> _asStringKeyMap(Object? obj) {
    if (obj is Map) return obj.map((k, v) => MapEntry(k.toString(), v));
    return <String, dynamic>{};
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

      Map<String, dynamic> shopMap = {};
      if (data is Map) {
        final root = _asStringKeyMap(data);
        if (root['data'] is Map) {
          shopMap = _asStringKeyMap(root['data']);
        } else if (root['shop'] is Map) {
          shopMap = _asStringKeyMap(root['shop']);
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

  /// ดึงรายชื่อผักจาก /requests/grouped-by-date/{shop_id}
  Future<void> _fetchGroupedFromApi() async {
    if (_shopId == null || _shopId! <= 0) return;

    setState(() {
      _fetching = true;
      _error = null;
    });

    try {
      debugPrint(
        'GET ${ApiService.dio.options.baseUrl}requests/grouped-by-date/$_shopId',
      );
      final res = await ApiService.dio.get(
        '/requests/grouped-by-date/${_shopId}',
      );
      final groups = _parseGroupsFromGroupedApi(
        res.data,
        filterShopId: _shopId,
      );
      _applyGroupsSorted(groups);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        try {
          debugPrint(
            'GET ${ApiService.dio.options.baseUrl}requests/all (fallback)',
          );
          final res2 = await ApiService.dio.get('/requests/all');
          final groups2 = _parseGroupsFromGroupedApi(
            res2.data,
            filterShopId: _shopId,
          );
          _applyGroupsSorted(groups2);
        } catch (e2) {
          setState(() => _error = 'โหลดรายการผักไม่สำเร็จ (fallback): $e2');
        }
      } else {
        setState(() => _error = 'โหลดรายการผักไม่สำเร็จ: ${e.message}');
      }
    } catch (e) {
      setState(() => _error = 'โหลดรายการผักไม่สำเร็จ: $e');
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  /// แปลงข้อมูลจากรูป:
  /// [
  ///   {
  ///     "dateInspection": "YYYY-MM-DD",
  ///     "requests": [
  ///       { id, shop:{...}, vegeName/req_vegename, appointmentDay/req_appointmentday, status/req_status, ... },
  ///       ...
  ///     ]
  ///   },
  ///   ...
  /// ]
  List<RequestGroup> _parseGroupsFromGroupedApi(
    dynamic data, {
    int? filterShopId,
  }) {
    final List<RequestGroup> out = [];

    if (data is! List) return out;

    for (final e in data.whereType<Map>()) {
      final m = _asStringKeyMap(e);
      final dateKey = (m['dateInspection'] ?? '').toString().trim();

      final reqs = (m['requests'] is List) ? (m['requests'] as List) : const [];
      final items = <RequestItem>[];

      for (final r in reqs.whereType<Map>()) {
        final rm = _asStringKeyMap(r);

        int? sid;
        if (rm['shop'] is Map) {
          final shopMap = _asStringKeyMap(rm['shop']);
          final rawId = shopMap['id'] ?? shopMap['shop_id'];
          sid = (rawId is int) ? rawId : int.tryParse('$rawId');
        }
        sid ??= (rm['shop_id'] is int)
            ? rm['shop_id'] as int
            : int.tryParse('${rm['shop_id']}');

        if (filterShopId != null && sid != filterShopId) {
          continue; // ข้ามร้านอื่น
        }

        String st = (rm['status'] ?? rm['req_status'] ?? 'pending')
            .toString()
            .toLowerCase()
            .trim();

        if (st == 'passed' || st == 'success' || st == 'done') {
          st = 'approved';
        } else if (st == 'reject' ||
            st == 'rejected' ||
            st == 'fail' ||
            st == 'failed' ||
            st == 'denied') {
          st = 'rejected';
        } else if (st != 'pending' && st != 'approved' && st != 'rejected') {
          st = 'pending';
        }

        items.add(
  RequestItem(
    id: (rm['id'] is int)
        ? rm['id'] as int
        : (int.tryParse('${rm['id']}') ?? 0), // = req_id
    resultId: (rm['resuId'] is int)
        ? rm['resuId'] as int
        : int.tryParse('${rm['resuId']}'),   // ✅ อ่าน resuId จาก DTO
    shopId: sid,
    vegeName: (rm['vegeName'] ?? rm['req_vegename'] ?? '').toString().trim(),
    status: st,
    appointmentDay: (rm['appointmentDay']?.toString().isNotEmpty == true)
        ? rm['appointmentDay'].toString()
        : (rm['req_appointmentday']?.toString().isNotEmpty == true
            ? rm['req_appointmentday'].toString()
            : null),
    dateInspection: (rm['dateInspection'] ?? rm['req_dateinspection'] ?? dateKey)
        .toString(),
  ),
);

      }

      if (items.isEmpty) continue;

      final pending = items.where((x) => x.status == 'pending').toList();
      final approved = items.where((x) => x.status == 'approved').toList();
      final rejected = items.where((x) => x.status == 'rejected').toList();

      out.add(
        RequestGroup(
          dateKey,
          pending: pending,
          approved: approved,
          rejected: rejected,
        ),
      );
    }

    return out;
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

  Future<void> _refreshAll() async {
    await Future.wait([_fetchShop(), _fetchGroupedFromApi()]);
  }

  /// กด "ส่งตรวจอีกครั้ง" บนรายการที่ไม่ผ่าน
  Future<void> _onReRequest(RequestItem item) async {
    final bool? refreshed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const Requestpage()),
    );

    if (refreshed == true && mounted) {
      await _refreshAll();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'ส่งคำขอตรวจใหม่สำหรับ "${item.vegeName.isEmpty ? "ไม่ระบุชื่อผัก" : item.vegeName}" แล้ว',
          ),
        ),
      );
    }
  }

  // ---------------- UI ----------------
  Widget _requestCard({
    required String title,
    required String badgeText,
    required Color badgeColor,
    Color badgeTextColor = Colors.white,
    IconData leadingIcon = Icons.eco, // ไอคอนซ้ายให้เหมือนกันทุกประเภท
    Widget? trailing, // ปุ่มขวา (เช่น ใบรับรอง/ส่งตรวจอีกครั้ง)
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade300),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 2, offset: Offset(0, 1)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(leadingIcon, color: Colors.black54),
          const SizedBox(width: 10),
          Expanded(
            child: _StatusRow(
              label: title,
              badgeText: badgeText,
              badgeColor: badgeColor,
              badgeTextColor: badgeTextColor,
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lightBg = const Color(0xFFE7F5E7);

    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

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
                      context,
                      '/loginuserpage',
                      (route) => false,
                    );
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
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/showlocation',
          (route) => false,
        );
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
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        _shop?.shopName ?? "ร้านของฉัน",
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),

                      // ✅ แสดง "ชื่อเจ้าของร้าน"
                      if ((_shop?.ownerFname?.trim().isNotEmpty ?? false) ||
                          (_shop?.ownerLname?.trim().isNotEmpty ?? false))
                        Text(
                          'เจ้าของร้าน: ${[_shop?.ownerFname?.trim() ?? '', _shop?.ownerLname?.trim() ?? ''].where((e) => e.isNotEmpty).join(' ')}',
                          style: const TextStyle(
                            fontSize: 16,
                            color: Colors.black87,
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
                        _shop?.phone?.trim().isNotEmpty == true
                            ? _shop!.phone!
                            : "-",
                        style: const TextStyle(fontSize: 16),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: const TextStyle(color: Colors.red),
                        ),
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
                              MaterialPageRoute(
                                builder: (_) => const Shopeditpage(),
                              ),
                            );
                            if (updated == true && mounted) {
                              await _refreshAll();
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
                    onPressed: () async {
                      final bool? refreshed = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(builder: (_) => const Requestpage()),
                      );

                      if (refreshed == true && mounted) {
                        await _refreshAll();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('รีเฟรชข้อมูลล่าสุดแล้ว'),
                          ),
                        );
                      }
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

                // SECTION: แสดง “กลุ่มตามวันที่ส่งตรวจ”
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

            // ---------- ผักที่รอตรวจ (หัวข้อหลักเด่น + badge จำนวน) ----------
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Text(
                  "ผักที่รอตรวจ",
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(width: 8),
                _CountBadge(
                  count: g.pending.length,
                  color: const Color(0xFFFFD54F),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (g.pending.isEmpty)
              const Text("— ไม่มี —", style: TextStyle(fontSize: 16))
            else
              Column(
                children: g.pending.map((e) {
                  final title = (e.vegeName.trim().isEmpty)
                      ? '— ไม่ระบุชื่อผัก —'
                      : e.vegeName;
                  return _requestCard(
                    title: title,
                    badgeText: "รอตรวจ",
                    badgeColor: const Color(0xFFFFD54F),
                    badgeTextColor: Colors.black,
                    // ไม่มี trailing เพื่อให้เรียบง่ายตามที่ขอ
                  );
                }).toList(),
              ),

            const SizedBox(height: 12),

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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade300, width: 1),
                  ),
                  child: Text(appt),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // ผักที่อนุมัติแล้ว (approved)
            Row(
              children: [
                const Text(
                  "ผักที่ตรวจผ่าน",
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(width: 8),
                _CountBadge(
                  count: g.approved.length,
                  color: const Color(0xFF4CAF50),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (g.approved.isEmpty)
              const Text("— ไม่มี —", style: TextStyle(fontSize: 16))
            else
              Column(
                children: g.approved.map((e) {
                  final title = (e.vegeName.trim().isEmpty)
                      ? '— ไม่ระบุชื่อผัก —'
                      : e.vegeName;
                  return _requestCard(
                    title: title,
                    badgeText: "ผ่าน",
                    badgeColor: const Color(0xFF4CAF50),
                    trailing: OutlinedButton.icon(
                      onPressed: (e.resultId == null || e.resultId == 0)
    ? null
    : () => _openCertificate(e.resultId!),  // ✅ ใช้ resu_id

                      icon: const Icon(Icons.picture_as_pdf),
                      label: const Text('ใบรับรอง'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.black,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Colors.grey),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),

            const SizedBox(height: 12),

            // ผักที่ไม่ผ่าน (rejected) + ปุ่มส่งตรวจอีกครั้ง
            Row(
              children: [
                const Text(
                  "ผักที่ไม่ผ่าน",
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(width: 8),
                _CountBadge(
                  count: g.rejected.length,
                  color: const Color(0xFFE57373),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (g.rejected.isEmpty)
              const Text("— ไม่มี —", style: TextStyle(fontSize: 16))
            else
              Column(
                children: g.rejected.map((e) {
                  final title = (e.vegeName.trim().isEmpty)
                      ? '— ไม่ระบุชื่อผัก —'
                      : e.vegeName;
                  return _requestCard(
                    title: title,
                    badgeText: "ไม่ผ่าน",
                    badgeColor: const Color(0xFFE57373),
                    trailing: OutlinedButton.icon(
                      onPressed: () => _onReRequest(e),
                      icon: const Icon(Icons.refresh),
                      label: const Text("ส่งตรวจอีกครั้ง"),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.black,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Colors.grey),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
          ],
        ),
      );
    }).toList();
  }

  /// คืนค่าวันนัดตรวจของกลุ่ม (ถ้าไม่มี ➜ 'DD/MM/YYYY')
  String _pickAppointmentDay(RequestGroup g) {
    final src = g.pending.isNotEmpty
        ? g.pending
        : (g.approved.isNotEmpty ? g.approved : g.rejected);
    if (src.isEmpty) return 'DD/MM/YYYY';
    final iso = src.first.appointmentDay;
    return _fmtAppt(iso);
  }

  // ---------- formatter เสริม ----------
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

  String _fmtDateYmd(String? iso) {
    if (iso == null || iso.trim().isEmpty) return '-';
    final parts = iso.split('-'); // YYYY-MM-DD
    if (parts.length == 3) {
      final y = parts[0];
      final m = parts[1].padLeft(2, '0');
      final d = parts[2].padLeft(2, '0');
      return '$d/$m/$y';
    }
    return iso;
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
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const ShowLocationPage()),
        (route) => false,
      );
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
    int _int(v) => (v is int) ? v : int.tryParse('$v') ?? 0;

    return Shop(
      id: _int(json['id'] ?? json['shop_id']),
      shopName: (json['shopName'] ?? json['shop_name'] ?? '').toString(),
      ownerFname: (json['ownerFname'] ?? json['shop_ownerfname'])?.toString(),
      ownerLname: (json['ownerLname'] ?? json['shop_ownerlname'])?.toString(),
      houseNumber: (json['houseNumber'] ?? json['shop_housenumber'])
          ?.toString(),
      moo: (json['moo'] ?? json['shop_moo'])?.toString(),
      street: (json['street'] ?? json['shop_street'])?.toString(),
      tumbon: (json['tumbon'] ?? json['shop_tumbon'])?.toString(),
      amper: (json['amper'] ?? json['shop_amper'])?.toString(),
      province: (json['province'] ?? json['shop_province'])?.toString(),
      phone: (json['phone'] ?? json['shop_phone'])?.toString(),
    );
  }
}

class RequestItem {
  final int id;            // req_id
  final int? resultId;     // ✅ resu_id ใช้เปิดใบรับรอง
  final int? shopId;
  final String vegeName;
  final String status;
  final String? appointmentDay;
  final String? dateInspection;

  RequestItem({
    required this.id,
    this.resultId,         // ✅
    required this.vegeName,
    required this.status,
    this.shopId,
    this.appointmentDay,
    this.dateInspection,
  });
}


class RequestGroup {
  final String? dateRaw; // คาดรูป YYYY-MM-DD
  final List<RequestItem> pending;
  final List<RequestItem> approved;
  final List<RequestItem> rejected;

  RequestGroup(
    this.dateRaw, {
    this.pending = const [],
    this.approved = const [],
    this.rejected = const [],
  });

  DateTime? get dateAsDate {
    if (dateRaw == null || dateRaw!.trim().isEmpty) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(dateRaw!);
    if (m != null) {
      final y = int.tryParse(m.group(1)!);
      final mo = int.tryParse(m.group(2)!);
      final d = int.tryParse(m.group(3)!);
      if (y != null && mo != null && d != null) {
        return DateTime.tryParse(
          '$y-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}',
        );
      }
    }
    return null;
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
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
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

/// Badge แสดงจำนวนในหัวข้อ
class _CountBadge extends StatelessWidget {
  final int count;
  final Color color;
  const _CountBadge({required this.count, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color, width: 1.5),
      ),
      child: Text(
        count.toString(),
        style: TextStyle(fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}

/// การ์ดรายการ "ผักที่รอตรวจ" ให้ดูง่าย (หัวข้อหลัก + หัวข้อรอง)
class _PendingCard extends StatelessWidget {
  final String title;
  final String appointment; // DD/MM/YYYY
  final String submitted; // DD/MM/YYYY
  final bool showMeta; // <<— เพิ่ม

  const _PendingCard({
    required this.title,
    required this.appointment,
    required this.submitted,
    this.showMeta = true, // <<— ดีฟอลต์แสดงไว้ก่อน
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.pending_actions, size: 24, color: Colors.black54),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // หัวข้อหลัก
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),

                // <<— ส่วนรอง แสดงเฉพาะเมื่อ showMeta = true
                if (showMeta)
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _InfoChip(
                        icon: Icons.hourglass_bottom,
                        label: 'สถานะ: รอตรวจ',
                      ),
                      _InfoChip(
                        icon: Icons.event,
                        label: 'นัดตรวจ: $appointment',
                      ),
                      _InfoChip(
                        icon: Icons.outbox,
                        label: 'ส่งเมื่อ: $submitted',
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _InfoChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7F7),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Colors.black54),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 13, color: Colors.black87),
          ),
        ],
      ),
    );
  }
}
