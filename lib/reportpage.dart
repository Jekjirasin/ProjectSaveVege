import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safevege/config/api_service.dart';
import 'package:dio/dio.dart'; // ✅ เพิ่ม

class Reportpage extends StatefulWidget {
  const Reportpage({
    super.key,
    this.shopId, // ส่งมาก็ได้ (จาก Adminpage) — ถ้าไม่ส่งจะอ่านจาก prefs
    this.dateInspection, // ส่งมาก็ได้ (YYYY-MM-DD) — ถ้าไม่ส่งจะอ่านจาก prefs
  });

  final int? shopId;
  final String? dateInspection;

  @override
  State<Reportpage> createState() => _ReportpageState();
}

class _ReportpageState extends State<Reportpage> {
  bool _loading = true;
  String? _error;

  int? _shopId;
  Shop? _shop;

  // วันที่ที่ใช้กรอง (YYYY-MM-DD)
  String? _filterDateYmd;

  List<InspectRequest> _requests = [];

  // เก็บสถานะของแต่ละ request id -> status
  final Map<int, String> _statusByRequest = {};

  // ไฟล์แนบ
  PlatformFile? _pickedFile;
  String? _pickedFileName;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  // แปลงให้เป็น YYYY-MM-DD ถ้าเป็นรูปแบบอื่น
  String? _toYmd(String? s) {
    final t = (s ?? '').trim();
    if (t.isEmpty) return null;
    final re = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    if (re.hasMatch(t)) return t;
    if (t.length >= 10 &&
        RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(t.substring(0, 10))) {
      return t.substring(0, 10);
    }
    final dt = DateTime.tryParse(t);
    if (dt != null) {
      return '${dt.year.toString().padLeft(4, '0')}-'
          '${dt.month.toString().padLeft(2, '0')}-'
          '${dt.day.toString().padLeft(2, '0')}';
    }
    return null;
  }

