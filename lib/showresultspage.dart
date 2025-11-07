import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// หน้าดู "ผลการตรวจ" ของร้าน (เฉพาะรายการที่ผ่าน)
class Showresultspage extends StatefulWidget {
  const Showresultspage({
    super.key,
    required this.shopId,
    this.shopName,
  });

  final int shopId;
  final String? shopName;

  @override
  State<Showresultspage> createState() => _ShowresultspageState();
}

class _ShowresultspageState extends State<Showresultspage> {
  bool _loading = true;
  String? _error;
  List<_ResultItem> _items = [];

  // ----- THEME -----
  static const _brandAppBar = Color.fromARGB(255, 129, 236, 132);
  static const _panelBg = Colors.white;
  static const _screenBg = Color(0xFFEFEFEF);

  // ---------- HELPERS ----------
  String _joinUrl(String base, String path) {
    final b = base.trim().replaceAll(RegExp(r'/+$'), '');
    final p = path.trim().replaceAll(RegExp(r'^/+'), '');
    return '$b/$p';
  }

  bool _isApprovedMap(Map raw) {
    String pickStr(List<String> keys) {
      for (final k in keys) {
        final v = raw[k];
        if (v != null && v.toString().trim().isNotEmpty) return v.toString().trim();
      }
      return '';
    }
    final passed = raw['passed'] == true;
    final txt = pickStr(['result', 'resultText', 'status']).toLowerCase();
    return passed ||
        txt.contains('ผ่าน') ||
        txt == 'approved' || txt == 'pass' || txt == 'passed';
  }

