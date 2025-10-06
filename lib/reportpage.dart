import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';
import 'package:safevege/config/api_service.dart';

class Reportpage extends StatefulWidget {
  const Reportpage({
    super.key,
    this.shopId,                 // รับจาก Adminpage (ต้องมี)
    this.dateInspection,         // (YYYY-MM-DD) ต้องส่งมาจาก Adminpage
    this.shop,                   // ป้อนข้อมูลร้านมาเลย (optional)
    this.initialRequests,        // ป้อนรายการคำขอมาเลย (optional)
    this.onSubmit,               // callback ส่งผลสรุปกลับไป (optional)
    this.stopOnFirstRejected = false, // true = เจอ rejected ตัวแรกแล้วหยุดทันที
  });

  final int? shopId;
  final String? dateInspection;

  final Shop? shop;
  final List<InspectRequest>? initialRequests;
  final void Function(SubmitResult result)? onSubmit;
  final bool stopOnFirstRejected;

  @override
  State<Reportpage> createState() => _ReportpageState();
}

class _ReportpageState extends State<Reportpage> {
  bool _loading = true;
  bool _saving = false;
  String? _error;

  int? _shopId;
  Shop? _shop;

  /// วันที่ที่ “ต้อง” ใช้ (จากหน้าแอดมินเท่านั้น)
  String? _dayYMD;

  /// รายการคำขอของวันเดียว (_dayYMD)
  final List<InspectRequest> _dayList = [];

  /// เก็บสถานะของแต่ละ request keyId -> status
  final Map<int, String> _statusByRequest = {};

  /// cache: reqId -> รายชื่อผัก
  final Map<int, List<String>> _veggiesByRequestId = {};

  /// ไฟล์แนบ (จะอัปให้แต่ละ approved ตอนกดบันทึก)
  PlatformFile? _pickedFile;
  String? _pickedFileName;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  // ================== CONFIG จุดเดียวเปลี่ยนเส้นได้ง่าย ==================
  /// ดึงรายการคำขอตามร้าน+วัน (กลุ่มตามวันเดียว)
  String _getGroupedEndpointForDay(int shopId, String ymd) =>
      '/requests/grouped-by-date/$shopId/$ymd';

  /// ดึง “รายชื่อผัก” ของคำขอจาก (shopId, reqId)
  String _getVeggiesEndpoint(int shopId, int reqId) =>
      '/requests/$shopId/$reqId/veggies';

  /// อัปเดตสถานะของแต่ละคำขอ
  Future<Response> _putStatus({
    required int requestId,
    required String status,         // approved | rejected | pending
    required String dateInspection, // ใช้วันจากแอดมิน (_dayYMD)
    String? location,               // "lat,lng"
  }) {
    return ApiService.dio.put(
      '/requests/$requestId',
      data: {
        'status': status,
        'dateInspection': dateInspection,
        if (location != null && location.trim().isNotEmpty) 'location': location,
      },
    );
  }

  /// อัปโหลดไฟล์แนบ (ถ้า backend รองรับไฟล์ — ปรับ path/field ตามต้องการ)
  Future<Response> _uploadAttachment({
    required int requestId,
    required PlatformFile file,
  }) async {
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        file.path!,
        filename: file.name,
      ),
    });
    return ApiService.dio.post('/requests/$requestId/attachment', data: form);
  }
  // =======================================================================

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
      _dayList.clear();
      _statusByRequest.clear();
      _veggiesByRequestId.clear();
      _pickedFile = null;
      _pickedFileName = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();

      // shopId: เอาจาก widget ก่อน, ไม่งั้น prefs
      _shopId = widget.shopId ??
          prefs.getInt('shop_id') ??
          int.tryParse(prefs.getString('shop_id') ?? '');

      if (_shopId == null || _shopId! <= 0) {
        setState(() {
          _error = 'ไม่พบ shop_id (ไม่ได้ส่งจาก Adminpage และไม่มีในเครื่อง)';
          _loading = false;
        });
        return;
      }

      // วันที่ “ต้องส่งมาจากหน้าแอดมิน” เท่านั้น
      _dayYMD = _toYmd(widget.dateInspection);