  bool _sameYmd(String? a, String? b) {
    final aa = _toYmd(a);
    final bb = _toYmd(b);
    if (aa == null || bb == null) return false;
    return aa == bb;
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();

      // 1) กำหนด shopId
      _shopId =
          widget.shopId ??
          prefs.getInt('shop_id') ??
          int.tryParse(prefs.getString('shop_id') ?? '');

      if (_shopId == null || _shopId! <= 0) {
        setState(() {
          _error = 'ไม่พบ shop_id ในเครื่อง กรุณาเข้าสู่ระบบใหม่';
          _loading = false;
        });
        return;
      }

      // 2) กำหนดวันที่ที่จะใช้กรอง (รับจากหน้าแอดมิน หรือ prefs)
      final fromAdmin = _toYmd(widget.dateInspection);
      final fromPrefs = _toYmd(prefs.getString('date_inspection'));
      _filterDateYmd =
          fromAdmin ?? fromPrefs; // ต้องการให้กรองตามการ์ดจากหน้าแอดมิน

      // sync ค่าลง prefs (เผื่อหน้าอื่นใช้ต่อ)
      await prefs.setInt('shop_id', _shopId!);
      if (_filterDateYmd != null) {
        await prefs.setString('date_inspection', _filterDateYmd!);
      }

      // 3) โหลดข้อมูลร้าน + คำขอ
      await _fetchShop(_shopId!);
      await _fetchRequestsByShopId(_shopId!);

      // เติมสถานะตั้งต้นของแต่ละคำขอ
      _statusByRequest.clear();
      for (final r in _requests) {
        _statusByRequest[r.id] = (r.status ?? 'pending').toLowerCase();
      }

      setState(() => _loading = false);
    } catch (e) {
      setState(() {
        _error = 'เกิดข้อผิดพลาด: $e';
        _loading = false;
      });
    }
  }

  Future<void> _fetchShop(int id) async {
    final res = await ApiService.dio.get('/shops/$id');
    final data = res.data is Map<String, dynamic>
        ? res.data as Map<String, dynamic>
        : (res.data['data'] as Map<String, dynamic>? ?? {});
    _shop = Shop.fromMap(data);
  }

  /// GET /requests/shop/{id}
  Future<void> _fetchRequestsByShopId(int id) async {
    final res = await ApiService.dio.get('/requests/shop/$id');

    // เคส 1: API แบบ "กลุ่มตามวัน"
    if (res.data is List) {
      final List groups = res.data as List;

      final Map<int, InspectRequest> byId = {};
      for (final g in groups) {
        if (g is! Map) continue;
        final String? groupDate = g['dateInspection']?.toString();

        // ถ้ามี filterDate ให้ข้ามกลุ่มที่ไม่ตรงวันการ์ดจากหน้าแอดมิน
        if (_filterDateYmd != null && !_sameYmd(groupDate, _filterDateYmd)) {
          continue;
        }

        final List reqs = (g['requests'] is List)
            ? g['requests'] as List
            : const [];
        for (final r in reqs) {
          if (r is! Map) continue;

          int _toInt(v) {
            if (v is int) return v;
            if (v is double) return v.toInt();
            return int.tryParse('${v ?? ''}') ?? 0;
          }

          String _toStr(v) => v?.toString() ?? '';

          final int reqId = _toInt(r['id']);
          if (reqId == 0) continue;

          final String vege = _toStr(r['vegeName']).trim();
          final String createdAt = _toStr(r['dateInspection']).isNotEmpty
              ? _toStr(r['dateInspection'])
              : (groupDate ?? '');
          final String? status = _toStr(r['status']).isNotEmpty
              ? _toStr(r['status'])
              : null;

          if (byId.containsKey(reqId)) {
            // รวมแบบ immutable ด้วย copyWith
            final cur = byId[reqId]!;
            final next = cur.copyWith(
              veggies: vege.isNotEmpty ? [vege] : null,
              createdAt:
                  cur.createdAt ?? (createdAt.isNotEmpty ? createdAt : null),
              status: cur.status ?? status,
            );
            byId[reqId] = next;
          } else {
            byId[reqId] = InspectRequest(
              id: reqId,
              veggies: vege.isNotEmpty ? [vege] : <String>[],
              createdAt: createdAt.isNotEmpty ? createdAt : null,
              status: status,
            );
          }
        }
      }

      _requests = byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
      return;
    }

    // เคส 2: ฟอร์แมตอื่น ๆ (เผื่อบาง env ยังส่งแบบ flat/data)
    List<dynamic> arr;
    if (res.data is Map && res.data['data'] is List) {
      arr = res.data['data'] as List;
    } else if (res.data is List) {
      arr = res.data as List;
    } else {
      arr = const [];
    }

    var list = arr
        .whereType<Map<String, dynamic>>()
        .map((e) => InspectRequest.fromMap(e))
        .toList();

    // ถ้ามี filterDate ให้กรองด้วย createdAt
    if (_filterDateYmd != null) {
      list = list
          .where(
            (e) => e.createdAt != null && _sameYmd(e.createdAt, _filterDateYmd),
          )
          .toList();
    }

    _requests = list;
  }

  Future<void> _pickFile() async {
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.any);
      if (res != null && res.files.isNotEmpty) {
        setState(() {
          _pickedFile = res.files.first;
          _pickedFileName = _pickedFile!.name;
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('เลือกไฟล์ไม่สำเร็จ: $e')));
    }
  }

  // ===== Dialog สำเร็จ + กลับหน้าแอดมิน =====
  Future<void> _showSuccessDialog({
    required int approved,
    required int rejected,
    required int pending,
  }) async {
    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('บันทึกผลตรวจเสร็จสิ้น'),
        content: Text(
          'อัปเดตสำเร็จแล้ว\n'
          'approved: $approved รายการ\n'
          'rejected: $rejected รายการ\n'
          'pending: $pending รายการ',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('อยู่หน้านี้ต่อ'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _goBackToAdmin(); // pop(true)
            },
            child: const Text('กลับไปหน้าแอดมิน'),
          ),
        ],
      ),
    );
  }

  void _goBackToAdmin() {
    Navigator.of(context).pop(true); // ส่ง result=true กลับให้ Adminpage
  }

  // ✅ เพิ่ม: แมปสถานะอังกฤษ → ข้อความผลตรวจภาษาไทย สำหรับ field "result"
  String _resultTextFromStatus(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return 'ผ่านการตรวจสอบ';
      case 'rejected':
        return 'ไม่ผ่านการตรวจสอบ';
      case 'pending':
      default:
        return 'รอตรวจสอบ';
    }
  }

  // ✅ แทนที่ทั้งเมธอด: ยิง /results/create ครั้งละ 1 ผัก
  Future<void> _submit() async {
    if (_shopId == null || _shop == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ไม่พบข้อมูลร้าน')));
      return;
    }
    if (_requests.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ไม่พบคำขอของร้านนี้')));
      return;
    }

    // เตรียมนับสรุปตามสถานะที่เลือก
    int approvedCount = 0;
    int rejectedCount = 0;
    int pendingCount = 0;

    // สร้าง payload ทีละรายการ (หนึ่งผัก = หนึ่งผลตรวจ)
    final List<Map<String, dynamic>> toPost = [];

    for (final r in _requests) {
      final raw = (_statusByRequest[r.id] ?? r.status ?? 'pending')
          .toLowerCase();
      final status =
          (raw == 'approved' || raw == 'rejected' || raw == 'pending')
          ? raw
          : 'pending';

      if (status == 'approved') approvedCount++;
      if (status == 'rejected') rejectedCount++;
      if (status == 'pending') pendingCount++;

      final resultText = _resultTextFromStatus(status);
      final vegs = (r.veggies.isNotEmpty) ? r.veggies : <String>['ไม่ระบุ'];

      for (final v in vegs) {
        final payload = {
          "shop": {"id": _shopId},
          "shopName": _shop?.shopName ?? "",
          "houseNumber": _shop?.houseNumber,
          "moo": _shop?.moo,
          "street": _shop?.street,
          "tumbon": _shop?.tumbon,
          "amper": _shop?.amper,
          "province": _shop?.province,
          "phone": _shop?.phone,
          "vegeName": v,
          "result": resultText,
          "certificate": null, // ตอนนี้ยังไม่ได้อัปโหลดไฟล์
          "location": "13.7563,100.5018", // หรือจะดึงจาก GPS/DB ก็ได้
        };

        toPost.add(payload);
      }
    }

    try {
      final List<Map<String, dynamic>> successes = [];
      final List<Map<String, dynamic>> failures = [];

      for (final body in toPost) {
        try {
          debugPrint('[POST] /results/create => $body');

          final res = await ApiService.dio.post(
            '/results/create',
            data: body,
            options: Options(contentType: 'application/json'),
          );

          if (res.statusCode != null &&
              res.statusCode! >= 200 &&
              res.statusCode! < 300) {
            successes.add({"request": body, "response": res.data});
          } else {
            failures.add({
              "request": body,
              "error":
                  'HTTP ${res.statusCode ?? '-'} ${res.statusMessage ?? ''}',
            });
          }
        } on DioException catch (e) {
          failures.add({
            "request": body,
            "error":
                'DioException HTTP ${e.response?.statusCode ?? '-'} ${e.response?.data ?? e.message}',
          });
        } catch (e) {
          failures.add({"request": body, "error": e.toString()});
        }
      }

      if (failures.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text("บันทึกผลตรวจเรียบร้อย")));
        await _showSuccessDialog(
          approved: approvedCount,
          rejected: rejectedCount,
          pending: pendingCount,
        );
      } else {
        debugPrint('บางรายการสร้างไม่สำเร็จ: ${failures.length}');
        for (final f in failures) {
          debugPrint('FAIL: ${f["request"]} -> ${f["error"]}');
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'บันทึกสำเร็จบางส่วน (${successes.length}/${toPost.length})',
            ),
          ),
        );
        await _showSuccessDialog(
          approved: approvedCount,
          rejected: rejectedCount,
          pending: pendingCount,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('ผิดพลาด: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sectionBg = const Color(0xFFE7F5E7);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "แจ้งผลตรวจ reportpage.dart",
          style: TextStyle(fontSize: 24),
        ),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'รีเฟรช',
            onPressed: _loading ? null : _bootstrap,
            icon: const Icon(Icons.refresh),
          ),
        ],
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
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.red),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _bootstrap,
                        child: const Text('ลองใหม่'),
                      ),
                    ],
                  ),
                ),
              )
            : (_requests.isEmpty
                  ? const SizedBox.shrink()
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          // แถบแจ้งเตือนวันกรอง (ซ่อนอยู่ตามโค้ดเดิม)
                          // if (_filterDateYmd != null) ...[ ... ],

                          // SECTION 1: ข้อมูลร้าน
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: sectionBg,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  "ข้อมูลร้าน",
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.badge_outlined),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            "ชื่อร้าน",
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            _shop?.shopName ?? "—",
                                            style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 2),
                                      child: Icon(Icons.location_on_outlined),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            "ที่อยู่",
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            _buildAddress(_shop),
                                            style: const TextStyle(
                                              fontSize: 16,
                                              height: 1.3,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // SECTION 2: รายการคำขอ + Dropdown เปลี่ยนสถานะ
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: sectionBg,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  "คำขอตรวจของร้านนี้",
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Column(
                                  children: _requests
                                      .map(
                                        (r) => Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 8.0,
                                          ),
                                          child: _RequestCard(
                                            request: r,
                                            currentStatus:
                                                _statusByRequest[r.id] ??
                                                r.status ??
                                                'pending',
                                            onStatusChanged: (newStatus) {
                                              setState(() {
                                                _statusByRequest[r.id] =
                                                    newStatus;
                                              });
                                            },
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // SECTION 3: แนบไฟล์ผลตรวจ (ถ้ามี) — UI เดิมคงไว้
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: sectionBg,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  "ไฟล์แนบผลตรวจ (ถ้ามี)",
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                OutlinedButton.icon(
                                  onPressed: _pickFile,
                                  icon: const Icon(Icons.upload_file),
                                  label: const Text("อัปโหลดไฟล์ผลตรวจ"),
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    side: const BorderSide(color: Colors.grey),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                  ),
                                ),
                                if (_pickedFileName != null) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          "ไฟล์ที่เลือก: $_pickedFileName",
                                          style: const TextStyle(fontSize: 14),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () => setState(() {
                                          _pickedFileName = null;
                                          _pickedFile = null;
                                        }),
                                        child: const Text("ลบไฟล์"),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),

                          const SizedBox(height: 16),

                          // ปุ่มบันทึก
                          _fullWidthGreenButton(onPressed: _submit),
                          const SizedBox(height: 8),
                        ],
                      ),
                    )),
      ),
      backgroundColor: const Color(0xFFF5F5F5),
    );
  }

  // ปุ่มบันทึกสีเขียว เต็มความกว้าง (helper เล็ก ๆ)
  Widget _fullWidthGreenButton({required VoidCallback onPressed}) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.green,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: const Text(
          "บันทึกผลตรวจ",
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
      ),
    );
  }

  String _formatDate(String inputYmd) {
    final dt = DateTime.tryParse(inputYmd);
    if (dt == null) return inputYmd;
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final yyyy = dt.year.toString();
    return '$dd/$mm/$yyyy';
  }

  String _buildAddress(Shop? s) {
    if (s == null) return "-";
    String _orEmpty(String? v) => v?.trim() ?? "";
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
}