  // ---------- ACTIONS ----------
  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ไม่สามารถเปิดลิงก์ได้')),
      );
    }
  }

  Future<void> _openCertificate(String? url) async {
    if (url == null || url.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ยังไม่มีลิงก์ใบรับรอง')),
      );
      return;
    }
    await _openUrl(url);
  }

  Future<void> _navigateTo(String? latlng) async {
    if (latlng == null || latlng.isEmpty || !latlng.contains(',')) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ไม่มีพิกัดสำหรับนำทาง')),
      );
      return;
    }
    final parts = latlng.split(',');
    final lat = parts[0].trim();
    final lng = parts[1].trim();
    final url = 'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng';
    await _openUrl(url);
  }

  // ---------- FETCH ----------
  Future<void> _fetch() async {
  try {
    setState(() { _loading = true; _error = null; });

    final dio = Dio();
    final base = (dotenv.env['BACKEND_API_URL'] ?? 'http://10.0.2.2:8081/api').trim();

    // ลำดับการลอง: ให้เส้นที่ตรงกับ backend ของคุณมากที่สุดอยู่ "ก่อน"
    final candidates = <String>[
      _joinUrl(base, '/results/shop/${widget.shopId}'),      // ถ้า base ลงท้าย /api -> ได้ /api/results/...
      _joinUrl(base, '/api/results/shop/${widget.shopId}'),  // เผื่อ base ไม่มี /api
      _joinUrl(base, '/results?shopId=${widget.shopId}'),    // เผื่อ backend ใช้ query
      _joinUrl(base, '/api/results?shopId=${widget.shopId}'),
    ];

    Response? ok;
    for (final url in candidates) {
      print('TRY => $url'); // <-- ดูใน log ง่ายๆ
      final res = await dio.get(url, options: Options(validateStatus: (_) => true));
      print('STATUS <= ${res.statusCode} for $url'); // <-- สำคัญ
      if (res.statusCode == 200 && res.data is List) {
        ok = res; break;
      }
    }

    if (ok == null) {
      setState(() {
        _loading = false;
        _error = 'โหลดข้อมูลไม่สำเร็จ (404/รูปแบบไม่ถูกต้อง)\nตรวจค่า BACKEND_API_URL ใน .env หรือ mapping ฝั่ง backend';
      });
      return;
    }

    // ---------- แปลงข้อมูลเหมือนเดิม ----------
    List listData;
    if (ok.data is List) {
      listData = ok.data as List;
    } else if (ok.data is Map) {
      final m = ok.data as Map;
      if (m['data'] is List)       listData = m['data'];
      else if (m['items'] is List) listData = m['items'];
      else if (m['content'] is List) listData = m['content'];
      else {
        setState(() { _loading = false; _error = 'รูปแบบข้อมูลไม่เป็นรายการ (List)'; });
        return;
      }
    } else {
      setState(() { _loading = false; _error = 'รูปแบบข้อมูลไม่ถูกต้อง'; });
      return;
    }

    String pickStr(Map raw, List<String> keys) {
      for (final k in keys) {
        final v = raw[k];
        if (v != null && v.toString().trim().isNotEmpty) return v.toString().trim();
      }
      return '';
    }

    final List<_ResultItem> rows = [];
    for (final e in listData) {
      if (e is! Map) continue;
      if (!_isApprovedMap(e)) continue;

      String? certUrl = pickStr(e, ['certificateUrl','certificate','certificateFileUrl']);
      if (certUrl.isEmpty) {
        final id = pickStr(e, ['resuId','id','resultId']);
        if (id.isNotEmpty) {
          // ประกอบใบรับรองให้เป็นสองตัวเลือกเหมือนกัน
          final certCandidates = <String>[
            _joinUrl(base, '/results/$id/certificate'),
            _joinUrl(base, '/api/results/$id/certificate'),
          ];
          certUrl = certCandidates.first;
        } else {
          certUrl = null;
        }
      }

      rows.add(_ResultItem(
        vegeName: pickStr(e, ['vegeName','vegetableName','vegName','name']).isEmpty
            ? '-' : pickStr(e, ['vegeName','vegetableName','vegName','name']),
        resultText: pickStr(e, ['result','status','resultText']).isEmpty
            ? 'ผ่านการตรวจสอบ' : pickStr(e, ['result','status','resultText']),
        testedDate: () {
          final d = pickStr(e, ['testedDate','date','inspectionDate','dateInspection']);
          return d.isEmpty ? null : d;
        }(),
        certificateUrl: certUrl,
        certificateImageUrl: () {
          final u = pickStr(e, ['certificateImageUrl','certificateImage']);
          return u.isEmpty ? null : u;
        }(),
        locationText: () {
          final loc = pickStr(e, ['location','shopLocation','latlng','latLng']);
          return loc.isEmpty ? null : loc;
        }(),
      ));
    }

    setState(() { _items = rows; _loading = false; });
  } catch (e) {
    setState(() { _loading = false; _error = 'เชื่อมต่อ API ไม่ได้: $e'; });
  }
}


  // ---------- LIFECYCLE ----------
  @override
  void initState() {
    super.initState();
    _fetch();
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _screenBg,
      appBar: AppBar(
        automaticallyImplyLeading: true,
        title: Text(widget.shopName == null ? 'ผลการตรวจ' : 'ผลการตรวจ • ${widget.shopName}'),
        backgroundColor: _brandAppBar,
        actions: [
          IconButton(
            tooltip: 'รีเฟรช',
            onPressed: _fetch,
            icon: const Icon(Icons.refresh, color: Colors.black),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetch,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : (_error != null)
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 60),
                      Center(child: Icon(Icons.error_outline, size: 48, color: Colors.red)),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red)),
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: ElevatedButton.icon(
                          onPressed: _fetch,
                          icon: const Icon(Icons.refresh),
                          label: const Text('ลองใหม่'),
                          style: ElevatedButton.styleFrom(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 60),
                    ],
                  )
                : Column(
                    children: [
                      Expanded(
                        child: Container(
                          decoration: const BoxDecoration(
                            color: _panelBg,
                            boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 5)],
                          ),
                          child: (_items.isEmpty)
                              ? ListView(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  children: const [
                                    SizedBox(height: 60),
                                    Center(child: Icon(Icons.inbox_outlined, size: 48, color: Colors.black45)),
                                    SizedBox(height: 12),
                                    Center(child: Text('ยังไม่มีรายการผลตรวจที่ผ่าน')),
                                    SizedBox(height: 60),
                                  ],
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  itemCount: _items.length,
                                  separatorBuilder: (_, __) => const Divider(height: 16),
                                  itemBuilder: (context, index) {
                                    final it = _items[index];
                                    return Row(
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.verified, color: Colors.green, size: 18),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(it.vegeName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                                              if (it.testedDate != null)
                                                Padding(
                                                  padding: const EdgeInsets.only(top: 2),
                                                  child: Text('วันที่ตรวจ: ${it.testedDate}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                                                ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.green,
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                          ),
                                          onPressed: () => _openCertificate(it.certificateUrl),
                                          icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
                                          label: const Text('ใบรับรอง', style: TextStyle(color: Colors.white)),
                                        ),
                                        const SizedBox(width: 8),
                                        if (it.locationText != null)
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              side: const BorderSide(color: Colors.black, width: 1.5),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                              backgroundColor: Colors.white,
                                            ),
                                            onPressed: () => _navigateTo(it.locationText),
                                            icon: const Icon(Icons.directions, color: Colors.black),
                                            label: const Text('นำทาง', style: TextStyle(color: Colors.black)),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                        ),
                      ),
                    ],
                  ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close),
        label: const Text('ปิด'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    );
  }
}

// ---------- MODEL ----------
class _ResultItem {
  final String vegeName;
  final String resultText;
  final String? testedDate;
  final String? certificateUrl;
  final String? certificateImageUrl;
  final String? locationText;

  _ResultItem({
    required this.vegeName,
    required this.resultText,
    this.testedDate,
    this.certificateUrl,
    this.certificateImageUrl,
    this.locationText,
  });
}
