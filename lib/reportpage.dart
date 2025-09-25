import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safevege/config/api_service.dart';

class Reportpage extends StatefulWidget {
  const Reportpage({super.key});

  @override
  State<Reportpage> createState() => _ReportpageState();
}

class _ReportpageState extends State<Reportpage> {
  bool _loading = true;
  String? _error;

  int? _shopId;
  Shop? _shop;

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

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      _shopId =
          prefs.getInt('shop_id') ??
          int.tryParse(prefs.getString('shop_id') ?? '');

      if (_shopId == null || _shopId! <= 0) {
        setState(() {
          _error = 'ไม่พบ shop_id ในเครื่อง กรุณาเข้าสู่ระบบใหม่';
          _loading = false;
        });
        return;
      }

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

    List<dynamic> arr;
    if (res.data is List) {
      arr = res.data as List;
    } else if (res.data is Map && res.data['data'] is List) {
      arr = res.data['data'] as List;
    } else {
      arr = const [];
    }

    _requests = arr
        .whereType<Map<String, dynamic>>()
        .map((e) => InspectRequest.fromMap(e))
        .toList();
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

  void _submit() async {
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

    // รวมผลสถานะต่อคำขอ + กันค่าแปลก/failed ออก (เหลือ pending/passed เท่านั้น)
    final allowed = {'pending', 'passed'};
    final List<Map<String, dynamic>> updates = _requests.map((r) {
      String s = (_statusByRequest[r.id] ?? r.status ?? 'pending')
          .toLowerCase();
      if (!allowed.contains(s)) s = 'pending';
      return {"id": r.id, "status": s};
    }).toList();

    final payload = {
      "shop_id": _shopId,
      "updates": updates, // [{id, status}, ...]
      "file_name": _pickedFileName, // ถ้าอัปโหลดไฟล์จริง ใช้ FormData กับไฟล์
    };

    // TODO: เรียก API จริง เช่น (ตัวอย่าง):
    // await ApiService.dio.post(
    //   '/inspection-results/update-status',
    //   data: FormData.fromMap({
    //     "shop_id": _shopId,
    //     "updates": jsonEncode(updates),
    //     if (_pickedFile != null)
    //       "file": await MultipartFile.fromFile(_pickedFile!.path!, filename: _pickedFileName),
    //   }),
    // );

    debugPrint("== บันทึกผลตรวจ (อัปเดตสถานะคำขอ) ==");
    debugPrint(payload.toString());

    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text("บันทึกผลตรวจเรียบร้อย")));
  }

  @override
  Widget build(BuildContext context) {
    final sectionBg = const Color(0xFFE7F5E7);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "แจ้งผลตรวจreportpage.dart",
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

                          // SECTION 3: แนบไฟล์ผลตรวจ (ถ้ามี)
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
                          Sized_BOX_FULL_WIDTH_GREEN_BUTTON(onPressed: _submit),
                          const SizedBox(height: 8),
                        ],
                      ),
                    )),
      ),
      backgroundColor: const Color(0xFFF5F5F5),
    );
  }

  // ปุ่มบันทึกสีเขียว เต็มความกว้าง (helper เล็ก ๆ)
  Widget Sized_BOX_FULL_WIDTH_GREEN_BUTTON({required VoidCallback onPressed}) {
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

/// คำขอ 1 รายการ
class InspectRequest {
  final int id;
  final List<String> veggies;
  final String? createdAt;
  final String? status;

  InspectRequest({
    required this.id,
    required this.veggies,
    this.createdAt,
    this.status,
  });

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

/// การ์ดคำขอ + Dropdown เปลี่ยนสถานะ (pending/passed)
class _RequestCard extends StatelessWidget {
  final InspectRequest request;
  final String currentStatus;
  final ValueChanged<String> onStatusChanged;

  // เหลือเฉพาะ 2 สถานะ
  static const List<String> _statusOptions = ['pending', 'passed'];

  const _RequestCard({
    required this.request,
    required this.currentStatus,
    required this.onStatusChanged,
  });

  Color _statusColor(String s) {
    switch (s.toLowerCase()) {
      case 'passed':
        return Colors.green;
      case 'pending':
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    // ถ้าค่าเดิมเป็น failed/อื่น ๆ → บังคับให้ dropdown แสดงเป็น pending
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
              Expanded(
                child: Text(
                  "คำขอ ",
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),

              // แสดง Dropdown ตลอดเวลา → เปลี่ยนกลับได้เสมอ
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