// ====== Models ======
class Shop {
  final int id;
  final String shopName;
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

/// คำขอ 1 รายการ (immutable) + copyWith สำหรับรวมข้อมูล
class InspectRequest {
  final int id;
  final List<String> veggies; // เก็บเป็นลิสต์ของชื่อผัก (ไม่ซ้ำ)
  final String? createdAt; // ใช้เก็บ dateInspection
  final String? status;

  InspectRequest({
    required this.id,
    required this.veggies,
    this.createdAt,
    this.status,
  });

  /// รวม/อัปเดตค่าบางฟิลด์แบบ immutable
  InspectRequest copyWith({
    List<String>? veggies,
    String? createdAt,
    String? status,
  }) {
    // รวมรายการผัก + กันซ้ำ
    final merged = <String>[
      ...this.veggies,
      if (veggies != null) ...veggies,
    ].where((e) => e.trim().isNotEmpty).toList();

    final seen = <String>{};
    final uniqueVeggies = <String>[];
    for (final v in merged) {
      if (seen.add(v)) uniqueVeggies.add(v);
    }

    return InspectRequest(
      id: id,
      veggies: uniqueVeggies,
      createdAt: createdAt ?? this.createdAt,
      status: status ?? this.status,
    );
  }

  factory InspectRequest.fromMap(Map<String, dynamic> json) {
    final singleVeg = (json['vegeName'] ?? json['req_vegename'])?.toString();
    List<String> vegs;
    if (singleVeg != null && singleVeg.trim().isNotEmpty) {
      vegs = [singleVeg];
    } else {
      final rawVeg =
          json['veggies'] ??
          json['items'] ??
          json['vegetables'] ??
          json['veggie_list'];
      if (rawVeg is List) {
        vegs = rawVeg.map((e) => e.toString()).toList();
      } else if (rawVeg is String) {
        vegs = rawVeg
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
      } else {
        vegs = [];
      }
    }

    return InspectRequest(
      id: (json['id'] ?? json['request_id']) is int
          ? (json['id'] ?? json['request_id'])
          : int.tryParse((json['id'] ?? json['request_id']).toString()) ?? 0,
      veggies: vegs,
      createdAt:
          json['dateInspection']?.toString() ?? json['created_at']?.toString(),
      status: json['status']?.toString(),
    );
  }
}

/// การ์ดคำขอ + Dropdown เปลี่ยนสถานะ (pending/approved/rejected)
class _RequestCard extends StatelessWidget {
  final InspectRequest request;
  final String currentStatus;
  final ValueChanged<String> onStatusChanged;

  // อนุญาต 3 สถานะ
  static const List<String> _statusOptions = [
    'pending',
    'approved',
    'rejected',
  ];

  const _RequestCard({
    required this.request,
    required this.currentStatus,
    required this.onStatusChanged,
  });

  Color _statusColor(String s) {
    switch (s.toLowerCase()) {
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      case 'pending':
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    // ถ้าค่าเดิมนอกเหนือ allowed → บังคับให้ dropdown แสดงเป็น pending
    final allowed = _statusOptions.toSet();
    final dropdownValue = allowed.contains(currentStatus.toLowerCase())
        ? currentStatus.toLowerCase()
        : 'pending';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.assignment_outlined),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  "คำขอ",
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: Colors.blueGrey.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blueGrey.shade100),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: dropdownValue,
                    items: _statusOptions
                        .map(
                          (s) => DropdownMenuItem(
                            value: s,
                            child: Text(
                              s,
                              style: TextStyle(
                                color: _statusColor(s),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) onStatusChanged(v.toLowerCase());
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (request.veggies.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: request.veggies
                  .map(
                    (v) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        border: Border.all(color: Colors.green.shade200),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        v,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }
}