// ถ้าจาก admin ส่งมาเป็น "ไม่ระบุวันที่" หรือ parse ไม่ได้ → ลอง prefs → ถ้าไม่ได้จริง ใช้วันนี้
if (_dayYMD == null) {
  final prefs = await SharedPreferences.getInstance();
  _dayYMD = _toYmd(prefs.getString('date_inspection')) ??
      '${DateTime.now().year.toString().padLeft(4,'0')}-'
      '${DateTime.now().month.toString().padLeft(2,'0')}-'
      '${DateTime.now().day.toString().padLeft(2,'0')}';
}


      // ข้อมูลร้าน
      _shop = widget.shop ?? Shop(id: _shopId!, shopName: 'ร้าน $_shopId');

      // 1) ถ้า parent ป้อน initialRequests มา → กรองเฉพาะวันจากแอดมิน
      if ((widget.initialRequests?.isNotEmpty ?? false)) {
        final filtered = widget.initialRequests!
            .where((r) => _toYmd(r.dateInspection) == _dayYMD)
            .toList();

        for (final r in filtered) {
          if (r.keyId == 0) {
            debugPrint('[Reportpage] skip row without id (local) => ${r.vegeName}');
            continue;
          }
          _dayList.add(r);
        }

        // ดึงผักของทุก req
        await _fetchVeggiesForRequests(_shopId!, _dayList);
      } else {
        // 2) ยิง API จริง เฉพาะวันจากแอดมิน
        await _fetchGroupedForDay(shopId: _shopId!, dateYMD: _dayYMD!);
      }

      // เตรียมสถานะตั้งต้น
      for (final r in _dayList) {
        if (r.keyId == 0) continue;
        _statusByRequest[r.keyId] = (r.status ?? 'pending').toLowerCase();
      }

      setState(() => _loading = false);
    } catch (e) {
      setState(() {
        _error = 'เกิดข้อผิดพลาด: $e';
        _loading = false;
      });
    }
  }

  /// เรียก API ดึงเฉพาะวันเดียว
  Future<void> _fetchGroupedForDay({
  required int shopId,
  required String dateYMD,
}) async {
  final path = _getGroupedEndpointForDay(shopId, dateYMD);
  final res = await ApiService.dio.get(path);

  final List raw = (res.data is List) ? res.data as List
      : (res.data is Map && res.data['data'] is List) ? res.data['data'] as List
      : (res.data is Map && res.data['requests'] is List) ? res.data['requests'] as List
      : const [];

  _dayList.clear();

  for (final e in raw) {
    final m = (e is Map) ? e.map((k, v) => MapEntry(k.toString(), v)) : <String, dynamic>{};

    // รองรับชื่อคีย์ requestId หลายแบบ
    final dynamic anyRequestId = m['requestsID'] ?? m['requestsId']
        ?? m['requestID'] ?? m['requestId'] ?? m['request_id'] ?? m['id'];

    // ---- จุดสำคัญเรื่องวันที่ ----
    // พยายามอ่านจาก dateInspection ก่อน, ถ้าไม่มีลอง appointmentDay
    final itemDate =
        _toYmd(m['dateInspection'] ?? m['date_inspection']) ??
        _toYmd(m['appointmentDay'] ?? m['appointment_day']);

    final item = InspectRequest.fromGroupedMap(
      id: m['id'],
      requestId: anyRequestId,
      vegeName: m['vegeName'] ?? m['vege_name'] ?? m['vegetable'] ?? m['item'],
      appointmentDay: m['appointmentDay'] ?? m['appointment_day'],
      // ถ้าแถวไหนไม่ระบุวัน ให้ fallback เป็นวันกลุ่มที่เราขอมา
      dateInspection: itemDate ?? dateYMD,
      status: m['status'],
    );

    if (item.keyId == 0) {
      debugPrint('[Reportpage] skip row without id => $m');
      continue;
    }

    // ถ้าแถวนี้ "มีวัน" และ "ไม่ตรง" กับวันกลุ่ม ค่อยตัดทิ้ง
    if (itemDate != null && itemDate != dateYMD) continue;

    _dayList.add(item);
  }

  await _fetchVeggiesForRequests(shopId, _dayList);
}


  /// ดึงรายชื่อผักสำหรับหลายคำขอ (shopId คงที่, reqId หลายตัว)
  Future<void> _fetchVeggiesForRequests(int shopId, List<InspectRequest> reqs) async {
    final targets = reqs
        .where((r) => r.keyId != 0 && !_veggiesByRequestId.containsKey(r.keyId))
        .toList();

    for (final r in targets) {
      try {
        final vegeList = await _fetchVeggies(shopId: shopId, reqId: r.keyId);
        _veggiesByRequestId[r.keyId] = vegeList;
      } catch (e) {
        debugPrint('[Reportpage] fetch veggies failed for req#${r.keyId}: $e');
        _veggiesByRequestId[r.keyId] = const [];
      }
    }
    if (mounted) setState(() {});
  }

  /// เรียก API ดึงรายชื่อผักของ reqId เดียว
  Future<List<String>> _fetchVeggies({required int shopId, required int reqId}) async {
    final path = _getVeggiesEndpoint(shopId, reqId);
    final res = await ApiService.dio.get(path);
    final data = res.data;

    // รองรับหลายรูปแบบ response
    if (data is List) {
      return data.map((e) => _extractVegeName(e)).where((s) => s.isNotEmpty).toList();
    }
    if (data is Map && data['data'] is List) {
      final List list = data['data'] as List;
      return list.map((e) => _extractVegeName(e)).where((s) => s.isNotEmpty).toList();
    }
    if (data is Map) {
      final List? list = (data['veggies'] ?? data['items']) as List?;
      if (list != null) {
        return list.map((e) => _extractVegeName(e)).where((s) => s.isNotEmpty).toList();
      }
    }
    return const [];
  }

  /// ดึงชื่อผักจาก element ที่อาจเป็น String หรือ Map ที่มี key ต่างกัน
  String _extractVegeName(dynamic e) {
    if (e == null) return '';
    if (e is String) return e.trim();
    if (e is Map) {
      final m = e.map((k, v) => MapEntry(k.toString().toLowerCase(), v));
      final v = m['vegename'] ?? m['vege_name'] ?? m['vegetable'] ?? m['name'] ?? m['title'];
      return (v?.toString().trim() ?? '');
    }
    return e.toString().trim();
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('เลือกไฟล์ไม่สำเร็จ: $e')));
    }
  }

  /// ===== Helper: ดึง location จาก SharedPreferences ถ้ามี =====
  Future<String?> _getLocationFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      String? lat =
          prefs.getString('lat') ??
              prefs.getString('latitude') ??
              prefs.getString('last_latitude');
      String? lng =
          prefs.getString('lng') ??
              prefs.getString('longitude') ??
              prefs.getString('last_longitude');

      lat ??=
          prefs.getDouble('lat')?.toString() ??
              prefs.getDouble('latitude')?.toString() ??
              prefs.getDouble('last_latitude')?.toString();
      lng ??=
          prefs.getDouble('lng')?.toString() ??
              prefs.getDouble('longitude')?.toString() ??
              prefs.getDouble('last_longitude')?.toString();

      if (lat != null &&
          lng != null &&
          lat.trim().isNotEmpty &&
          lng.trim().isNotEmpty) {
        return '${lat.trim()},${lng.trim()}';
      }
    } catch (_) {}
    return null;
  }

  void _onRejected(InspectRequest r) {
    debugPrint('VVD: request ${r.keyId} rejected (${r.vegeName})');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('VVD: ปฏิเสธ ${r.vegeName ?? r.keyId.toString()}')),
      );
    }
  }

  Future<void> _submitUploadIfNeeded(int requestId) async {
    if (_pickedFile == null || _pickedFile?.path == null) return;
    try {
      await _uploadAttachment(requestId: requestId, file: _pickedFile!);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('อัปโหลดไฟล์แนบล้มเหลว (req#$requestId): $e')),
      );
    }
  }

  /// ส่งเฉพาะคำขอของ “วันจากแอดมิน”
  Future<void> _submit() async {
    if (_saving) return;

    if (_dayList.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('ไม่มีคำขอในวันนี้')));
      return;
    }

    if (_shopId == null || _dayYMD == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('ขาดข้อมูล shop_id หรือวันที่')));
      return;
    }

    setState(() => _saving = true);

    try {
      final loc = await _getLocationFromPrefs();

      int approvedUpdated = 0;
      int rejectedCount = 0;
      int pendingCount = 0;

      final approvedItems = <InspectRequest>[];
      final rejectedItems = <InspectRequest>[];
      final pendingItems = <InspectRequest>[];

      for (final r in _dayList) {
        final rid = r.keyId;
        if (rid == 0) {
          pendingCount++;
          pendingItems.add(r);
          debugPrint('[Reportpage] skip submit: request has no valid id => ${r.vegeName}');
          continue;
        }

        final status =
            (_statusByRequest[rid] ?? r.status ?? 'pending').toLowerCase();

        if (status == 'approved') {
          await _putStatus(
            requestId: rid,
            status: 'approved',
            dateInspection: _dayYMD!, // ใช้วันจากหน้าแอดมิน
            location: loc,
          );
          approvedUpdated++;
          approvedItems.add(r);

          await _submitUploadIfNeeded(rid);
        } else if (status == 'rejected') {
          rejectedCount++;
          rejectedItems.add(r);

          // ถ้าต้องการยิง rejected จริง เปิดได้:
          // await _putStatus(
          //   requestId: rid,
          //   status: 'rejected',
          //   dateInspection: _dayYMD!,
          //   location: loc,
          // );

          _onRejected(r);
          if (widget.stopOnFirstRejected) {
            if (!mounted) return;
            setState(() => _saving = false);
            widget.onSubmit?.call(SubmitResult(
              dayYMD: _dayYMD!,
              approved: approvedItems,
              rejected: rejectedItems,
              pending: pendingItems,
            ));
            return;
          }
        } else {
          pendingCount++;
          pendingItems.add(r);
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'อัปเดต approved $approvedUpdated รายการ • ปฏิเสธ $rejectedCount • ค้างพิจารณา $pendingCount',
          ),
        ),
      );

      widget.onSubmit?.call(SubmitResult(
        dayYMD: _dayYMD!,
        approved: approvedItems,
        rejected: rejectedItems,
        pending: pendingItems,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('บันทึกล้มเหลว: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sectionBg = const Color(0xFFE7F5E7);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "แจ้งผลตรวจ",
          style: TextStyle(fontSize: 20),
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
                ? _ErrorBox(error: _error!, onRetry: _bootstrap)
                : _dayList.isEmpty
                    ? const _Empty(label: '— ร้านนี้ยังไม่มีคำขอในวันดังกล่าว —')
                    : ListView(
                        padding: const EdgeInsets.all(12),
                        children: [
                          // หัวข้อมูลร้าน + วัน (จากหน้าแอดมิน)
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: sectionBg,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _shop?.shopName ?? "—",
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  "วันที่ส่งตรวจ: ${_dayYMD == null ? '—' : _formatDate(_dayYMD!)}",
                                ),
                                if (_shop != null &&
                                    _shop!.fullAddress.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    _shop!.fullAddress,
                                    style: const TextStyle(height: 1.3),
                                  ),
                                ],
                              ],
                            ),
                          ),

                          const SizedBox(height: 12),

                          // รายการคำขอของวันนั้น
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: sectionBg,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text("คำขอตรวจของวันนี้",
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16)),
                                const SizedBox(height: 8),
                                ..._dayList.map(
                                  (r) => Padding(
                                    padding:
                                        const EdgeInsets.only(bottom: 8.0),
                                    child: _RequestCard(
                                      request: r,
                                      currentStatus: _statusByRequest[r.keyId] ??
                                          r.status ??
                                          'pending',
                                      veggies: _veggiesByRequestId[r.keyId] ?? const [],
                                      onStatusChanged: (newStatus) {
                                        setState(() {
                                          if (r.keyId == 0) return;
                                          _statusByRequest[r.keyId] =
                                              newStatus.toLowerCase();
                                        });
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 12),

                          // แนบไฟล์หนึ่งไฟล์ ใช้ร่วมเวลาส่ง approved
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: sectionBg,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text("ไฟล์แนบผลตรวจ (ถ้ามี)",
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16)),
                                const SizedBox(height: 6),
                                OutlinedButton.icon(
                                  onPressed: _pickFile,
                                  icon: const Icon(Icons.upload_file),
                                  label: const Text("อัปโหลดไฟล์ผลตรวจ"),
                                ),
                                if (_pickedFileName != null) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          "ไฟล์ที่เลือก: $_pickedFileName",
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
                                  )
                                ]
                              ],
                            ),
                          ),

                          const SizedBox(height: 16),
                          _fullWidthGreenButton(
                            onPressed: _saving ? null : _submit,
                          ),
                        ],
                      ),
      ),
      backgroundColor: const Color(0xFFF5F5F5),
    );
  }

  Widget _fullWidthGreenButton({required VoidCallback? onPressed}) => SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10)),
          ),
          child: const Text("บันทึกผลตรวจ",
              style: TextStyle(color: Colors.white, fontSize: 16)),
        ),
      );

  String _formatDate(String input) {
    final dt = DateTime.tryParse(input);
    if (dt == null) return input;
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final yyyy = dt.year.toString();
    return "$dd/$mm/$yyyy";
  }

  String? _toYmd(String? s) {
  final t = (s ?? '').trim();
  if (t.isEmpty) return null;
  if (t == 'ไม่ระบุวันที่') return null;

  final re = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  if (re.hasMatch(t)) return t;

  if (t.length >= 10 && RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(t.substring(0, 10))) {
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

}

// ====== Models & Widgets ======

class SubmitResult {
  final String dayYMD; // จะเป็นวันที่จากแอดมิน
  final List<InspectRequest> approved;
  final List<InspectRequest> rejected;
  final List<InspectRequest> pending;
  const SubmitResult({
    required this.dayYMD,
    required this.approved,
    required this.rejected,
    required this.pending,
  });
}

class InspectRequest {
  /// หลังบ้านบางที่ใช้ id, บางที่ใช้ requestsID/requestId
  /// เก็บทั้งสอง แต่ "ต้อง" มีอย่างน้อยหนึ่งอัน != 0
  final int id;         // 0 ถ้าไม่ส่งมา
  final int requestId;  // 0 ถ้าไม่ส่งมา

  final String? vegeName;        // optional
  final String? appointmentDay;
  final String? dateInspection;
  final String? status;

  InspectRequest({
    required this.id,
    required this.requestId,
    this.vegeName,
    this.appointmentDay,
    this.dateInspection,
    this.status,
  });

  /// ใช้เป็นคีย์หลักเสมอ; ถ้าไม่มีจริง ๆ จะคืน 0
  int get keyId => requestId != 0 ? requestId : id;

  static int _toIntRobust(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is double) return v.toInt();
    final s = v.toString().trim();
    if (s.isEmpty || s.toLowerCase() == 'null') return 0;
    final asNum = num.tryParse(s);
    return asNum?.toInt() ?? int.tryParse(s) ?? 0;
  }

  factory InspectRequest.fromGroupedMap({
    required dynamic id,
    required dynamic requestId,
    required dynamic vegeName,
    required dynamic appointmentDay,
    required String? dateInspection,
    dynamic status,
  }) {
    return InspectRequest(
      id: _toIntRobust(id),
      requestId: _toIntRobust(requestId),
      vegeName: vegeName?.toString(),
      appointmentDay: appointmentDay?.toString(),
      dateInspection: dateInspection,
      status: status?.toString(),
    );
  }
}

