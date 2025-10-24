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

  // แท็บ 1: กลุ่มตามวันที่ตรวจ (pending)
  List<_DateSection> _pendingSections = [];
  int _pendingTotalShops = 0;

  // แท็บ 2: ร้านที่ผ่านแล้ว (approved)
  List<_ShopGroup> _passedGroups = [];

  @override
  void initState() {
    super.initState();
    _fetchAll();
  }

  Map<String, dynamic> _asStringKeyMap(Object? obj) {
    if (obj is Map) {
      return obj.map((k, v) => MapEntry(k.toString(), v));
    }
    return <String, dynamic>{};
  }

  Future<void> _fetchAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // ===== 1) Pending tab: /requests/all =====
      final resAll = await ApiService.dio.get('/requests/all');

      final List rawList = (resAll.data is List) ? (resAll.data as List) : const [];
      final List<Map<String, dynamic>> flat = [];

      for (final g in rawList) {
        final group = _asStringKeyMap(g);
        final dateFromGroup = group['dateInspection'];
        final List reqs =
            (group['requests'] is List) ? group['requests'] as List : const [];

        for (final r in reqs) {
          final rMap = _asStringKeyMap(r);
          flat.add({
            ...rMap,
            'dateInspection_group': dateFromGroup,
          });
        }
      }

      if (flat.isEmpty && resAll.data is List) {
        for (final r in (resAll.data as List)) {
          flat.add(_asStringKeyMap(r));
        }
      }

      final rows = flat.map((m) => RequestRow.fromMap(m)).toList();

      final pendings =
          rows.where((r) => (r.status ?? '').toLowerCase() == 'pending');

      final Map<String, Map<int, _ShopGroup>> tmpByDate = {};
      for (final r in pendings) {
        if (r.shopId == null) continue;

        final date = (r.dateInspection ?? '').trim().isNotEmpty
            ? r.dateInspection!.trim()
            : 'ไม่ระบุวันที่';

        tmpByDate.putIfAbsent(date, () => {});
        final mapForDate = tmpByDate[date]!;

        mapForDate.putIfAbsent(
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
            appointmentDay: r.appointmentDay,
          ),
        );

        if ((r.vegeName ?? '').trim().isNotEmpty) {
          mapForDate[r.shopId!]!.veggies.add(r.vegeName!.trim());
        }
      }

      final List<_DateSection> sections = [];
      int totalShops = 0;

      tmpByDate.forEach((date, shopMap) {
        final groups = shopMap.values.toList()
          ..sort((a, b) => a.shopName.compareTo(b.shopName));
        totalShops += groups.length;
        sections.add(_DateSection(date: date, groups: groups));
      });

      int _cmpDateDesc(_DateSection a, _DateSection b) {
        final da = DateTime.tryParse(a.date);
        final db = DateTime.tryParse(b.date);
        if (da != null && db != null) return db.compareTo(da);
        if (a.date == 'ไม่ระบุวันที่' && b.date != 'ไม่ระบุวันที่') return 1;
        if (b.date == 'ไม่ระบุวันที่' && a.date != 'ไม่ระบุวันที่') return -1;
        return b.date.compareTo(a.date);
      }

      sections.sort(_cmpDateDesc);

      // ===== 2) Passed tab: /requests/status/approved =====
      final resApproved = await ApiService.dio.get('/requests/status/approved');
      final List approvedList =
          (resApproved.data is List) ? resApproved.data as List : const [];

      final List<RequestRow> approvedRows = approvedList
          .map((m) => RequestRow.fromMap(
              m is Map ? m.map((k, v) => MapEntry(k.toString(), v)) : {}))
          .toList();

      final Map<int, _ShopGroup> groupedApproved = {};
      for (final r in approvedRows) {
        if (r.shopId == null) continue;

        groupedApproved.putIfAbsent(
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
            appointmentDay: r.appointmentDay,
          ),
        );

        if ((r.vegeName ?? '').trim().isNotEmpty) {
          groupedApproved[r.shopId!]!.veggies.add(r.vegeName!.trim());
        }
      }

      setState(() {
        _pendingSections = sections;
        _pendingTotalShops = totalShops;

        _passedGroups = groupedApproved.values.toList()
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

  // ===== Navigation =====

  Future<void> _goAppointment(_ShopGroup g, String dateInspection) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('shop_id', g.shopId);
    await prefs.setString('date_inspection', dateInspection);

    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Appointmentpage(
          shopId: g.shopId,
          shopName: g.shopName,
          shopAddress: g.address,
          lat: g.lat ?? 0,
          lng: g.lng ?? 0,
          veggies: g.veggies.toList(),
          dateInspection: dateInspection,
        ),
      ),
    );

    if (!mounted) return;
    _fetchAll();
  }

  Future<void> _goReport(_ShopGroup g, String dateInspection) async {
    String? ymd = _toYmd(dateInspection) ?? _toYmd(g.appointmentDay);
    ymd ??=
        '${DateTime.now().year.toString().padLeft(4, '0')}-'
        '${DateTime.now().month.toString().padLeft(2, '0')}-'
        '${DateTime.now().day.toString().padLeft(2, '0')}';

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('shop_id', g.shopId);
    await prefs.setString('date_inspection', ymd);

    if (!mounted) return;
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Reportpage(
          shopId: g.shopId,
          dateInspection: ymd,
          // ถ้าต้องการส่งตำแหน่งไปด้วย (และ Reportpage รองรับ):
          // shopLocation: (g.lat != null && g.lng != null) ? '${g.lat},${g.lng}' : null,
        ),
      ),
    );

    if (!mounted) return;
    if (result == true) {
      _fetchAll(); // รีเฟรชเมื่อบันทึกสำเร็จเท่านั้น
    }
  }

  // util: แปลงเป็น YYYY-MM-DD
  String? _toYmd(String? s) {
    final t = (s ?? '').trim();
    if (t.isEmpty || t == 'ไม่ระบุวันที่') return null;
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

  // ===== UI parts =====

  Widget _tabWithCount({required String label, required int count}) {
    final has = count > 0;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, height: 1.1),
        ),
        const SizedBox(width: 8),
        AnimatedScale(
          duration: const Duration(milliseconds: 160),
          scale: 1.0,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: has
                    ? [Colors.green.shade400, Colors.green.shade700]
                    : [Colors.grey.shade400, Colors.grey.shade600],
              ),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: (has ? Colors.green : Colors.black).withOpacity(
                    has ? 0.35 : 0.2,
                  ),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.circle, size: 10, color: Colors.white),
                const SizedBox(width: 4),
                Text(
                  '$count',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _pendingCard(_ShopGroup g, Color cardBg, String dateInspection) {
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
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                if ((g.phone ?? '').trim().isNotEmpty)
                  Text(
                    g.phone!,
                    style: const TextStyle(
                        fontSize: 14, color: Colors.black54),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (g.address.trim().isNotEmpty)
              Text(g.address, style: const TextStyle(height: 1.3)),
            const SizedBox(height: 10),
            if (g.veggies.isNotEmpty) ...[
              const Text('ผักที่ขอตรวจ',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: g.veggies
                    .toSet()
                    .map(
                      (v) => Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.green.shade200),
                        ),
                        child: Text(v,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600)),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: (g.appointmentDay == null ||
                          g.appointmentDay!.isEmpty)
                      ? ElevatedButton.icon(
                          onPressed: () => _goAppointment(g, dateInspection),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                          icon: const Icon(Icons.event, color: Colors.white),
                          label: const Text("นัดวันตรวจ",
                              style: TextStyle(color: Colors.white)),
                        )
                      : ElevatedButton.icon(
                          onPressed: () => _goAppointment(g, dateInspection),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                          icon: const Icon(Icons.event_available,
                              color: Colors.white),
                          label: Text(
                            "นัดแล้ว ${_formatDate(g.appointmentDay!)}",
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _goReport(g, dateInspection),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: const BorderSide(color: Colors.green, width: 1.2),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.assignment_turned_in,
                        color: Colors.green),
                    label: const Text("แจ้งผล",
                        style: TextStyle(color: Colors.green)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dateHeader(String date) {
    final isUnknown = date == 'ไม่ระบุวันที่';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
      child: Row(
        children: [
          const Icon(Icons.calendar_today, size: 16, color: Colors.black54),
          const SizedBox(width: 8),
          Text(
            isUnknown ? 'ไม่ระบุวันที่ตรวจ' : _formatDate(date),
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Colors.black87),
          ),
        ],
      ),
    );
  }

  String _formatDate(String input) {
    final dt = DateTime.tryParse(input);
    if (dt == null) return input;
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final yyyy = dt.year.toString();
    return '$dd/$mm/$yyyy';
  }

  @override
  Widget build(BuildContext context) {
    final cardBg = const Color(0xFFF6FFF4);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 64,
          elevation: 6,
          flexibleSpace: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF2ECC71), Color(0xFF1ABC9C)],
              ),
            ),
          ),
          title: const Text(
            "คำขอตรวจสอบ adminpage.dart",
            style: TextStyle(fontSize: 24, color: Colors.white),
          ),
          centerTitle: true,
          actions: [
            IconButton(
              tooltip: 'รีเฟรช',
              onPressed: _loading ? null : _fetchAll,
              icon: const Icon(Icons.refresh, color: Colors.white),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8),
              child: Container(
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white.withOpacity(0.25)),
                ),
                child: TabBar(
                  indicator: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 2))
                    ],
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  dividerColor: Colors.transparent,
                  labelColor: Colors.black87,
                  unselectedLabelColor: Colors.white,
                  tabs: [
                    Tab(
                      child: _tabWithCount(
                        label: 'คำขอที่เข้ามา',
                        count: _pendingTotalShops,
                      ),
                    ),
                    Tab(
                      child: _tabWithCount(
                        label: 'ร้านที่ผ่านแล้ว',
                        count: _passedGroups.length,
                      ),
                    ),
                  ],
                ),
              ),
            ),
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
                            OutlinedButton(onPressed: _fetchAll, child: const Text('ลองใหม่')),
                          ],
                        ),
                      ),
                    )
                  : TabBarView(
                      children: [
                        // ===== Pending (หัวข้อย่อยตามวันที่) =====
                        RefreshIndicator(
                          onRefresh: _fetchAll,
                          child: _pendingSections.isEmpty
                              ? const ListEmpty(label: '— ยังไม่มีคำขอรอตรวจ —')
                              : ListView.builder(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.only(bottom: 12),
                                  itemCount: _pendingSections.length,
                                  itemBuilder: (context, secIndex) {
                                    final sec = _pendingSections[secIndex];
                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        _dateHeader(sec.date),
                                        ListView.separated(
                                          shrinkWrap: true,
                                          physics: const NeverScrollableScrollPhysics(),
                                          padding: const EdgeInsets.symmetric(horizontal: 12),
                                          itemCount: sec.groups.length,
                                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                                          itemBuilder: (context, i) => _pendingCard(
                                            sec.groups[i],
                                            cardBg,
                                            sec.date, // dateInspection
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                      ],
                                    );
                                  },
                                ),
                        ),

                        // ===== Passed =====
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

//// ===== Widgets ย่อย =====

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

//// ===== Models / Helpers =====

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
  final String? status;
  final String? shopLocation; // "lat,lng"
  final String? appointmentDay;
  final String? dateInspection;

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
    required this.appointmentDay,
    required this.dateInspection,
  });

  factory RequestRow.fromMap(Map<String, dynamic> json) {
    final Map<String, dynamic>? shop = (json['shop'] is Map)
        ? (json['shop'] as Map).map((k, v) => MapEntry(k.toString(), v))
        : null;

    String? _s(v) => v == null ? null : v.toString();
    int? _i(v) => v is int ? v : int.tryParse('$v');

    // --- pick location from many possible keys ---
    String? _pickLoc(Map<String, dynamic>? m) {
      if (m == null) return null;
      String? s(String k) => _s(m[k])?.trim();
      final cands = <String?>[
        s('shopLocation'),
        s('req_shoplocation'),
        s('req_location'),
        s('location'),
        s('shop_location'),
        s('requestLocation'),
      ].where((e) => (e ?? '').isNotEmpty).toList();
      if (cands.isNotEmpty) return cands.first;

      final lat = (s('lat')?.isNotEmpty ?? false) ? s('lat') : s('latitude');
      final lng = (s('lng')?.isNotEmpty ?? false) ? s('lng') : s('longitude');
      if ((lat ?? '').isNotEmpty && (lng ?? '').isNotEmpty) {
        return '${lat!},${lng!}';
      }
      return null;
    }

    final di = _s(json['dateInspection'] ?? json['dateInspection_group']);
    final locFromRow = _pickLoc(json);
    final locFromShop = _pickLoc(shop);
    final loc = locFromRow ?? locFromShop;

    return RequestRow(
      id: _i(json['id']) ?? 0,
      shopId: shop != null ? _i(shop['id']) : _i(json['shop_id']),
      shopName: shop != null ? _s(shop['shopName'] ?? shop['shop_name']) : _s(json['shopName']),
      shopHouseNumber: shop != null ? _s(shop['houseNumber']) : _s(json['shop_houseNumber']),
      shopMoo: shop != null ? _s(shop['moo']) : _s(json['shop_moo']),
      shopStreet: shop != null ? _s(shop['street']) : _s(json['shop_street']),
      shopTumbon: shop != null ? _s(shop['tumbon']) : _s(json['shop_tumbon']),
      shopAmper: shop != null ? _s(shop['amper']) : _s(json['shop_amper']),
      shopProvince: shop != null ? _s(shop['province']) : _s(json['shop_province']),
      shopPhone: shop != null ? _s(shop['phone']) : _s(json['shop_phone']),
      vegeName: _s(json['vegeName'] ?? json['req_vegename']),
      status: _s(json['status']),
      shopLocation: loc,
      appointmentDay: _s(json['appointmentDay']),
      dateInspection: di,
    );
  }
}

class _ShopGroup {
  final int shopId;
  final String shopName;
  final String address;
  final String? phone;
  final double? lat;
  final double? lng;
  final String? appointmentDay;
  final List<String> veggies = [];

  _ShopGroup({
    required this.shopId,
    required this.shopName,
    required this.address,
    this.phone,
    this.lat,
    this.lng,
    this.appointmentDay,
  });
}

class _DateSection {
  final String date; // YYYY-MM-DD หรือ "ไม่ระบุวันที่"
  final List<_ShopGroup> groups;

  _DateSection({required this.date, required this.groups});
}
