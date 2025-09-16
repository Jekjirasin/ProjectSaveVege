import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safevege/config/api_service.dart'; // ✅ ใช้ Dio จากโปรเจกต์คุณ

class Shopeditpage extends StatefulWidget {
  const Shopeditpage({super.key});

  @override
  State<Shopeditpage> createState() => _ShopeditpageState();
}

class _ShopeditpageState extends State<Shopeditpage> {
  final _formKey = GlobalKey<FormState>();

  // Controllers
  final _nameCtrl = TextEditingController();
  final _houseNumberCtrl = TextEditingController(); // ✅ เพิ่มบ้านเลขที่
  final _mooCtrl = TextEditingController();
  final _streetCtrl = TextEditingController();
  final _subdistrictCtrl = TextEditingController(); // tumbon
  final _districtCtrl = TextEditingController(); // amper
  final _provinceCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _oldPwCtrl = TextEditingController();
  final _newPwCtrl = TextEditingController();

  bool _obscureOldPw = true;
  bool _obscureNewPw = true;

  int? _shopId;
  bool _initializing = true; // กำลังโหลด shop_id + ข้อมูลร้าน
  bool _saving = false; // กำลังบันทึก
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      // 1) อ่าน shop_id จาก SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getInt('shop_id');
      if (id == null || id <= 0) {
        setState(() {
          _loadError = 'ไม่พบ shop_id กรุณาเข้าสู่ระบบใหม่';
          _initializing = false;
        });
        return;
      }
      _shopId = id;

      // 2) โหลดข้อมูลร้าน
      await _fetchAndFill();
    } catch (e) {
      setState(() {
        _loadError = 'เกิดข้อผิดพลาด: $e';
        _initializing = false;
      });
    }
  }

  Future<void> _fetchAndFill() async {
    try {
      setState(() {
        _loadError = null;
        _initializing = true;
      });

      final res = await ApiService.dio.get('/shops/$_shopId');
      final data = res.data as Map<String, dynamic>;

      // ตั้งค่าเริ่มต้นลงฟอร์ม
      _nameCtrl.text = (data['shopName'] ?? '').toString();
      _houseNumberCtrl.text = (data['houseNumber'] ?? '').toString();
      _mooCtrl.text = (data['moo'] ?? '').toString();
      _streetCtrl.text = (data['street'] ?? '').toString();
      _subdistrictCtrl.text = (data['tumbon'] ?? '').toString();
      _districtCtrl.text = (data['amper'] ?? '').toString();
      _provinceCtrl.text = (data['province'] ?? '').toString();
      _phoneCtrl.text = (data['phone'] ?? '').toString();
    } catch (e) {
      _loadError = 'โหลดข้อมูลไม่สำเร็จ: $e';
    } finally {
      if (mounted) {
        setState(() => _initializing = false);
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final body = <String, dynamic>{
      'shopName': _nameCtrl.text.trim(),
      'houseNumber': _houseNumberCtrl.text.trim(),
      'moo': _mooCtrl.text.trim(),
      'street': _streetCtrl.text.trim(),
      'tumbon': _subdistrictCtrl.text.trim(),
      'amper': _districtCtrl.text.trim(),
      'province': _provinceCtrl.text.trim(),
      'phone': _phoneCtrl.text.trim(),
    };

    // แนบรหัสผ่านเฉพาะเมื่อกรอกจริง
    if (_oldPwCtrl.text.trim().isNotEmpty ||
        _newPwCtrl.text.trim().isNotEmpty) {
      body['oldPassword'] = _oldPwCtrl.text.trim();
      body['newPassword'] = _newPwCtrl.text.trim();
    }

    try {
      setState(() => _saving = true);

      // ถ้าแบ็กเอนด์ใช้ POST ให้เปลี่ยนเป็น .post('/shops/edit/$_shopId', data: body)
      await ApiService.dio.put('/shops/edit/$_shopId', data: body);

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('บันทึกข้อมูลเรียบร้อย')));

      // ปิดหน้าและส่งสัญญาณกลับ (ถ้าหน้าก่อนหน้าจะ refresh)
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('บันทึกไม่สำเร็จ: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _houseNumberCtrl.dispose();
    _mooCtrl.dispose();
    _streetCtrl.dispose();
    _subdistrictCtrl.dispose();
    _districtCtrl.dispose();
    _provinceCtrl.dispose();
    _phoneCtrl.dispose();
    _oldPwCtrl.dispose();
    _newPwCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // ช่วงกำลังโหลด หรือมี error ตอนโหลด
    if (_initializing) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text(
            'แก้ไขข้อมูลร้านค้า',
            style: TextStyle(fontSize: 24),
          ),
          backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_loadError!, style: const TextStyle(color: Colors.red)),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _fetchAndFill,
                  child: const Text('ลองใหม่'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('แก้ไขข้อมูลร้านค้า', style: TextStyle(fontSize: 24)),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  TextFormField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ชื่อร้าน',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'กรุณากรอกชื่อร้าน'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _houseNumberCtrl,
                    decoration: const InputDecoration(
                      labelText: 'บ้านเลขที่',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _mooCtrl,
                    decoration: const InputDecoration(
                      labelText: 'หมู่',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _streetCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ถนน',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _subdistrictCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ตำบล',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _districtCtrl,
                    decoration: const InputDecoration(
                      labelText: 'อำเภอ',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _provinceCtrl,
                    decoration: const InputDecoration(
                      labelText: 'จังหวัด',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'เบอร์โทรศัพท์',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'กรุณากรอกเบอร์โทร'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _oldPwCtrl,
                    obscureText: _obscureOldPw,
                    decoration: InputDecoration(
                      labelText: 'รหัสผ่านเดิม (ถ้ามี)',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureOldPw
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () =>
                            setState(() => _obscureOldPw = !_obscureOldPw),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _newPwCtrl,
                    obscureText: _obscureNewPw,
                    decoration: InputDecoration(
                      labelText: 'รหัสผ่านใหม่ (ถ้ามี)',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureNewPw
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () =>
                            setState(() => _obscureNewPw = !_obscureNewPw),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'บันทึกการแก้ไข',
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
          ),
        ),
      ),
    );
  }
}