class _RequestCard extends StatelessWidget {
  final InspectRequest request;
  final String currentStatus;
  final List<String> veggies;
  final ValueChanged<String> onStatusChanged;

  static const List<String> _statusOptions = [
    'pending',
    'approved',
    'rejected',
  ];

  const _RequestCard({
    super.key,
    required this.request,
    required this.currentStatus,
    required this.veggies,
    required this.onStatusChanged,
  });

  Color _statusColor(String s) {
    switch (s.toLowerCase()) {
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  String _fmt(String? ymd) {
    if (ymd == null || ymd.isEmpty) return "—";
    final dt = DateTime.tryParse(ymd);
    if (dt == null) return ymd;
    return "${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}";
  }

  @override
  Widget build(BuildContext context) {
    final dropdownValue = _statusOptions.contains(currentStatus.toLowerCase())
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
          // บรรทัดบน: ผัก (fallback: รายชื่อผักชุดแรก) + สถานะ + หมายเลขคำขอ
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.local_florist, color: Colors.green),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.vegeName ?? (veggies.isNotEmpty ? veggies.first : "-"),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text('REQ# ${request.keyId}',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.black54)),
                  ],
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

          // นัดตรวจ
          Row(
            children: [
              const Icon(Icons.schedule, size: 18),
              const SizedBox(width: 6),
              Text("นัดตรวจ: ${_fmt(request.appointmentDay)}"),
            ],
          ),

