import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safevege/config/api_service.dart';

class Appointmentpage extends StatefulWidget {
  const Appointmentpage({
    super.key,
    this.shopId, // ✅ ใหม่: รับ shopId ทาง constructor
    this.shopName = "ร้าน A",
    this.shopAddress = "บ้านเลขที่ 123 หมู่ 1 ต.ริมกก อ.เมือง จ.เชียงราย",
    this.lat,
    this.lng,
    this.veggies = const [],
  });

  final int? shopId; // ✅ ใหม่
  final String shopName;
  final String shopAddress;
  final double? lat;
  final double? lng;
  final List<String> veggies;

  @override
  State<Appointmentpage> createState() => _AppointmentpageState();
}

class _AppointmentpageState extends State<Appointmentpage> {
  bool _loading = true;
  String? _error;

  int? _shopId;
  DateTime? _selectedDate;

  List<String> _veggies = [];
  List<int> _pendingRequestIds = [];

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

      // ✅ ใช้ shopId จาก constructor ก่อน ถ้าไม่มีค่อยไปอ่านจาก SharedPreferences
      _shopId = widget.shopId ??
          (prefs.getInt('shop_id') ??
              int.tryParse(prefs.getString('shop_id') ?? ''));

      if (_shopId == null || _shopId! <= 0) {
        setState(() {
          _error = 'ไม่พบ shop_id ในเครื่อง';
          _loading = false;
        });
        return;
      }

      await _fetchRequestsByShopId(_shopId!);

      // ถ้ามี veggies ที่ส่งมาจากหน้าเดิม ให้รวมเข้ากับที่โหลดได้ (กันกรณี API ยังว่าง)
      if (widget.veggies.isNotEmpty) {
        final s = {..._veggies, ...widget.veggies};
        _veggies = s.toList()..sort();
      }

      setState(() => _loading = false);
    } catch (e) {
      setState(() {
        _error = 'เกิดข้อผิดพลาด: $e';
        _loading = false;
      });
    }
  }

  Future<void> _fetchRequestsByShopId(int id) async {
    final res = await ApiService.dio.get('/requests/shop/$id');

    final List dataList;
    if (res.data is List) {
      dataList = res.data as List;
    } else if (res.data is Map && res.data['data'] is List) {
      dataList = res.data['data'] as List;
    } else {
      dataList = const [];
    }

    final Set<String> vegSet = {};
    final List<int> pendingIds = [];

    for (final e in dataList.whereType<Map<String, dynamic>>()) {
      final status = (e['status'] ?? '').toString().toLowerCase();
      if (status == 'pending') {
        final name =
            (e['vegeName'] ?? e['req_vegename'] ?? '').toString().trim();
        if (name.isNotEmpty) vegSet.add(name);

        final idAny = e['id'];
        final reqId = idAny is int ? idAny : int.tryParse('$idAny');
        if (reqId != null) pendingIds.add(reqId);
      }
    }

    _veggies = vegSet.toList()..sort();
    _pendingRequestIds = pendingIds;
  }

  Future<void> _openGoogleMaps(double lat, double lng) async {
    final url = Uri.parse(
      "https://www.google.com/maps/dir/?api=1&destination=$lat,$lng",
    );
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("ไม่สามารถเปิด Google Maps ได้")),
      );
    }
  }

  Future<void> _submit() async {
    if (_selectedDate == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("กรุณาเลือกวันตรวจ")));
      return;
    }
    if (_shopId == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("ไม่พบ shop_id")));
      return;
    }
    if (_pendingRequestIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("ไม่พบบันทึกรอตรวจของร้านนี้")),
      );
      return;
    }

    final dateIso =
        "${_selectedDate!.year.toString().padLeft(4, '0')}-"
        "${_selectedDate!.month.toString().padLeft(2, '0')}-"
        "${_selectedDate!.day.toString().padLeft(2, '0')}";

    try {
      await ApiService.dio.post(
        '/requests/appointment',
        data: {
          "shop_id": _shopId,
          "appointmentDay": dateIso,
          "request_ids": _pendingRequestIds,
        },
      );
    } catch (e) {
      // fallback แบบ patch ทีละคำขอ
      for (final id in _pendingRequestIds) {
        try {
          await ApiService.dio.patch(
            '/requests/$id',
            data: {"appointmentDay": dateIso},
          );
        } catch (_) {}
      }
    }

    if (!mounted) return;
    final dateStr =
        "${_selectedDate!.day.toString().padLeft(2, '0')}/"
        "${_selectedDate!.month.toString().padLeft(2, '0')}/"
        "${_selectedDate!.year}";
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("กำหนดวันตรวจ: $dateStr เรียบร้อย")),
    );

    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final lightBg = const Color(0xFFE7F5E7);
    final primary = const Color(0xFF47A7F5);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "นัดวันตรวจappointmentpage.dart",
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
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: _bootstrap,
                            child: const Text('ลองใหม่'),
                          ),
                        ],
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: lightBg,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                "ข้อมูลร้านที่ส่งคำขอ",
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 20,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                "ชื่อร้าน: ${widget.shopName}",
                                style: const TextStyle(fontSize: 18),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                "ที่อยู่: ${widget.shopAddress}",
                                style: const TextStyle(fontSize: 18),
                              ),
                              const SizedBox(height: 6),
                              if (widget.lat != null && widget.lng != null)
                                ElevatedButton.icon(
                                  onPressed: () =>
                                      _openGoogleMaps(widget.lat!, widget.lng!),
                                  icon: const Icon(Icons.map, color: Colors.white),
                                  label: const Text(
                                    "เปิดแผนที่นำทาง",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.blue,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                      horizontal: 20,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    elevation: 2,
                                  ),
                                )
                              else
                                const Text(
                                  "พิกัดแนบ: -",
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: Colors.black87,
                                  ),
                                ),
                              const SizedBox(height: 10),
                              const Text(
                                "ผักที่ส่งตรวจ:",
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              if (_veggies.isEmpty)
                                const Text(
                                  "— ไม่พบผักสถานะรอตรวจ —",
                                  style: TextStyle(fontSize: 16),
                                )
                              else
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: _veggies
                                      .map(
                                        (v) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                              color: Colors.green.shade200,
                                            ),
                                          ),
                                          child: Text(
                                            v,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 18,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: lightBg,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                "เลือกวันตรวจ",
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                "เลือกวันตั้งแต่วันนี้ไปจนถึงภายใน 1 ปี",
                                style: TextStyle(
                                  color: Colors.black54,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Card(
                                elevation: 1.5,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                    horizontal: 6,
                                  ),
                                  child: Theme(
                                    data: Theme.of(context).copyWith(
                                      colorScheme: Theme.of(context)
                                          .colorScheme
                                          .copyWith(
                                            primary: primary,
                                            onPrimary: Colors.white,
                                            surface: Colors.white,
                                            onSurface: Colors.black87,
                                          ),
                                      datePickerTheme:
                                          const DatePickerThemeData(
                                        backgroundColor: Colors.white,
                                      ),
                                    ),
                                    child: CalendarDatePicker(
                                      initialDate: DateTime.now(),
                                      firstDate: DateTime.now(),
                                      lastDate: DateTime.now().add(
                                        const Duration(days: 365),
                                      ),
                                      onDateChanged: (d) =>
                                          setState(() => _selectedDate = d),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: _submit,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primary,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  child: const Text(
                                    "กำหนดวันตรวจ",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
      ),
      backgroundColor: const Color(0xFFF5F5F5),
    );
  }
}