          // รายชื่อผัก (ที่ดึงจาก shopId + reqId)
          if (veggies.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('ผักในคำขอนี้', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: veggies
                  .toSet()
                  .map(
                    (v) => Chip(
                      label: Text(v),
                      backgroundColor: const Color(0xFFF0FFF0),
                      side: BorderSide(color: Colors.green.shade200),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class Shop {
  final int id;
  final String shopName;
  final String? phone;
  final String? houseNumber, moo, street, tumbon, amper, province;

  Shop({
    required this.id,
    required this.shopName,
    this.phone,
    this.houseNumber,
    this.moo,
    this.street,
    this.tumbon,
    this.amper,
    this.province,
  });

  String get fullAddress {
    final line1 = [
      if ((houseNumber ?? '').trim().isNotEmpty)
        "บ้านเลขที่ ${houseNumber!.trim()}",
      if ((moo ?? '').trim().isNotEmpty) "หมู่ ${moo!.trim()}",
      if ((street ?? '').trim().isNotEmpty) street!.trim(),
    ].join(" ");
    final line2 = [
      if ((tumbon ?? '').trim().isNotEmpty) "ตำบล ${tumbon!.trim()}",
      if ((amper ?? '').trim().isNotEmpty) "อำเภอ ${amper!.trim()}",
      if ((province ?? '').trim().isNotEmpty) "จังหวัด ${province!.trim()}",
    ].join(" ");
    return [line1, line2].where((e) => e.trim().isNotEmpty).join("\n");
  }

  factory Shop.fromMap(Map<String, dynamic> json) => Shop(
        id: (json['id'] ?? json['shop_id']) is int
            ? (json['id'] ?? json['shop_id'])
            : int.tryParse('${json['id'] ?? json['shop_id']}') ?? 0,
        shopName: (json['shopName'] ?? json['shop_name'] ?? '').toString(),
        phone: json['phone']?.toString(),
        houseNumber: json['houseNumber']?.toString(),
        moo: json['moo']?.toString(),
        street: json['street']?.toString(),
        tumbon: json['tumbon']?.toString(),
        amper: json['amper']?.toString(),
        province: json['province']?.toString(),
      );
}

class _Empty extends StatelessWidget {
  final String label;
  const _Empty({super.key, required this.label});
  @override
  Widget build(BuildContext context) => Center(child: Text(label));
}

class _ErrorBox extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  const _ErrorBox({super.key, required this.error, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                error,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red),
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: onRetry, child: const Text('ลองใหม่')),
            ],
          ),
        ),
      );
}
